import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_limits.dart';
import '../models/inventory_item.dart';
import '../models/item_condition.dart';

// Re-exported so screens that import this file can still use ItemCondition.
export '../models/item_condition.dart';

/// An error the user can read. The message is shown as-is.
class ItemException implements Exception {
  const ItemException(this.message);

  final String message;

  @override
  String toString() => message;
}

class ItemService {
  ItemService({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  static const int maxPhotos = kMaxPhotosPerItem;
  static const String photoBucket = 'item-images';
  static const int signedUrlSeconds = 60 * 60;

  final SupabaseClient _client;

  String _requireUserId() {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw StateError('No signed-in user.');
    }
    return userId;
  }

  /// Adds an item to the signed-in user's inventory. It is not posted yet.
  /// Photos are uploaded first, then the item row, then the image rows.
  /// Returns the new item id.
  Future<String> addItemToInventory({
    required String title,
    required String description,
    required ItemCondition condition,
    required List<Uint8List> photos,
    int? manufactureYear,
  }) async {
    final userId = _requireUserId();
    if (photos.isEmpty || photos.length > maxPhotos) {
      throw ArgumentError('Add between 1 and $maxPhotos photos.');
    }

    final storage = _client.storage.from(photoBucket);
    final batch = DateTime.now().microsecondsSinceEpoch.toString();
    final uploadedPaths = <String>[];
    String? itemId;

    try {
      // 1. Upload photos. The first folder must be the user's id (see storage policies).
      for (var i = 0; i < photos.length; i++) {
        final path = '$userId/$batch/${i + 1}.jpg';
        await storage.uploadBinary(
          path,
          photos[i],
          fileOptions: const FileOptions(
            contentType: 'image/jpeg',
            upsert: false,
          ),
        );
        uploadedPaths.add(path);
      }

      // 2. Create the item.
      final item = await _client
          .from('items')
          .insert({
        'owner_id': userId,
        'title': title,
        'model_name': title,
        'description': description,
        'item_condition': condition.dbValue,
        'manufacture_year': manufactureYear,
      })
          .select('id')
          .single();
      final createdId = item['id'] as String;
      itemId = createdId;

      // 3. Link the photos to the item, in order.
      await _client.from('item_images').insert([
        for (var i = 0; i < uploadedPaths.length; i++)
          {
            'item_id': createdId,
            'position': i + 1,
            'storage_key': uploadedPaths[i],
          },
      ]);

      return createdId;
    } catch (_) {
      // Undo partial work so no orphan item or photos are left behind.
      if (itemId != null) {
        try {
          await _client.from('items').delete().eq('id', itemId);
        } catch (_) {}
      }
      await _discardUploads(storage, uploadedPaths);
      rethrow;
    }
  }

  /// The signed-in user's items that are available or in a trade, newest
  /// first. Traded items are hidden, because they now belong to someone else.
  /// Each item says whether a pending offer or a proposed trade holds it.
  Future<List<InventoryItem>> fetchMyInventory() async {
    final userId = _requireUserId();

    final response = await _client
        .from('items')
        .select(
      'id, title, description, item_condition, manufacture_year, post_id, '
          'status, item_images(storage_key, position)',
    )
        .eq('owner_id', userId)
        .inFilter('status', ['available', 'in_trade'])
        .isFilter('deleted_at', null)
        .order('created_at', ascending: false);

    final rows = _rowsOf(response);
    final itemIds = [for (final row in rows) row['id'] as String];

    final tradeByItem = await _tradeIdsByItem(itemIds);
    final heldIds = await _heldItemIds(itemIds);
    final allPaths = [
      for (final row in rows) ...InventoryItem.photoPathsFrom(row),
    ];
    final urlByPath = await _signPaths(allPaths);

    return [
      for (final row in rows)
        InventoryItem.fromRow(
          row,
          urlByPath,
          tradeId: tradeByItem[row['id'] as String],
          isHeld: heldIds.contains(row['id'] as String),
        ),
    ];
  }

  /// The open trade (status pending) that holds each item, by item id.
  /// Items not in a trade are left out.
  Future<Map<String, String>> _tradeIdsByItem(List<String> itemIds) async {
    if (itemIds.isEmpty) return {};

    final rows = await _client
        .from('trade_items')
        .select('item_id, trade_id, trades(status)')
        .inFilter('item_id', itemIds);

    return {
      for (final row in _rowsOf(rows))
        if ((row['trades'] as Map<String, dynamic>?)?['status'] == 'pending')
          row['item_id'] as String: row['trade_id'] as String,
    };
  }

  /// Items held by a pending offer or a proposed trade. Their content is
  /// frozen, so the owner cannot edit them until that offer or trade ends.
  Future<Set<String>> _heldItemIds(List<String> itemIds) async {
    if (itemIds.isEmpty) return {};
    final held = <String>{};

    final offerRows = _rowsOf(await _client
        .from('offer_items')
        .select('item_id, offers(status)')
        .inFilter('item_id', itemIds));
    for (final row in offerRows) {
      final offer = row['offers'] as Map<String, dynamic>?;
      if (offer?['status'] == 'pending') held.add(row['item_id'] as String);
    }

    final tradeRows = _rowsOf(await _client
        .from('trade_items')
        .select('item_id, trades(status)')
        .inFilter('item_id', itemIds));
    for (final row in tradeRows) {
      final trade = row['trades'] as Map<String, dynamic>?;
      if (trade?['status'] == 'proposed') held.add(row['item_id'] as String);
    }

    return held;
  }

  /// Saves edits to the title, description, condition and year.
  /// The title is also written to model_name, since they are the same value.
  /// Throws ItemException with a readable reason when the database refuses.
  Future<void> updateItem({
    required String itemId,
    required String title,
    required String description,
    required ItemCondition condition,
    int? manufactureYear,
  }) async {
    try {
      final rows = await _client
          .from('items')
          .update({
        'title': title,
        'model_name': title,
        'description': description,
        'item_condition': condition.dbValue,
        'manufacture_year': manufactureYear,
      })
          .eq('id', itemId)
          .eq('status', 'available')
          .isFilter('post_id', null)
          .isFilter('deleted_at', null)
          .select('id');

      // RLS matches zero rows while the item is posted, in a trade, or held
      // by a pending offer or a proposed trade.
      if (rows.isEmpty) {
        throw const ItemException(
          'This item cannot be edited right now. It may be in a post, a '
              'trade, or a pending offer.',
        );
      }
    } on PostgrestException catch (e) {
      throw ItemException(_messageFor(e));
    }
  }

  /// Changes an item's photos.
  /// [keptPaths] are existing photos, in the order they should appear.
  /// [newPhotos] are added after them. [removedPaths] are deleted from the
  /// database and from storage.
  Future<void> updateItemPhotos({
    required String itemId,
    required List<String> keptPaths,
    required List<String> removedPaths,
    required List<Uint8List> newPhotos,
  }) async {
    final userId = _requireUserId();
    final total = keptPaths.length + newPhotos.length;
    if (total < 1 || total > maxPhotos) {
      throw ArgumentError('An item needs between 1 and $maxPhotos photos.');
    }

    final storage = _client.storage.from(photoBucket);
    final batch = DateTime.now().microsecondsSinceEpoch.toString();
    final uploadedPaths = <String>[];

    try {
      // 1. Upload the new photos first. If this fails, the database is unchanged.
      for (var i = 0; i < newPhotos.length; i++) {
        final path = '$userId/$batch/${i + 1}.jpg';
        await storage.uploadBinary(
          path,
          newPhotos[i],
          fileOptions: const FileOptions(
            contentType: 'image/jpeg',
            upsert: false,
          ),
        );
        uploadedPaths.add(path);
      }

      // 2. Delete the rows for removed photos.
      for (final path in removedPaths) {
        await _client
            .from('item_images')
            .delete()
            .eq('item_id', itemId)
            .eq('storage_key', path);
      }

      // 3. Renumber the kept photos 1..n. Each kept photo's old position is at
      //    least its new position, and they are processed in order, so no
      //    position collides with one that has not moved yet.
      for (var i = 0; i < keptPaths.length; i++) {
        await _client
            .from('item_images')
            .update({'position': i + 1})
            .eq('item_id', itemId)
            .eq('storage_key', keptPaths[i]);
      }

      // 4. Add the new photos after the kept ones.
      if (uploadedPaths.isNotEmpty) {
        await _client.from('item_images').insert([
          for (var i = 0; i < uploadedPaths.length; i++)
            {
              'item_id': itemId,
              'position': keptPaths.length + i + 1,
              'storage_key': uploadedPaths[i],
            },
        ]);
      }
    } on PostgrestException catch (e) {
      await _discardUploads(storage, uploadedPaths);
      throw ItemException(_messageFor(e));
    } catch (_) {
      await _discardUploads(storage, uploadedPaths);
      rethrow;
    }

    // 5. Delete removed files from storage once the database has changed.
    //    If this fails, the files are only orphaned, not lost.
    if (removedPaths.isNotEmpty) {
      try {
        await storage.remove(removedPaths);
      } catch (_) {}
    }
  }

  /// Deletes an item through delete_item(). The database unposts it, cancels
  /// what depends on it, and either deletes it or keeps it as history. Only
  /// the photo files the database returns are removed here.
  Future<void> deleteItem({required String itemId}) async {
    _requireUserId();

    final List<String> paths;
    try {
      final data = await _client.rpc(
        'delete_item',
        params: {'p_item_id': itemId},
      );
      paths = [for (final p in (data as List? ?? const [])) p as String];
    } on PostgrestException catch (e) {
      final message = e.code == 'P0001' && e.message.isNotEmpty
          ? e.message
          : 'Could not delete the item. Please try again.';
      throw ItemException(message);
    }

    if (paths.isNotEmpty) {
      try {
        await _client.storage.from(photoBucket).remove(paths);
      } catch (_) {
        // The item is already gone. A leftover file is harmless.
      }
    }
  }

  /// Creates a signed URL for each private photo path.
  /// Returns a map of path to URL. Paths that fail are left out.
  Future<Map<String, String>> _signPaths(List<String> paths) async {
    if (paths.isEmpty) return {};

    final storage = _client.storage.from(photoBucket);
    final urls = <String, String>{};

    await Future.wait(paths.map((path) async {
      try {
        urls[path] = await storage.createSignedUrl(path, signedUrlSeconds);
      } catch (_) {
        // Skip this photo. The card will show a placeholder.
      }
    }));

    return urls;
  }

  Future<void> _discardUploads(StorageFileApi storage, List<String> paths) async {
    if (paths.isEmpty) return;
    try {
      await storage.remove(paths);
    } catch (_) {}
  }

  /// Errors raised by our SQL functions (code P0001) carry readable messages.
  static String _messageFor(PostgrestException e) {
    if (e.code == 'P0001' && e.message.isNotEmpty) return e.message;
    return 'Could not save your changes. Please try again.';
  }
}

List<Map<String, dynamic>> _rowsOf(Object? value) => [
  for (final e in (value as List<dynamic>? ?? const <dynamic>[]))
    e as Map<String, dynamic>,
];