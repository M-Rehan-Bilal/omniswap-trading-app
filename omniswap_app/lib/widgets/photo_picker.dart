import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../theme/theme.dart';
import 'common/common.dart';

/// Asks the user to take a photo or choose one from the gallery.
/// Returns the photo bytes, or null if the user cancels or the picker fails.
Future<Uint8List?> pickPhotoBytes(BuildContext context) async {
  final source = await showModalBottomSheet<ImageSource>(
    context: context,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
    ),
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_outlined),
            title: const Text('Take photo'),
            onTap: () => Navigator.pop(sheetContext, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Choose from gallery'),
            onTap: () => Navigator.pop(sheetContext, ImageSource.gallery),
          ),
        ],
      ),
    ),
  );

  if (source == null) return null;

  try {
    final picked = await ImagePicker().pickImage(
      source: source,
      imageQuality: 80, // smaller uploads
      maxWidth: 1600,
      maxHeight: 1600,
    );
    if (picked == null) return null;
    return await picked.readAsBytes();
  } catch (_) {
    if (context.mounted) {
      showAppMessage(
        context,
        'Could not open the camera or gallery. Check the app permissions.',
      );
    }
    return null;
  }
}