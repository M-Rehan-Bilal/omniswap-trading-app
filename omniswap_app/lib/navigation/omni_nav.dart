// lib/navigation/omni_nav.dart
import 'package:flutter/material.dart';

import '../widgets/omni_bottom_bar.dart';

/// Moves between the four bottom-bar tabs.
///
/// Every tab is pushed on top of the app's first route, and the other tabs
/// are removed, so the stack never holds more than one tab. The first route
/// is never replaced: it holds AuthGate, which decides the sign-in screen,
/// and logout returns to it.
abstract final class OmniNav {
  /// Route argument that marks a route as a bottom-bar tab. The app bar hides
  /// its back arrow on these routes, because a tab has no previous screen.
  static const String tabArgument = 'omni-tab';

  static const Map<OmniTab, String> _routes = {
    OmniTab.browse: '/browse',
    OmniTab.inventory: '/inventory',
    OmniTab.trades: '/trades',
  };

  /// Switches to [tab]. [current] is the tab the caller shows, so tapping the
  /// tab you are already on does nothing.
  static Future<Object?> goToTab(
      BuildContext context,
      OmniTab tab, {
        required OmniTab current,
      }) {
    if (tab == current) return Future<Object?>.value();

    final navigator = Navigator.of(context);
    if (tab == OmniTab.home) {
      navigator.popUntil((route) => route.isFirst);
      return Future<Object?>.value();
    }

    return navigator.pushNamedAndRemoveUntil<Object?>(
      _routes[tab]!,
          (route) => route.isFirst,
      arguments: tabArgument,
    );
  }

  /// True when the current route is a bottom-bar tab.
  static bool isTabRoute(BuildContext context) =>
      ModalRoute.of(context)?.settings.arguments == tabArgument;
}