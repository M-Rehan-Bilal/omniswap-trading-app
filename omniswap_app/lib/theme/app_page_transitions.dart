import 'package:flutter/material.dart';

/// Fades pages in on every platform, so navigation feels the same everywhere.
class FadeOnlyPageTransitionsBuilder extends PageTransitionsBuilder {
  const FadeOnlyPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
      PageRoute<T> route,
      BuildContext context,
      Animation<double> animation,
      Animation<double> secondaryAnimation,
      Widget child,
      ) {
    return FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
      child: child,
    );
  }
}