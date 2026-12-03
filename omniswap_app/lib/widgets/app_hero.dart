import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// The blue header block at the top of the sign-in and profile screens.
class AppHero extends StatelessWidget {
  const AppHero({super.key, required this.child, this.safeTop = true});

  final Widget child;

  /// Set to false when an AppBar already sits above this block.
  final bool safeTop;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: context.colors.primary,
        borderRadius: const BorderRadius.vertical(
          bottom: Radius.circular(AppRadius.hero),
        ),
      ),
      child: SafeArea(
        top: safeTop,
        bottom: false,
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
    );
  }
}