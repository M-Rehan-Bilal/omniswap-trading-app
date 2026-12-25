// lib/navigation/omni_nav.dart
import 'package:flutter/material.dart';

import '../services/app_events.dart';
import '../widgets/omni_bottom_bar.dart';

export '../widgets/omni_bottom_bar.dart' show OmniTab;

/// Tabs are not routes. They are panes inside MainShell, so switching tabs
/// only changes which pane is visible. Their state survives the switch.
abstract final class OmniNav {
  /// Kept so older call sites still compile. Not used any more.
  static const String tabArgument = 'omni-tab';

  /// The tab on screen. MainShell listens to it.
  static final ValueNotifier<OmniTab> current = ValueNotifier(OmniTab.home);

  static void select(OmniTab tab) {
    if (current.value != tab) current.value = tab;
  }

  /// Closes every pushed screen, then shows [tab]. Use this when you have a
  /// NavigatorState but no BuildContext.
  static void showTab(NavigatorState navigator, OmniTab tab) {
    navigator.popUntil((route) => route.isFirst);
    select(tab);
  }

  /// Bottom-bar tap. [current] is kept so existing call sites still compile.
  static Future<Object?> goToTab(
      BuildContext context,
      OmniTab tab, {
        required OmniTab current,
      }) {
    showTab(Navigator.of(context), tab);
    return Future<Object?>.value();
  }

  /// The data kinds a tab shows. A change to any other kind never reloads it.
  static Set<AppDataKind> watchesFor(OmniTab tab) => switch (tab) {
    OmniTab.home => const {
      AppDataKind.listings,
      AppDataKind.offers,
      AppDataKind.trades,
    },
    OmniTab.browse => const {AppDataKind.listings, AppDataKind.trades},
    OmniTab.inventory => const {
      AppDataKind.listings,
      AppDataKind.trades,
      AppDataKind.offers,
    },
    OmniTab.trades => const {AppDataKind.offers, AppDataKind.trades},
  };
}

/// A tab that was refreshed less than this long ago, and is stale, waits
/// this long before the next reload. Stops quick back-and-forth taps from
/// reloading again and again.
const Duration _staleGap = Duration(seconds: 15);

/// A tab that is not stale is refreshed silently when it is shown, but only
/// if its data is older than this.
const Duration _maxAge = Duration(minutes: 5);

/// Keeps a tab's data fresh without reloading it on every visit.
///
/// Rules:
///  * A tab loads when its screen is first built (its own initState does that).
///  * A change to a kind the tab shows reloads it at once if it is visible.
///    Otherwise the tab is marked stale.
///  * A stale tab reloads when it is shown, once [_staleGap] has passed since
///    its last load.
///  * A fresh tab reloads silently when it is shown, once [_maxAge] has passed.
///  * Changes to other kinds are ignored.
///  * Pull to refresh still works through each screen's own method.
///
/// Subclasses that override dispose() must call super.dispose().
mixin TabRefresh<T extends StatefulWidget> on State<T> {
  /// The tab this screen belongs to.
  OmniTab get tab;

  /// Reloads this tab's data.
  Future<void> reloadTab();

  bool _stale = false;
  bool _reloading = false;
  bool _again = false;
  DateTime _loadedAt = DateTime.now();

  bool get _shown => OmniNav.current.value == tab;

  Set<AppDataKind> get _watches => OmniNav.watchesFor(tab);

  @override
  void initState() {
    super.initState();
    _loadedAt = DateTime.now(); // the screen's own initState load
    OmniNav.current.addListener(_onTabChanged);
    AppEvents.instance.addListener(_onDataChanged);
  }

  @override
  void dispose() {
    OmniNav.current.removeListener(_onTabChanged);
    AppEvents.instance.removeListener(_onDataChanged);
    super.dispose();
  }

  void _onDataChanged() {
    if (!AppEvents.instance.changed.any(_watches.contains)) return;
    if (!_shown) {
      _stale = true;
      return;
    }
    if (_reloading) {
      // A change arrived during a reload. Run once more when it finishes.
      _again = true;
      return;
    }
    _reload();
  }

  void _onTabChanged() {
    if (!_shown || _reloading) return;
    final age = DateTime.now().difference(_loadedAt);
    final due = _stale ? age >= _staleGap : age >= _maxAge;
    if (due) _reload();
  }

  Future<void> _reload() async {
    _reloading = true;
    _stale = false;
    _again = false;
    try {
      await reloadTab();
      _loadedAt = DateTime.now();
    } catch (e) {
      // Keep the old data on screen. Try again on the next visit. Do not
      // retry at once, or a broken request would loop.
      debugPrint('Tab reload failed: $e');
      _stale = true;
    } finally {
      _reloading = false;
    }

    if (!mounted) return;
    if (_again) {
      if (_shown) {
        _reload();
      } else {
        _stale = true;
      }
    }
  }
}