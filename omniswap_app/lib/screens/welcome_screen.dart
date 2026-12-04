import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../theme/theme.dart';
import '../widgets/app_hero.dart';
import '../widgets/common/common.dart';

/// First screen for a signed-out user. Google sign-in only. The profile
/// form comes next, in ProfileSetupScreen, after the session exists.
class WelcomeScreen extends StatefulWidget {
  const WelcomeScreen({super.key});

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen> {
  final _auth = AuthService();
  bool _busy = false;

  Future<void> _continueWithGoogle() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      // Opens the browser. The session arrives later through the auth
      // listener in AuthGate, so nothing else happens here.
      await _auth.signInWithGoogle();
    } catch (_) {
      if (mounted) {
        showAppMessage(
          context,
          'Google sign-in could not start. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppHero(
            child: Column(
              children: [
                Container(
                  width: 84,
                  height: 84,
                  decoration: BoxDecoration(
                    color: colors.secondary,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.swap_horiz_rounded,
                    size: 44,
                    color: colors.primary,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Text('OmniSwap', style: context.texts.headlineMedium),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'Trade what you have for what you want',
                  textAlign: TextAlign.center,
                  style: context.texts.bodyMedium,
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Spacer(),
                  Text(
                    'Welcome',
                    textAlign: TextAlign.center,
                    style: context.texts.headlineMedium,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Sign in with your Google account to start trading. '
                        'Next, you will add your location and WhatsApp number.',
                    textAlign: TextAlign.center,
                    style: context.texts.bodyLarge
                        ?.copyWith(color: colors.onSurfaceVariant),
                  ),
                  const Spacer(),
                  ElevatedButton.icon(
                    onPressed: _busy ? null : _continueWithGoogle,
                    icon: const Icon(Icons.g_mobiledata_rounded, size: 28),
                    label: Text(
                      _busy ? 'Opening Google...' : 'Continue with Google',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    'We only use your name and photo to start your profile.',
                    textAlign: TextAlign.center,
                    style: context.texts.bodySmall,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}