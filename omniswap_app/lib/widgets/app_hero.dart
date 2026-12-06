import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/theme.dart';

/// The header block on the welcome, home and profile screens.
/// A deep navy-to-cobalt gradient with two faint rings behind the content.
/// Text inside it is automatically drawn in white.
class AppHero extends StatelessWidget {
  const AppHero({
    super.key,
    required this.child,
    this.safeTop = true,
    this.padding = const EdgeInsets.fromLTRB(
      AppSpacing.xl,
      AppSpacing.xl,
      AppSpacing.xl,
      AppSpacing.xxl,
    ),
  });

  final Widget child;

  /// Set to false when an AppBar already sits above this block.
  final bool safeTop;

  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semantic;
    final onHero = semantic.onMedia;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      // Light status bar icons, because the header is always dark.
      value: safeTop ? SystemUiOverlayStyle.light : const SystemUiOverlayStyle(),
      child: Container(
        width: double.infinity,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [semantic.heroStart, semantic.heroEnd],
          ),
          borderRadius: const BorderRadius.vertical(
            bottom: Radius.circular(AppRadius.xl),
          ),
        ),
        child: Stack(
          children: [
            // Two faint rings. They only add depth, so they ignore taps.
            Positioned(
              top: -60,
              right: -50,
              child: _Ring(size: 200, color: onHero.withValues(alpha: 0.07)),
            ),
            Positioned(
              bottom: -70,
              left: -40,
              child: _Ring(size: 170, color: onHero.withValues(alpha: 0.05)),
            ),
            SafeArea(
              top: safeTop,
              bottom: false,
              child: Theme(
                data: theme.copyWith(
                  textTheme: theme.textTheme.apply(
                    bodyColor: onHero,
                    displayColor: onHero,
                  ),
                ),
                child: Padding(
                  padding: padding,
                  child: SizedBox(width: double.infinity, child: child),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Ring extends StatelessWidget {
  const _Ring({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: color, width: 28),
        ),
      ),
    );
  }
}