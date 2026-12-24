// lib/widgets/common/connectivity_gate.dart
import 'package:flutter/material.dart';

import '../../services/connectivity_service.dart';
import '../../theme/theme.dart';
import '../app_hero.dart';
import 'common.dart';

/// Covers the whole app with [OfflineScreen] while the backend cannot be
/// reached. The app underneath is kept, not rebuilt, so the user lands back
/// where they were when the connection returns.
class ConnectivityGate extends StatelessWidget {
  const ConnectivityGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final service = ConnectivityService.instance;

    return ListenableBuilder(
      listenable: service,
      child: child,
      builder: (context, app) => Stack(
        fit: StackFit.expand,
        children: [
          app!,
          if (!service.isOnline) const OfflineScreen(),
        ],
      ),
    );
  }
}

/// Full-screen message for a missing connection. It uses the brand header,
/// a gentle pulse, a status card, quick checks and one clear retry button.
class OfflineScreen extends StatefulWidget {
  const OfflineScreen({super.key});

  @override
  State<OfflineScreen> createState() => _OfflineScreenState();
}

class _OfflineScreenState extends State<OfflineScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..repeat();

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final service = ConnectivityService.instance;

    return ListenableBuilder(
      listenable: service,
      builder: (context, _) {
        final colors = context.colors;
        final texts = context.texts;
        final onHero = context.semantic.onMedia;
        final checking = service.isChecking;

        return Material(
          color: colors.surfaceContainerLow,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AppHero(
                child: Column(
                  children: [
                    _PulseMark(animation: _pulse),
                    const SizedBox(height: AppSpacing.lg),
                    Text(
                      "You're offline",
                      textAlign: TextAlign.center,
                      style: texts.headlineSmall?.copyWith(color: onHero),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      'OmniSwap needs an internet connection to load items, '
                          'offers and trades. Your items and trades are safe, '
                          'and they will load when you reconnect.',
                      textAlign: TextAlign.center,
                      style: texts.bodyMedium?.copyWith(
                        color: onHero.withValues(alpha: 0.85),
                      ),
                    ),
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
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _StatusCard(
                        checking: checking,
                        checkedAt: service.lastChecked,
                      ),
                      const SizedBox(height: AppSpacing.xl),
                      const SectionLabel('Quick checks'),
                      const SizedBox(height: AppSpacing.md),
                      const _CheckTile(
                        icon: Icons.wifi_rounded,
                        title: 'Wi-Fi or mobile data',
                        detail: 'Make sure one of them is switched on.',
                      ),
                      const SizedBox(height: AppSpacing.md),
                      const _CheckTile(
                        icon: Icons.airplanemode_inactive_rounded,
                        title: 'Airplane mode',
                        detail: 'Turn it off if it is on.',
                      ),
                      const SizedBox(height: AppSpacing.md),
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
                    child: ElevatedButton.icon(
                      onPressed: checking ? null : () => service.refresh(),
                      icon: checking
                          ? SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: colors.onSecondary,
                        ),
                      )
                          : const Icon(Icons.refresh_rounded),
                      label: Text(checking ? 'Checking...' : 'Try again'),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// The yellow mark inside two soft rings that expand and fade out.
class _PulseMark extends StatelessWidget {
  const _PulseMark({required this.animation});

  final Animation<double> animation;

  static const double _size = 150;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final onHero = context.semantic.onMedia;

    Widget ring(double phase) => AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final t = (animation.value + phase) % 1.0;
        return Opacity(
          opacity: 1 - t,
          child: Transform.scale(
            scale: 0.55 + 0.45 * t,
            child: Container(
              width: _size,
              height: _size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: onHero.withValues(alpha: 0.45),
                  width: 2,
                ),
              ),
            ),
          ),
        );
      },
    );

    return SizedBox(
      width: _size,
      height: _size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          ring(0),
          ring(0.5),
          Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: onHero.withValues(alpha: 0.12),
            ),
            child: Center(
              child: Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: colors.secondary,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.wifi_off_rounded,
                  size: 36,
                  color: colors.onSecondary,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Status of the automatic reconnect: checking now, or waiting for the next try.
class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.checking, required this.checkedAt});

  final bool checking;
  final DateTime? checkedAt;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;
    final checked = checkedAt;

    return AppCard(
      highlighted: true,
      child: Row(
        children: [
          SizedBox(
            width: 40,
            height: 40,
            child: checking
                ? Padding(
              padding: const EdgeInsets.all(8),
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: colors.primary,
              ),
            )
                : Icon(Icons.autorenew_rounded,
                color: colors.primary, size: 24),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  checking
                      ? 'Checking your connection...'
                      : 'Reconnecting automatically',
                  style: texts.titleSmall,
                ),
                const SizedBox(height: 2),
                Text(
                  checked == null
                      ? 'We check every few seconds.'
                      : 'Last checked at ${_clock(checked)}. '
                      'We check every few seconds.',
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

/// One quick check: an icon tile, a title and a short line of advice.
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

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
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

/// "9:05 AM" style time, without depending on localisation setup.
String _clock(DateTime value) {
  final local = value.toLocal();
  final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final minute = local.minute.toString().padLeft(2, '0');
  final period = local.hour < 12 ? 'AM' : 'PM';
  return '$hour:$minute $period';
}