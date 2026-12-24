// lib/widgets/common/omni_app_bar.dart
import 'package:flutter/material.dart';

import '../../controllers/profile_avatar_controller.dart';
import '../../navigation/omni_nav.dart';
import '../../theme/theme.dart';
import '../notifications/notification_bell.dart';
import 'app_avatar.dart';
import 'theme_toggle_button.dart';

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

  /// Optional tab bar under the title.
  final PreferredSizeWidget? bottom;

  @override
  Size get preferredSize =>
      Size.fromHeight(kToolbarHeight + (bottom?.preferredSize.height ?? 0));

  @override
  Widget build(BuildContext context) {
    final canGoBack = !OmniNav.isTabRoute(context) && Navigator.canPop(context);

    return AppBar(
      title: title,
      automaticallyImplyLeading: canGoBack,
      bottom: bottom,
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
          radius: 16,
        ),
      ),
    );
  }
}