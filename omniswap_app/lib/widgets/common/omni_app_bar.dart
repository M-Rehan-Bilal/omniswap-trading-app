// lib/widgets/common/omni_app_bar.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../controllers/profile_avatar_controller.dart';
import '../../navigation/omni_nav.dart';
import '../../theme/theme.dart';
import '../notifications/notification_bell.dart';
import 'app_avatar.dart';
import 'theme_toggle_button.dart';

/// How far the bottom of the header dips in the middle, in logical pixels.
/// The sides sit this far above the centre, so the bar curves down from both
/// sides like a smile. Change it here to change every header in the app.
const double kHeaderCurveDepth = 22;

/// The one app bar used by every screen. Do not build an AppBar by hand.
///
/// Back arrow: shown when there is a previous screen to return to. A bottom-
/// bar tab has no previous screen, so it shows no arrow. A tab pushed from
/// another screen (for example Trades opened from Home) shows one.
///
/// Root screens ([isRoot]): also the notification bell with its unread badge
/// and the profile photo. Sub-screens show neither.
///
/// Every screen: the screen's own [actions], then the theme switch.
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

  /// Optional tab bar under the title. It sits inside the curved part.
  final PreferredSizeWidget? bottom;

  @override
  Size get preferredSize => Size.fromHeight(
    kToolbarHeight +
        (bottom?.preferredSize.height ?? 0) +
        kHeaderCurveDepth,
  );

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final onHeader = semantic.onMedia;
    final canGoBack = !OmniNav.isTabRoute(context) && Navigator.canPop(context);

    final tabs = bottom;
    final tabHeight = tabs?.preferredSize.height ?? 0;

    return AppBar(
      title: title,
      automaticallyImplyLeading: canGoBack,
      // The gradient is painted by flexibleSpace, so the bar itself is clear.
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
        painter: _CurvedHeaderPainter(
          depth: kHeaderCurveDepth,
          colors: [semantic.heroStart, semantic.heroEnd],
        ),
        child: const SizedBox.expand(),
      ),
      bottom: PreferredSize(
        preferredSize: Size.fromHeight(tabHeight + kHeaderCurveDepth),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (tabs != null) SizedBox(height: tabHeight, child: tabs),
            const SizedBox(height: kHeaderCurveDepth),
          ],
        ),
      ),
      actions: [
        ...actions,
        if (isRoot) const NotificationBell(),
        const ThemeToggleButton(),
        if (isRoot) const _ProfileButton(),
        const SizedBox(width: AppSpacing.xs),
      ],
    );
  }
}

/// Paints the navy header with a curved bottom edge. The sides end higher
/// than the centre, and a soft shadow sits under it.
class _CurvedHeaderPainter extends CustomPainter {
  const _CurvedHeaderPainter({required this.depth, required this.colors});

  final double depth;
  final List<Color> colors;

  static Path curvedPath(Size size, double depth) {
    final w = size.width;
    final h = size.height;
    return Path()
      ..moveTo(0, 0)
      ..lineTo(w, 0)
      ..lineTo(w, h - depth)
    // The control point sits below the box, so the centre of the curve
    // lands exactly on the bottom edge, and the sides rise by [depth].
      ..quadraticBezierTo(w / 2, h + depth, 0, h - depth)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final path = curvedPath(size, depth);

    canvas.drawShadow(path, Colors.black.withValues(alpha: 0.35), 6, false);

    final paint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: colors,
      ).createShader(Offset.zero & size);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _CurvedHeaderPainter old) =>
      old.depth != depth ||
          old.colors.first != colors.first ||
          old.colors.last != colors.last;
}

/// The profile photo. Opens Edit profile. It reads the shared controller, so
/// it updates as soon as the photo changes.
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