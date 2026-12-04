import 'package:flutter/material.dart';

import '../theme/theme.dart';

/// The blue header block on the sign-in and profile screens.
/// Text inside it is automatically drawn in the on-primary colour.
class AppHero extends StatelessWidget {
  const AppHero({super.key, required this.child, this.safeTop = true});

  final Widget child;

  /// Set to false when an AppBar already sits above this block.
  final bool safeTop;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final onHero = theme.colorScheme.onPrimary;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: theme.colorScheme.primary,
        borderRadius: const BorderRadius.vertical(
          bottom: Radius.circular(AppRadius.xl),
        ),
      ),
      child: SafeArea(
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
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xl,
              AppSpacing.xl,
              AppSpacing.xl,
              AppSpacing.xxl,
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}