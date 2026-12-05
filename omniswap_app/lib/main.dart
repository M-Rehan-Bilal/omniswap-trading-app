import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'models/post_details.dart';
import 'screens/add_item_screen.dart';
import 'screens/browse_screen.dart';
import 'screens/edit_profile_screen.dart';
import 'screens/home_screen.dart';
import 'screens/inventory_screen.dart';
import 'screens/make_offer_screen.dart';
import 'screens/my_offers_screen.dart';
import 'screens/profile_setup_screen.dart';
import 'screens/welcome_screen.dart';
import 'services/user_service.dart';
import 'theme/theme.dart';
import 'widgets/common/common.dart';
import 'screens/notifications_screen.dart';

/// Lets code outside the widget tree (AuthGate) manage the app's routes.
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await dotenv.load(fileName: '.env');

  final url = dotenv.env['SUPABASE_URL'];
  final anonKey = dotenv.env['SUPABASE_ANON_KEY'];
  if (url == null || url.isEmpty || anonKey == null || anonKey.isEmpty) {
    throw StateError('SUPABASE_URL and SUPABASE_ANON_KEY must be set in .env');
  }

  await Supabase.initialize(url: url, anonKey: anonKey);

  // Clear the saved login only if the server says it is no longer valid.
  // If the device is offline or anything else fails, keep the session.
  final auth = Supabase.instance.client.auth;
  if (auth.currentSession != null) {
    try {
      await auth.getUser();
    } on AuthRetryableFetchException {
      // Offline or server unreachable: keep the local session.
    } on AuthException {
      await auth.signOut(scope: SignOutScope.local);
    } catch (_) {
      // Unexpected error: keep the local session rather than crash at startup.
    }
  }

  await ThemeController.instance.load();

  runApp(const OmniSwapApp());
}

class OmniSwapApp extends StatelessWidget {
  const OmniSwapApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ThemeController.instance,
      builder: (context, _) => MaterialApp(
        title: 'OmniSwap',
        debugShowCheckedModeBanner: false,
        navigatorKey: appNavigatorKey,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: ThemeController.instance.mode,
        // Switch instantly. A blended transition rebuilds every widget on
        // each frame, which is what made the change feel slow.
        themeAnimationDuration: Duration.zero,
        home: const AuthGate(),
        onGenerateRoute: _onGenerateRoute,
      ),
    );
  }
}

/// Google sign-in returns the PKCE code as a query string on the route,
/// e.g. "/?code=660f0f3f-...". Supabase reads the code itself, so the route
/// only needs to show AuthGate.
bool _isAuthCallback(String? name) {
  if (name == null) return false;
  return name.contains('code=') ||
      name.contains('login-callback') ||
      name.contains('access_token=');
}

/// Maps every named route to a screen. Routes whose screens are not built
/// yet get a placeholder, so tapping them never crashes the app.
Route<dynamic> _onGenerateRoute(RouteSettings settings) {
  final Widget page;

  if (_isAuthCallback(settings.name)) {
    // Returning from Google sign-in. AuthGate decides what to show.
    page = const AuthGate();
  } else {
    switch (settings.name) {
      case '/add-item':
        page = const AddItemScreen();
        break;
      case '/browse':
        page = const BrowseScreen();
        break;
      case '/inventory':
        page = const InventoryScreen();
        break;
      case '/profile':
        page = const EditProfileScreen();
        break;
      case '/trades':
        page = const MyOffersScreen();
        break;
      case '/notifications':
        page = const NotificationsScreen();
        break;
      case '/make-offer':
      // Needs the PostDetails of the post being offered for.
        page = MakeOfferScreen(post: settings.arguments as PostDetails);
        break;
      default:
        page = const _ComingSoonScreen(title: 'Page not found');
    }
  }

  return MaterialPageRoute(settings: settings, builder: (_) => page);
}

/// Chooses the screen from the session and the profile:
///   no session           -> WelcomeScreen (Google sign-in)
///   session, no profile  -> ProfileSetupScreen
///   session and profile  -> HomeScreen
class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  final UserService _users = UserService();
  StreamSubscription<AuthState>? _authSub;

  /// The signed-in user, or null when signed out.
  User? _user;

  /// null = not known yet, true = profile exists, false = needs setup.
  bool? _hasProfile;

  /// True when the first check failed and there is no answer yet.
  bool _checkFailed = false;

  /// Lets a late, older check be ignored.
  int _checkCount = 0;

  @override
  void initState() {
    super.initState();
    _user = Supabase.instance.client.auth.currentUser;
    _checkProfile();
    _authSub =
        Supabase.instance.client.auth.onAuthStateChange.listen(_onAuthChanged);
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }

  void _onAuthChanged(AuthState data) {
    if (!mounted) return;
    final user = data.session?.user;

    // A different user (or sign-out) means the old profile answer is stale.
    if (user?.id != _user?.id) {
      setState(() {
        _user = user;
        _hasProfile = null;
        _checkFailed = false;
      });
    }
    _checkProfile();
  }

  Future<void> _checkProfile() async {
    final check = ++_checkCount;
    if (_user == null) return; // Signed out: the welcome screen is shown.

    bool? result;
    try {
      result = await _users.hasProfile();
    } catch (_) {
      result = null;
    }
    if (!mounted || check != _checkCount) return;

    setState(() {
      if (result == null) {
        // Keep the last known answer. Show a retry only if there is none.
        _checkFailed = _hasProfile == null;
      } else {
        _hasProfile = result;
        _checkFailed = false;
      }
    });

    // If this AuthGate was pushed by the sign-in redirect, remove the extra
    // routes so the root AuthGate (now showing Home) is visible.
    if (result == true) {
      appNavigatorKey.currentState?.popUntil((route) => route.isFirst);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_user == null) return const WelcomeScreen();

    final hasProfile = _hasProfile;
    if (hasProfile == null) {
      if (_checkFailed) {
        return _CheckFailed(
          onRetry: () {
            setState(() => _checkFailed = false);
            _checkProfile();
          },
        );
      }
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (hasProfile) return const HomeScreen();
    return ProfileSetupScreen(onSaved: _checkProfile);
  }
}

/// Shown for routes whose screens are not built yet.
class _ComingSoonScreen extends StatelessWidget {
  const _ComingSoonScreen({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: EmptyState(
          icon: Icons.construction_rounded,
          message: '$title is coming soon.',
        ),
      ),
    );
  }
}

/// Shown when the account check fails and there is no earlier answer.
class _CheckFailed extends StatelessWidget {
  const _CheckFailed({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ErrorState(
        message: 'Could not check your account. Check your connection.',
        onRetry: onRetry,
      ),
    );
  }
}