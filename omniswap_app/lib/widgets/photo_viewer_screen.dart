import 'package:flutter/material.dart';

import '../theme/theme.dart';

/// Full-screen photo viewer. Swipe between photos, pinch to zoom.
/// Shared by item pages so every photo opens the same way.
class PhotoViewerScreen extends StatefulWidget {
  const PhotoViewerScreen({
    super.key,
    required this.urls,
    this.initialIndex = 0,
  });

  final List<String> urls;
  final int initialIndex;

  @override
  State<PhotoViewerScreen> createState() => _PhotoViewerScreenState();
}

class _PhotoViewerScreenState extends State<PhotoViewerScreen> {
  late final PageController _pages =
  PageController(initialPage: widget.initialIndex);
  late int _index = widget.initialIndex;

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // Photos sit on a dark scrim in both modes, so use the on-media colour.
    final media = context.semantic.onMedia;

    return Scaffold(
      backgroundColor: colors.scrim,
      appBar: AppBar(
        backgroundColor: colors.scrim,
        foregroundColor: media,
        iconTheme: IconThemeData(color: media),
        centerTitle: true,
        titleTextStyle: context.texts.titleLarge?.copyWith(color: media),
        title: Text('${_index + 1}/${widget.urls.length}'),
      ),
      body: PageView.builder(
        controller: _pages,
        itemCount: widget.urls.length,
        onPageChanged: (i) => setState(() => _index = i),
        itemBuilder: (_, i) => InteractiveViewer(
          minScale: 1,
          maxScale: 4,
          child: Image.network(
            widget.urls[i],
            fit: BoxFit.contain,
            loadingBuilder: (context, child, progress) => progress == null
                ? child
                : Center(
              child: CircularProgressIndicator(color: media),
            ),
            errorBuilder: (_, __, ___) => Center(
              child: Icon(
                Icons.broken_image_outlined,
                color: media.withValues(alpha: 0.5),
                size: 48,
              ),
            ),
          ),
        ),
      ),
    );
  }
}