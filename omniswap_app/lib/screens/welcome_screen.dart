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
          'Google sign-in could not start. Check your connection and try again.',
          kind: AppMessageKind.error,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final colors = context.colors;

    return OmniScaffold(
      appBar: const OmniAppBar(),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: kHeaderCurveDepth),
          AppHero(safeTop: false, child: _Brand()),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.xl,
                AppSpacing.xl,
                AppSpacing.xl,
                AppSpacing.lg,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Swap what you have for what you need',
                    style: texts.headlineSmall,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Trade with people near you. No cash needed.',
                    style: texts.bodyLarge
                        ?.copyWith(color: colors.onSurfaceVariant),
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  const _Step(
                    icon: Icons.add_a_photo_outlined,
                    title: 'Post your item',
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  const _Step(
                    icon: Icons.swap_horiz_rounded,
                    title: 'Get matched',
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  const _Step(
                    icon: Icons.verified_user_outlined,
                    title: 'Meet and verify',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: _SignInBar(
        busy: _busy,
        onPressed: _continueWithGoogle,
      ),
    );
  }
}

/// Logo mark, name and tagline, centred in the hero.
class _Brand extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final onHero = context.semantic.onMedia;

    return Column(
      children: [
        // The yellow mark sits inside a soft white halo, so it is the
        // brightest thing on the screen.
        Container(
          width: 104,
          height: 104,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: onHero.withValues(alpha: 0.12),
          ),
          child: Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: colors.secondary,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.swap_horiz_rounded,
              size: 42,
              color: colors.onSecondary,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        Text('OmniSwap', style: context.texts.displaySmall),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Trade what you have for what you want',
          textAlign: TextAlign.center,
          style: context.texts.bodyMedium
              ?.copyWith(color: onHero.withValues(alpha: 0.85)),
        ),
      ],
    );
  }
}

/// One step of the "how it works" list: an icon and a short title.
class _Step extends StatelessWidget {
  const _Step({required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: colors.primaryContainer,
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: Icon(icon, size: 22, color: colors.primary),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Text(title, style: context.texts.titleMedium),
        ),
      ],
    );
  }
}

/// The pinned sign-in button.
class _SignInBar extends StatelessWidget {
  const _SignInBar({required this.busy, required this.onPressed});

  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        boxShadow: AppShadows.bar,
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xl,
            AppSpacing.lg,
            AppSpacing.xl,
            AppSpacing.md,
          ),
          child: ElevatedButton.icon(
            onPressed: busy ? null : onPressed,
            icon: busy
                ? SizedBox(
              height: 20,
              width: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: colors.onSurfaceVariant,
              ),
            )
                : const Icon(Icons.g_mobiledata_rounded, size: 30),
            label: Text(busy ? 'Opening Google...' : 'Continue with Google'),
          ),
        ),
      ),
    );
  }
}