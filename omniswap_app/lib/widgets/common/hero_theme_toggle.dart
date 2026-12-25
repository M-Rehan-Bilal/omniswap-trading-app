// lib/widgets/common/hero_theme_toggle.dart
import 'package:flutter/material.dart';

import '../../theme/theme.dart';
import 'theme_toggle_button.dart';

/// The theme switch, drawn in the hero's light colour so it reads on the dark
/// gradient in both modes. Put it at the top of any hero header.
class HeroThemeToggle extends StatelessWidget {
  const HeroThemeToggle({super.key});

  @override
  Widget build(BuildContext context) {
    final onHero = context.semantic.onMedia;

    return Align(
      alignment: Alignment.centerRight,
      child: Theme(
        data: Theme.of(context).copyWith(
          iconTheme: IconThemeData(color: onHero),
          iconButtonTheme: IconButtonThemeData(
            style: IconButton.styleFrom(foregroundColor: onHero),
          ),
        ),
        child: const ThemeToggleButton(),
      ),
    );
  }
}