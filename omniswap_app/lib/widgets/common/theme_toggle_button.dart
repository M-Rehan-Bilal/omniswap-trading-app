import 'package:flutter/material.dart';

import '../../theme/theme.dart';

/// App bar icon that switches between light and dark mode.
/// The icon shows the mode you will switch to, so it is always clear what
/// a tap will do.
class ThemeToggleButton extends StatelessWidget {
  const ThemeToggleButton({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return IconButton(
      tooltip: isDark ? 'Switch to light mode' : 'Switch to dark mode',
      icon: Icon(
        isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
      ),
      onPressed: () => ThemeController.instance.setMode(
        isDark ? ThemeMode.light : ThemeMode.dark,
      ),
    );
  }
}