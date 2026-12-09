import 'package:flutter/material.dart';

import '../../theme/theme.dart';

/// The one app bar for every screen. Colours come from the theme. This
/// widget only decides the content: brand or title, actions and bottom.
class OmniAppBar extends StatelessWidget implements PreferredSizeWidget {
  const OmniAppBar({
    super.key,
    this.title,
    this.brand = false,
    this.actions = const [],
    this.bottom,
    this.leading,
    this.automaticallyImplyLeading = true,
  });

  /// Matches toolbarHeight in AppTheme.
  static const double toolbarHeight = 60;

  /// Screen title. Ignored when [brand] is true.
  final String? title;

  /// Shows the OmniSwap wordmark. Use it on the root tabs only.
  final bool brand;

  final List<Widget> actions;
  final PreferredSizeWidget? bottom;
  final Widget? leading;

  /// False on the root tabs, so no back arrow appears.
  final bool automaticallyImplyLeading;

  @override
  Size get preferredSize => Size.fromHeight(
    toolbarHeight + (bottom?.preferredSize.height ?? 0),
  );

  @override
  Widget build(BuildContext context) {
    final onBar = context.semantic.onMedia;

    return Theme(
      data: Theme.of(context).copyWith(
        // Compact touch targets (40 px) so up to four icons fit on small phones.
        visualDensity: VisualDensity.compact,
        // Text buttons in the bar (Edit, Mark all read) use the bar's text colour.
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(foregroundColor: onBar),
        ),
      ),
      child: AppBar(
        automaticallyImplyLeading: automaticallyImplyLeading,
        leading: leading,
        titleSpacing: brand ? AppSpacing.lg : null,
        title: brand
            ? const _Wordmark()
            : Text(
          title ?? '',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [...actions, const SizedBox(width: AppSpacing.xs)],
        bottom: bottom,
      ),
    );
  }
}

class _Wordmark extends StatelessWidget {
  const _Wordmark();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: colors.secondary,
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.swap_horiz_rounded,
            size: 18,
            color: colors.onSecondary,
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Text(
          'OmniSwap',
          style: context.texts.titleLarge?.copyWith(
            color: context.semantic.onMedia,
            letterSpacing: -0.3,
          ),
        ),
      ],
    );
  }
}