// lib/screens/main_shell.dart
import 'package:flutter/material.dart';

import '../navigation/omni_nav.dart';
import '../services/app_events.dart';
import '../services/offers_store.dart';
import '../services/photo_urls.dart';
import 'browse_screen.dart';
import 'home_screen.dart';
import 'inventory_screen.dart';
import 'my_offers_screen.dart';

/// Hosts the four main tabs. A tab is built the first time it is shown, then
/// kept alive, so switching tabs only changes which one is visible.
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  /// Tabs that have been built at least once.
  final Set<OmniTab> _built = {};

  @override
  void initState() {
    super.initState();
    OmniNav.select(OmniTab.home);
    _built.add(OmniTab.home);
    AppEvents.instance.start();
    OffersStore.instance.start();
  }

  @override
  void dispose() {
    AppEvents.instance.stop();
    OffersStore.instance.stop();
    // Signed photo URLs belong to the signed-in user. Drop them on sign out.
    PhotoUrls.instance.clear();
    super.dispose();
  }

  Widget _tab(OmniTab tab, OmniTab current) {
    if (!_built.contains(tab)) return const SizedBox.shrink();
    return TickerMode(
      // A hidden tab stops its spinners and other animations.
      enabled: tab == current,
      child: switch (tab) {
        OmniTab.home => const HomeScreen(),
        OmniTab.browse => const BrowseScreen(),
        OmniTab.inventory => const InventoryScreen(),
        OmniTab.trades => const MyOffersScreen(),
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<OmniTab>(
      valueListenable: OmniNav.current,
      builder: (context, current, _) {
        _built.add(current);
        return PopScope(
          // Back on Home leaves the app. Back on any other tab goes to Home.
          canPop: current == OmniTab.home,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) OmniNav.select(OmniTab.home);
          },
          child: IndexedStack(
            index: current.index,
            sizing: StackFit.expand,
            children: [for (final tab in OmniTab.values) _tab(tab, current)],
          ),
        );
      },
    );
  }
}