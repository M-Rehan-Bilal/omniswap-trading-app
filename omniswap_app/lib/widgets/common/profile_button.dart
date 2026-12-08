import 'package:flutter/material.dart';

import 'app_avatar.dart';

/// The profile photo in the app bar. Tapping it opens the profile screen.
class ProfileButton extends StatelessWidget {
  const ProfileButton({
    super.key,
    required this.name,
    required this.onTap,
    this.url,
  });

  final String name;
  final String? url;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: 'Profile',
      onPressed: onTap,
      icon: AppAvatar(name: name, url: url, radius: 14, ringed: true),
    );
  }
}