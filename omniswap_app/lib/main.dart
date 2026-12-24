import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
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
import 'screens/notifications_screen.dart';
import 'screens/profile_setup_screen.dart';
import 'screens/welcome_screen.dart';
import 'services/connectivity_service.dart';
import 'services/user_service.dart';
import 'theme/theme.dart';
import 'widgets/common/common.dart';
import 'widgets/common/connectivity_gate.dart';

/// Lets code outside the widget tree (AuthGate) manage the app's routes.
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Nothing is awaited here, so the first frame is drawn at once and the
  // window never sits blank while storage is read. The saved theme arrives
  // a moment later, and the app rebuilds when it does.
  // Wait briefly for the saved theme, so the first frame already has the
  // right mode. Never wait longer than 400 ms.
  await ThemeController.instance
      .load()
      .timeout(const Duration(milliseconds: 400), onTimeout: () {});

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
        home: const StartupGate(),
        onGenerateRoute: _onGenerateRoute,
        // Sits above every route, so the offline screen covers the whole app.
        builder: (context, child) =>
            ConnectivityGate(child: child ?? const SizedBox.shrink()),
      ),
    );
  }
}

/// Google sign-in returns the PKCE code as a query string on the route,
/// e.g. "/?code=660f0f3f-...". Supabase reads the code itself, so the route
/// only needs to show the startup and AuthGate.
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
    // Returning from Google sign-in. StartupGate waits for Supabase, then
    // AuthGate decides what to show.
    page = const StartupGate();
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

/// The first screen the app shows. It loads the settings, starts the
/// connection watcher and the backend, and shows the branded splash while
/// that runs. If startup fails, it shows a branded message with Try again,
/// and it tries again on its own when the network comes back.
class StartupGate extends StatefulWidget {
  const StartupGate({super.key});

  @override
  State<StartupGate> createState() => _StartupGateState();
}

class _StartupGateState extends State<StartupGate> {
  /// Longest the backend may take to start before startup counts as failed.
  static const Duration _startupLimit = Duration(seconds: 20);

  /// Longest the saved-login check may take. It runs in the background.
  static const Duration _sessionCheckLimit = Duration(seconds: 10);

  /// Shared by every StartupGate, so a retry never starts Supabase twice.
  static Future<void>? _supabaseStart;

  late Future<void> _startup;

  /// True when the last startup attempt failed.
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _launch();
    ConnectivityService.instance.addListener(_onConnectivityChanged);
  }

  @override
  void dispose() {
    ConnectivityService.instance.removeListener(_onConnectivityChanged);
    super.dispose();
  }

  /// Starts the app, and records whether that attempt failed.
  void _launch() {
    _failed = false;
    _startup = _start().catchError((Object error) {
      debugPrint('Startup failed: $error');
      _failed = true;
      throw error;
    });
  }

  void _retry() => setState(_launch);

  /// Startup often fails while offline. When the connection returns, start
  /// again without the user having to tap anything.
  void _onConnectivityChanged() {
    if (!mounted || !_failed) return;
    if (ConnectivityService.instance.isOnline) _retry();
  }

  Future<void> _start() async {
    await dotenv.load(fileName: '.env');

    final url = dotenv.env['SUPABASE_URL'];
    final anonKey = dotenv.env['SUPABASE_ANON_KEY'];
    if (url == null || url.isEmpty || anonKey == null || anonKey.isEmpty) {
      throw StateError('SUPABASE_URL and SUPABASE_ANON_KEY must be set in .env');
    }

    // Start watching the connection first, so the offline screen can show
    // even if Supabase is slow to start.
    ConnectivityService.instance.start(url);

    await _ensureSupabase(url, anonKey).timeout(_startupLimit);

    // The saved login is checked in the background, so opening the app never
    // waits for the network.
    unawaited(_verifySavedSession());
  }

  static Future<void> _ensureSupabase(String url, String anonKey) {
    final pending = _supabaseStart ??=
        Supabase.initialize(url: url, anonKey: anonKey).then((_) {});
    return pending.catchError((Object error) {
      _supabaseStart = null; // a later attempt starts again
      throw error;
    });
  }

  /// Clears the saved login only if the server rejects it. An offline, slow or
  /// failed check keeps the login, so the user is never signed out by accident.
  Future<void> _verifySavedSession() async {
    final auth = Supabase.instance.client.auth;
    if (auth.currentSession == null) return;

    try {
      await auth.getUser().timeout(_sessionCheckLimit);
    } on AuthRetryableFetchException {
      // Offline or the server is unreachable: keep the saved login.
    } on AuthException {
      // The server rejected the saved login. Clear it on this device only.
      await auth.signOut(scope: SignOutScope.local);
    } catch (_) {
      // Timed out or unexpected: keep the saved login.
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _startup,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const StartupSplash();
        }
        if (snapshot.hasError) {
          return _BrandedFailure(
            title: "Couldn't start OmniSwap",
            message: 'Check your internet connection. We will try again '
                'automatically when you are back online.',
            onRetry: _retry,
          );
        }
        return const AuthGate();
      },
    );
  }
}

