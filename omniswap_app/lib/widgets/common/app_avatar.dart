import 'package:flutter/material.dart';

import '../../theme/theme.dart';

/// The profile photo, or the first letter of the name if there is no photo.
class AppAvatar extends StatelessWidget {
  const AppAvatar({
    super.key,
    required this.name,
    this.url,
    this.radius = 26,
    this.ringed = false,
  });

  final String name;
  final String? url;
  final double radius;

  /// Adds the yellow ring used on profile headers.
  final bool ringed;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final photo = url;
    final trimmed = name.trim();
    final initial = trimmed.isEmpty ? '?' : trimmed[0].toUpperCase();

    final avatar = CircleAvatar(
      radius: radius,
      backgroundColor: colors.primaryContainer,
      backgroundImage: photo == null ? null : NetworkImage(photo),
      child: photo == null
          ? Text(
        initial,
        style: context.texts.titleMedium?.copyWith(
          color: colors.primary,
          fontSize: radius * 0.7,
        ),
      )
          : null,
    );

    if (!ringed) return avatar;

    return Container(
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(color: colors.secondary, shape: BoxShape.circle),
      child: avatar,
    );
  }
}