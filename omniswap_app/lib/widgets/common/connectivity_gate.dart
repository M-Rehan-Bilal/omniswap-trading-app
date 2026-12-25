// lib/widgets/common/connectivity_gate.dart
import 'package:flutter/material.dart';

import '../../services/connectivity_service.dart';
import '../../theme/theme.dart';
import '../app_hero.dart';
import 'hero_theme_toggle.dart';
import 'section_label.dart';

/// Covers the whole app with [OfflineScreen] while the backend cannot be
/// reached. The app underneath is kept, not rebuilt, so the user lands back
/// where they were when the connection returns.
class ConnectivityGate extends StatelessWidget {
  const ConnectivityGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final service = ConnectivityService.instance;

    // Rebuilds only when online or offline changes, never on background checks.
    return ListenableBuilder(
      listenable: service,
      child: child,
      builder: (context, app) => Stack(
        fit: StackFit.expand,
        children: [
          app!,
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            switchInCurve: Curves.easeOut,
            switchOutCurve: Curves.easeIn,
            child: service.isOnline
                ? const SizedBox.shrink(key: ValueKey('online'))
                : const _OfflineOverlay(key: ValueKey('offline')),
          ),
        ],
      ),
    );
  }
}

/// Gives the offline screen its own [Overlay]. This gate sits above the
/// navigator, so without this the theme button's tooltip has no Overlay to
/// attach to and the screen fails to build.
class _OfflineOverlay extends StatelessWidget {
  const _OfflineOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    return Overlay(
      initialEntries: [
        OverlayEntry(
          builder: (_) => const SizedBox.expand(child: OfflineScreen()),
        ),
      ],
    );
  }
}

/// Full-screen message for a missing connection. It uses the same hero header
/// as Welcome, so it looks like part of the app.
class OfflineScreen extends StatefulWidget {
  const OfflineScreen({super.key});

  @override
  State<OfflineScreen> createState() => _OfflineScreenState();
}

class _OfflineScreenState extends State<OfflineScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  )..repeat(reverse: true);

  bool _retrying = false;

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  /// Only the user's tap changes the button. Background checks stay silent.
  Future<void> _tryAgain() async {
    if (_retrying) return;
    setState(() => _retrying = true);

    await ConnectivityService.instance.checkNow();

    // When the check succeeds this screen leaves the tree, so check mounted.
    if (mounted) setState(() => _retrying = false);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;
    final semantic = context.semantic;

    return Material(
      color: colors.surfaceContainerLow,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppHero(
            child: Column(
              children: [
                const HeroThemeToggle(),
                const SizedBox(height: AppSpacing.sm),
                const _OfflineBadge(),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  "You're offline",
                  textAlign: TextAlign.center,
                  style: texts.headlineSmall?.copyWith(
                    color: semantic.onMedia,
                  ),
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  'OmniSwap needs an internet connection to load items, '
                      'offers and trades. Your items and trades are safe, and '
                      'they will load when you reconnect.',
                  textAlign: TextAlign.center,
                  style: texts.bodyLarge?.copyWith(
                    color: semantic.onMedia.withValues(alpha: 0.85),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.xl,
                AppSpacing.lg,
                AppSpacing.lg,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ReconnectCard(pulse: _pulse),
                  const SizedBox(height: AppSpacing.xl),
                  const SectionLabel('Quick checks'),
                  const SizedBox(height: AppSpacing.md),
                  const _CheckTile(
                    icon: Icons.wifi_rounded,
                    title: 'Wi-Fi or mobile data',
                    detail: 'Make sure one of them is switched on.',
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  const _CheckTile(
                    icon: Icons.airplanemode_inactive_rounded,
                    title: 'Airplane mode',
                    detail: 'Turn it off if it is on.',
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  const _CheckTile(
                    icon: Icons.signal_cellular_alt_rounded,
                    title: 'Signal strength',
                    detail: 'Move somewhere with better coverage.',
                  ),
                ],
              ),
            ),
          ),
          DecoratedBox(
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
                    onPressed: _tryAgain,
                    icon: _retrying
                        ? SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: colors.onSecondary,
                      ),
                    )
                        : const Icon(Icons.refresh_rounded),
                    label: Text(_retrying ? 'Checking...' : 'Try again'),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The reconnect notice. Only its icon pulses, so the layout never moves.
class _ReconnectCard extends StatelessWidget {
  const _ReconnectCard({required this.pulse});

  final Animation<double> pulse;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;

    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: colors.primary, width: 1.5),
      ),
      child: Row(
        children: [
          FadeTransition(
            opacity: Tween<double>(begin: 0.55, end: 1).animate(pulse),
            child: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.sync_rounded, size: 22, color: colors.primary),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Reconnecting automatically', style: texts.titleSmall),
                const SizedBox(height: 2),
                Text(
                  'We keep checking in the background. This screen closes by '
                      'itself once you are back online.',
                  style: texts.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// One quick check: an icon tile with a title and a short line.
class _CheckTile extends StatelessWidget {
  const _CheckTile({
    required this.icon,
    required this.title,
    required this.detail,
  });

  final IconData icon;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;

    return Container(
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
    );
  }
}

/// The yellow mark with a soft halo, as on the Welcome screen.
class _OfflineBadge extends StatelessWidget {
  const _OfflineBadge();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      width: 104,
      height: 104,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: context.semantic.onMedia.withValues(alpha: 0.12),
      ),
      child: Container(
        width: 80,
        height: 80,
        decoration: BoxDecoration(
          color: colors.secondary,
          shape: BoxShape.circle,
        ),
        child: Icon(
          Icons.wifi_off_rounded,
          size: 40,
          color: colors.onSecondary,
        ),
      ),
    );
  }
}