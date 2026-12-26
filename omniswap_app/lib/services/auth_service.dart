// lib/services/auth_service.dart
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Google sign-in through an in-app browser tab (Android Custom Tabs,
/// iOS ASWebAuthenticationSession). The tab closes itself when Google
/// redirects back, so no browser is left in Recents.
class AuthService {
  AuthService([SupabaseClient? client])
      : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  /// The scheme must match AndroidManifest.xml and Info.plist.
  static const String callbackScheme = 'io.supabase.omniswap';

  /// Must also be listed under Supabase > Authentication > URL Configuration.
  static const String redirectUrl = 'io.supabase.omniswap://login-callback/';

  User? get currentUser => _client.auth.currentUser;

  /// Returns true when the user signed in, and false when they closed the
  /// tab without signing in. Throws [AuthException] for a real failure.
  Future<bool> signInWithGoogle() async {
    final String callbackUrl;
    try {
      // Builds the Google sign-in URL and stores the PKCE verifier locally.
      // Nothing is launched yet.
      final oauth = await _client.auth.getOAuthSignInUrl(
        provider: OAuthProvider.google,
        redirectTo: redirectUrl,
        queryParams: {'prompt': 'select_account'},
      );

      // Opens the in-app tab and waits for the redirect to callbackScheme.
      callbackUrl = await FlutterWebAuth2.authenticate(
        url: oauth.url,
        callbackUrlScheme: callbackScheme,
      );
    } on PlatformException catch (e) {
      // The user closed the tab. This is not an error.
      if (e.code == 'CANCELED') return false;
      rethrow;
    }

    final uri = Uri.parse(callbackUrl);

    final problem = uri.queryParameters['error_description'] ??
        uri.queryParameters['error'];
    if (problem != null && problem.isNotEmpty) {
      throw AuthException(problem);
    }

    final code = uri.queryParameters['code'];
    if (code == null || code.isEmpty) {
      throw const AuthException('Google did not return a sign-in code.');
    }

    // Swaps the one-time code for a session, using the stored verifier.
    // The session is saved, and AuthGate reacts to the auth change.
    await _client.auth.exchangeCodeForSession(code);
    return true;
  }

  Future<void> signOut() => _client.auth.signOut();
}