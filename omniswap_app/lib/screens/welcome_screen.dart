import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../theme/theme.dart';
import '../widgets/app_hero.dart';
import '../widgets/common/common.dart';
import '../widgets/common/hero_theme_toggle.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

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
      // Waits for the whole flow: browser tab, redirect, code exchange.
      // On success, AuthGate replaces this screen, so nothing else is needed.
      // On cancel, returns false and we stay quietly on this screen.
      await _auth.signInWithGoogle();
    } on AuthException catch (e) {
      if (mounted) {
        showAppMessage(context, e.message, kind: AppMessageKind.error);
      }
    } catch (_) {
      if (mounted) {
        showAppMessage(
          context,
          'Google sign-in could not finish. Check your connection and try again.',
          kind: AppMessageKind.error,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;

    // The hero holds the brand, the tagline, the value pill and the theme
    // switch. The steps follow as a timeline. The bottom bar holds only the
    // sign-in button.
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppHero(
            child: Column(
              children: const [
                HeroThemeToggle(),
                SizedBox(height: AppSpacing.sm),
                _Brand(),
              ],
            ),
          ),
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
                    'HOW IT WORKS',
                    style: texts.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  const _StepTile(
                    number: 1,
                    icon: Icons.add_a_photo_outlined,
                    title: 'Post your item',
                    detail: 'Add photos and describe what you have.',
                  ),
                  const _StepTile(
                    number: 2,
                    icon: Icons.swap_horiz_rounded,
                    title: 'Get matched',
                    detail: 'Find people who want what you have.',
                  ),
                  const _StepTile(
                    number: 3,
                    icon: Icons.verified_user_outlined,
                    title: 'Meet and verify',
                    detail: 'Confirm the swap with a short code.',
                    isLast: true,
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

/// Logo mark, name, tagline and the value pill, centred in the hero.
class _Brand extends StatelessWidget {
  const _Brand();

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
        Text(
          'OmniSwap',
          style: context.texts.displaySmall?.copyWith(color: onHero),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Trade what you have for what you want',
          textAlign: TextAlign.center,
          style: context.texts.bodyMedium
              ?.copyWith(color: onHero.withValues(alpha: 0.85)),
        ),
        const SizedBox(height: AppSpacing.lg),
        const _ValuePill(),
      ],
    );
  }
}

/// A small pill that states the one thing new users want to know about
/// cost. It sits in the hero, where the eye lands first.
class _ValuePill extends StatelessWidget {
  const _ValuePill();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final onHero = context.semantic.onMedia;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        color: onHero.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(color: onHero.withValues(alpha: 0.18)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.money_off_rounded, size: 16, color: colors.secondary),
          const SizedBox(width: AppSpacing.xs),
          Text(
            'No cash needed',
            style: context.texts.labelMedium?.copyWith(color: onHero),
          ),
        ],
      ),
    );
  }
}

/// One step on a numbered timeline. A thin line joins each step to the next.
class _StepTile extends StatelessWidget {
  const _StepTile({
    required this.number,
    required this.icon,
    required this.title,
    required this.detail,
    this.isLast = false,
  });

  final int number;
  final IconData icon;
  final String title;
  final String detail;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.secondary,
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '$number',
                  style: texts.titleSmall?.copyWith(color: colors.onSecondary),
                ),
              ),
              if (!isLast)
                Expanded(
                  child: Container(
                    width: 2,
                    margin: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                    color: colors.outlineVariant,
                  ),
                ),
            ],
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(
                bottom: isLast ? 0 : AppSpacing.lg,
              ),
              child: Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: colors.primaryContainer,
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      child: Icon(icon, size: 20, color: colors.primary),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, style: texts.titleSmall),
                          const SizedBox(height: 2),
                          Text(detail, style: texts.bodySmall),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The pinned sign-in button, and nothing else.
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
          child: SizedBox(
            width: double.infinity,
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
              label: Text(
                busy ? 'Opening Google...' : 'Continue with Google',
              ),
            ),
          ),
        ),
      ),
    );
  }
}