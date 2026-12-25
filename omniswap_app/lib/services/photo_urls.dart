// lib/services/photo_urls.dart
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Signed URLs for private item photos, shared by every screen.
///
///  * Batching: all paths a screen needs are signed in one request.
///  * Reuse: a URL is kept for most of its life. Flutter caches images by URL,
///    so the same URL means the image is served from memory instead of being
///    downloaded again.
class PhotoUrls {
  PhotoUrls._();

  static final PhotoUrls instance = PhotoUrls._();

  static const String bucket = 'item-images';

  /// Lifetime requested from Storage, in seconds.
  static const int _lifetimeSeconds = 60 * 60;

  /// A cached URL is reused until it is this old, so none is handed out close
  /// to expiry.
  static const Duration _reuseFor = Duration(minutes: 50);

  /// Keeps memory bounded.
  static const int _maxEntries = 2000;

  /// Storage signs a batch of paths per call. Longer lists are split.
  static const int _batchSize = 100;

  final Map<String, _Signed> _cache = {};

  /// Signed URL for each path, keyed by path. A path that cannot be signed is
  /// left out of the result, and the caller shows a placeholder.
  Future<Map<String, String>> signAll(Iterable<String> paths) async {
    final now = DateTime.now();
    final result = <String, String>{};
    final missing = <String>[];

    for (final path in paths) {
      final hit = _cache[path];
      if (hit != null && now.difference(hit.at) < _reuseFor) {
        result[path] = hit.url;
      } else {
        missing.add(path);
      }
    }
    if (missing.isEmpty) return result;

    final storage = Supabase.instance.client.storage.from(bucket);

    for (var start = 0; start < missing.length; start += _batchSize) {
      final end = start + _batchSize < missing.length
          ? start + _batchSize
          : missing.length;
      final batch = missing.sublist(start, end);

      try {
        final signed = await storage.createSignedUrls(batch, _lifetimeSeconds);
        final stamp = DateTime.now();

        // Keep the cache bounded before adding this batch.
        if (_cache.length + signed.length > _maxEntries) _cache.clear();

        for (final item in signed) {
          // A path that could not be signed has no URL. Checking the URL,
          // instead of an error field, works with every version of the
          // response type.
          final String? url = item.signedUrl;
          if (url == null || url.isEmpty) continue;

          _cache[item.path] = _Signed(url, stamp);
          result[item.path] = url;
        }
      } catch (e) {
        // This batch is left out. Its photos show placeholders.
        debugPrint('Signing photo URLs failed: $e');
      }
    }
    return result;
  }

  /// Forgets every signed URL. Call when the user signs out.
  void clear() => _cache.clear();
}

class _Signed {
  const _Signed(this.url, this.at);

  final String url;
  final DateTime at;
}