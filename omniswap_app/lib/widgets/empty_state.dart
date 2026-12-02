import 'package:flutter/material.dart';

import '../theme/omni_colors.dart';

/// Centered icon and message for a list with nothing in it.
/// Used inside scrollable lists, so pull-to-refresh still works.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 88, 32, 0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: const BoxDecoration(
              color: kOmniSelectedBg,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 28, color: kOmniBlue),
          ),
          const SizedBox(height: 16),
          Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: kOmniMuted,
              fontSize: 14,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}