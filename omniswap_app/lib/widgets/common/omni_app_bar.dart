// lib/widgets/common/omni_app_bar.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../controllers/profile_avatar_controller.dart';
import '../../theme/theme.dart';
import '../notifications/notification_bell.dart';
import 'app_avatar.dart';
import 'omni_hero.dart';
import 'theme_toggle_button.dart';

/// The one scaffold for every screen. Use it instead of Scaffold.
///
/// The body starts at the curve line, so its content scrolls under the
/// header, the same way on every screen. The header is painted on top.
/// The first widget of any body needs at least kHeaderCurveDepth of top
/// padding, or the curve covers it.
///
/// While the keyboard is open, the floating action button is hidden. Scaffold
/// lifts the FAB above the keyboard, which put it over the search results.
class OmniScaffold extends StatelessWidget {
  const OmniScaffold({
    super.key,
    required this.appBar,
    required this.body,
    this.floatingActionButton,
    this.floatingActionButtonLocation,
    this.bottomNavigationBar,
    this.resizeToAvoidBottomInset,
  });

  final OmniAppBar appBar;
  final Widget body;
  final Widget? floatingActionButton;
  final FloatingActionButtonLocation? floatingActionButtonLocation;
  final Widget? bottomNavigationBar;
  final bool? resizeToAvoidBottomInset;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);

    // True while the on-screen keyboard is up. Reading viewInsets here makes
    // this widget rebuild when the keyboard opens or closes.
    final keyboardOpen = media.viewInsets.bottom > 0;

    // Where the curve line sits. The body starts here, under the header.
    final bodyTop =
        media.padding.top + appBar.preferredSize.height - kHeaderCurveDepth;

    final fab = floatingActionButton;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: appBar,
      floatingActionButton: fab == null
          ? null
          : _HideWhileTyping(
        visible: !keyboardOpen,
        child: fab,
      ),
      floatingActionButtonLocation: floatingActionButtonLocation,
      bottomNavigationBar: bottomNavigationBar,
      resizeToAvoidBottomInset: resizeToAvoidBottomInset,
      body: MediaQuery(
        // The header already covers the status bar, so screens must not
        // add their own top padding.
        data: media.removePadding(removeTop: true),
        child: Padding(
          padding: EdgeInsets.only(top: bodyTop),
          child: body,
        ),
      ),
    );
  }
}

/// Shrinks and disables a floating button while [visible] is false. The
/// widget stays in the tree, so Scaffold does not run its own FAB transition,
/// and taps pass through to the content underneath.
class _HideWhileTyping extends StatelessWidget {
  const _HideWhileTyping({required this.visible, required this.child});

  final bool visible;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !visible,
      child: AnimatedScale(
        scale: visible ? 1 : 0,
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOut,
        child: child,
      ),
    );
  }
}

/// The one app bar used by every screen. Do not build an AppBar by hand.
///
/// Header buttons (text and icon) always use the header's light colour,
/// so they stay visible on the blue header in both themes.
class OmniAppBar extends StatelessWidget implements PreferredSizeWidget {
  const OmniAppBar({
    super.key,
    this.title,
    this.isRoot = false,
    this.actions = const [],
    this.bottom,
  });

  final Widget? title;

  /// True for the four tab screens. Adds the bell and the profile photo.
  final bool isRoot;

  /// Screen-specific actions. They appear before the shared ones.
  final List<Widget> actions;

  /// Optional content under the title, inside the curved header. Used for
  /// tab bars.
  final PreferredSizeWidget? bottom;

  /// Toolbar, plus the bottom content, plus the curve. The status bar is
  /// added by the AppBar itself.
  @override
  Size get preferredSize => Size.fromHeight(
    kToolbarHeight +
        (bottom?.preferredSize.height ?? 0) +
        kHeaderCurveDepth,
  );

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final colors = context.colors;
    final onHeader = semantic.onMedia;
    // Only a pushed screen gets a back arrow. Tabs live on the first route
    // (inside MainShell), so they never show one.
    final canGoBack = ModalRoute.of(context)?.isFirst == false;

    final tabs = bottom;
    final tabHeight = tabs?.preferredSize.height ?? 0;

    final headerActions = <Widget>[
      ...actions,
      if (isRoot) const NotificationBell(),
      const ThemeToggleButton(),
      if (isRoot) const _ProfileButton(),
    ];

    return AppBar(
      title: title,
      automaticallyImplyLeading: canGoBack,
      // Every surface is transparent. The painted header is the only
      // background, so no screen can add a second layer behind the curve.
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      foregroundColor: onHeader,
      iconTheme: IconThemeData(color: onHeader),
      actionsIconTheme: IconThemeData(color: onHeader),
      titleTextStyle: context.texts.titleLarge?.copyWith(
        color: onHeader,
        fontWeight: FontWeight.w800,
      ),
      systemOverlayStyle: SystemUiOverlayStyle.light,
      flexibleSpace: CustomPaint(
        painter: OmniHeroPainter(
          gradient: [semantic.heroStart, semantic.heroEnd],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          curveDepth: kHeaderCurveDepth,
          glowTop: onHeader.withValues(alpha: 0.08),
          glowBottom: colors.secondary.withValues(alpha: 0.12),
          drawShadow: true,
        ),
        child: const SizedBox.expand(),
      ),
      bottom: PreferredSize(
        preferredSize: Size.fromHeight(tabHeight + kHeaderCurveDepth),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (tabs != null) SizedBox(height: tabHeight, child: tabs),
            const SizedBox(height: kHeaderCurveDepth),
          ],
        ),
      ),
      actions: [
        // The Theme widget also applies its own IconTheme, which would
        // override the AppBar's white icons. So the header colour is set
        // here for icons, icon buttons and text buttons together.
        Theme(
          data: Theme.of(context).copyWith(
            iconTheme: IconThemeData(color: onHeader),
            iconButtonTheme: IconButtonThemeData(
              style: IconButton.styleFrom(foregroundColor: onHeader),
            ),
            textButtonTheme: TextButtonThemeData(
              style: TextButton.styleFrom(foregroundColor: onHeader),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: headerActions,
          ),
        ),
        const SizedBox(width: AppSpacing.xs),
      ],
    );
  }
}

/// The profile photo. Opens Edit profile, and updates as soon as the photo
/// changes.
class _ProfileButton extends StatefulWidget {
  const _ProfileButton();

  @override
  State<_ProfileButton> createState() => _ProfileButtonState();
}

class _ProfileButtonState extends State<_ProfileButton> {
  final ProfileAvatarController _profile = ProfileAvatarController.instance;

  @override
  void initState() {
    super.initState();
    _profile.ensureLoaded();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _profile,
      builder: (context, _) => IconButton(
        tooltip: 'Profile',
        onPressed: () => Navigator.pushNamed(context, '/profile'),
        icon: AppAvatar(
          name: _profile.displayName,
          url: _profile.avatarUrl,
          radius: 15,
          ringed: true,
        ),
      ),
    );
  }
}