/// The brand gradient behind every startup, loading and failure screen.
/// It never uses the theme background, which is near-black in dark mode.
class _BrandBackground extends StatelessWidget {
  const _BrandBackground({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;

    return Container(
      width: double.infinity,
      height: double.infinity,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [semantic.heroStart, semantic.heroEnd],
        ),
      ),
      child: child,
    );
  }
}

/// The branded splash, shown while the app starts and while the account is
/// checked. The page colour matches the gradient, so no dark flash appears.
class StartupSplash extends StatelessWidget {
  const StartupSplash({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final semantic = context.semantic;
    final texts = context.texts;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: semantic.heroStart,
        body: _BrandBackground(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 88,
                  height: 88,
                  decoration: BoxDecoration(
                    color: colors.secondary,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.swap_horiz_rounded,
                    size: 44,
                    color: colors.onSecondary,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  'OmniSwap',
                  style: texts.displaySmall?.copyWith(color: semantic.onMedia),
                ),
                const SizedBox(height: AppSpacing.xxl),
                SizedBox(
                  width: 26,
                  height: 26,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: colors.secondary,
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Getting things ready...',
                  style: texts.bodyMedium?.copyWith(
                    color: semantic.onMedia.withValues(alpha: 0.8),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A full-screen message for a failed start or check, with one retry button.
/// It uses the brand gradient, so it never looks like a blank or black page.
class _BrandedFailure extends StatelessWidget {
  const _BrandedFailure({
    required this.title,
    required this.message,
    required this.onRetry,
  });

  final String title;
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final semantic = context.semantic;
    final texts = context.texts;
    final onHero = semantic.onMedia;

    return Scaffold(
      backgroundColor: semantic.heroStart,
      body: _BrandBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              children: [
                const Spacer(),
                Container(
                  width: 88,
                  height: 88,
                  decoration: BoxDecoration(
                    color: colors.secondary,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.cloud_off_rounded,
                    size: 40,
                    color: colors.onSecondary,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: texts.headlineSmall?.copyWith(color: onHero),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: texts.bodyLarge?.copyWith(
                    color: onHero.withValues(alpha: 0.85),
                  ),
                ),
                const Spacer(),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: onRetry,
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Try again'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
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
  /// Longest the profile check may take before it counts as failed.
  static const Duration _profileCheckLimit = Duration(seconds: 12);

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
    ConnectivityService.instance.addListener(_onConnectivityChanged);
  }

  @override
  void dispose() {
    ConnectivityService.instance.removeListener(_onConnectivityChanged);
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

  /// When the connection returns, retry a check that failed while offline.
  void _onConnectivityChanged() {
    if (!mounted || !ConnectivityService.instance.isOnline) return;
    if (_user == null || !_checkFailed) return;
    setState(() => _checkFailed = false);
    _checkProfile();
  }

  Future<void> _checkProfile() async {
    final check = ++_checkCount;
    if (_user == null) return; // Signed out: the welcome screen is shown.

    bool? result;
    try {
      result = await _users.hasProfile().timeout(_profileCheckLimit);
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
        return _BrandedFailure(
          title: "Couldn't check your account",
          message: 'Check your internet connection. We will try again '
              'automatically when you are back online.',
          onRetry: () {
            setState(() => _checkFailed = false);
            _checkProfile();
          },
        );
      }
      return const StartupSplash();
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