import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_limits.dart';
import '../models/inventory_item.dart';
import '../models/item_condition.dart';
import 'app_events.dart';
import 'photo_urls.dart';

// Re-exported so screens that import this file can still use ItemCondition.
export '../models/item_condition.dart';

/// An error the user can read. The message is shown as-is.
class ItemException implements Exception {
  const ItemException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// One photo of an item, in the order it should be saved on the Edit Item
/// screen. An existing photo has its storage [path]. A new photo has [bytes],
/// which are uploaded when the edit is saved.
class ItemPhotoEdit {
  const ItemPhotoEdit.existing(String this.path) : bytes = null;
  const ItemPhotoEdit.added(Uint8List this.bytes) : path = null;

  final String? path;
  final Uint8List? bytes;
}

class ItemService {
  ItemService({SupabaseClient? client})
      : _client = client ?? Supabase.instance.client;

  static const int maxPhotos = kMaxPhotosPerItem;
  static const String photoBucket = 'item-images';

  static final Random _random = Random.secure();

  final SupabaseClient _client;

  /// Checks the title and description against the same limits as the forms
  /// and the database checks (RLS_Policies.txt, section 1t). Runs before any
  /// upload, so a bad value is refused without touching storage.
  static void checkTextLengths({
    required String title,
    required String description,
  }) {
    final cleanTitle = title.trim();
    if (cleanTitle.isEmpty) {
      throw const ItemException('Enter a title.');
    }
    if (cleanTitle.runes.length > kMaxItemTitleLength) {
      throw ItemException(
        'Keep the title to $kMaxItemTitleLength characters or fewer.',
      );
    }
    if (description.runes.length > kMaxItemDescriptionLength) {
      throw ItemException(
        'Keep the description to $kMaxItemDescriptionLength characters or fewer.',
      );
    }
  }

  String _requireUserId() {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw StateError('No signed-in user.');
    }
    return userId;
  }

  /// A new storage name in the user's own folder, such as
  /// "<user id>/3f9ac1...e0.jpg". The name is random, so it has never been
  /// used, and an existing file is never overwritten.
  String _newPhotoPath(String userId) {
    final hex = List<String>.generate(
      16,
          (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    return '$userId/$hex.jpg';
  }

  /// Asks Storage to remove these files. The database refuses any file that a
  /// photo row or a history snapshot still uses, so only unused files are
  /// deleted. A failure is ignored, because a file that stays only costs a
  /// little storage.
  Future<void> _removeFiles(List<String> paths) async {
    if (paths.isEmpty) return;
    try {
      await _client.storage.from(photoBucket).remove(paths);
    } catch (_) {}
  }

  /// Signed URLs for the given photo paths. PhotoUrls signs them in batches
  /// and keeps them for reuse, so each photo is requested once.
  Future<Map<String, String>> _signPaths(Iterable<String> paths) =>
      PhotoUrls.instance.signAll(paths);

  /// Adds an item to the signed-in user's inventory. It is not posted yet.
  /// Photos are uploaded first, then the item row, then the photo rows.
  /// If a later step fails, the new item is removed and its uploaded files
  /// are removed. Returns the new item id.
  Future<String> addItemToInventory({
    required String title,
    required String description,
    required ItemCondition condition,
    required List<Uint8List> photos,
    int? manufactureYear,
  }) async {
    final userId = _requireUserId();
    checkTextLengths(title: title, description: description);
    if (photos.isEmpty || photos.length > maxPhotos) {
      throw ArgumentError('Add between 1 and $maxPhotos photos.');
    }

    final storage = _client.storage.from(photoBucket);
    final uploadedPaths = <String>[];
    String? itemId;

    try {
      // 1. Upload photos under new, unique names, in order.
      for (final bytes in photos) {
        final path = _newPhotoPath(userId);
        await storage.uploadBinary(
          path,
          bytes,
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

      // 3. Link the photos to the item. The first one is the cover.
      await _client.from('item_images').insert([
        for (var i = 0; i < uploadedPaths.length; i++)
          {
            'item_id': createdId,
            'position': i + 1,
            'storage_key': uploadedPaths[i],
          },
      ]);

      AppEvents.instance.markChanged({AppDataKind.listings});
      return createdId;
    } catch (_) {
      // Remove the item first. Its photo rows go with it, so the files are
      // no longer referred to and can be removed.
      if (itemId != null) {
        await _undoNewItem(itemId);
      }
      await _removeFiles(uploadedPaths);
      rethrow;
    }
  }

  /// Removes an item that was created in this call and never finished.
  /// A new item has no history, so delete_item removes it completely.
  Future<void> _undoNewItem(String itemId) async {
    try {
      await _client.rpc('delete_item', params: {'p_item_id': itemId});
    } catch (_) {
      // Nothing else depends on this. The item stays only if this fails.
    }
  }

  /// The signed-in user's items that are available or in a trade, newest
  /// first. Traded items are hidden, because they now belong to someone else.
  /// Hidden (replaced or removed) photos are never shown.
  Future<List<InventoryItem>> fetchMyInventory() async {
    final userId = _requireUserId();

    final response = await _client
        .from('items')
        .select(
      'id, title, description, item_condition, manufacture_year, post_id, '
          'status, item_images(storage_key, position, removed_at)',
    )
        .eq('owner_id', userId)
        .inFilter('status', ['available', 'in_trade'])
        .isFilter('deleted_at', null)
        .order('created_at', ascending: false);

    final rows = [
      for (final row in _rowsOf(response)) _withVisiblePhotos(row),
    ];
    final itemIds = [for (final row in rows) row['id'] as String];
    final allPaths = [
      for (final row in rows) ...InventoryItem.photoPathsFrom(row),
    ];

    // Start the three lookups together. Each one starts when it is called.
    final tradeFuture = _tradeIdsByItem(itemIds);
    final heldFuture = _heldItemIds(itemIds);
    final urlFuture = _signPaths(allPaths);

    final tradeByItem = await tradeFuture;
    final heldIds = await heldFuture;
    final urlByPath = await urlFuture;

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

  /// Keeps only the photos that are not hidden. RLS already hides them, so
  /// this is a second guard.
  Map<String, dynamic> _withVisiblePhotos(Map<String, dynamic> row) {
    final images = [
      for (final image in (row['item_images'] as List<dynamic>? ?? const []))
        image as Map<String, dynamic>,
    ].where((image) => image['removed_at'] == null).toList();

    return {...row, 'item_images': images};
  }

  /// The open trade (status pending) that holds each item, by item id.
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

  /// Saves every change made on the Edit Item screen in one database call.
  ///
  /// [photos] is the full photo list, in the order it should be saved, with
  /// the cover first. Existing photos keep their stored path. New photos are
  /// uploaded first. save_item_edit() then saves the details, hides the photos
  /// that were removed, and sets the order, all in one transaction. If
  /// anything fails, nothing changes and the new uploads are removed again.
  ///
  /// [originalPaths] are the photos the screen loaded. The database refuses
  /// the save if the item no longer has exactly these photos, so a stale
  /// screen cannot overwrite newer data.
  Future<void> saveItemEdit({
    required String itemId,
    required String title,
    required String description,
    required ItemCondition condition,
    required int? manufactureYear,
    required List<ItemPhotoEdit> photos,
    required List<String> originalPaths,
  }) async {
    final userId = _requireUserId();
    checkTextLengths(title: title, description: description);
    if (photos.isEmpty || photos.length > maxPhotos) {
      throw ItemException('An item needs between 1 and $maxPhotos photos.');
    }

    final storage = _client.storage.from(photoBucket);
    final uploadedPaths = <String>[];
    var removedPaths = <String>[];
    var saved = false;

    try {
      // 1. Upload the new photos, and build the final list in order.
      final finalPaths = <String>[];
      for (final photo in photos) {
        final stored = photo.path;
        if (stored != null) {
          finalPaths.add(stored);
          continue;
        }
        final path = _newPhotoPath(userId);
        await storage.uploadBinary(
          path,
          photo.bytes!,
          fileOptions: const FileOptions(
            contentType: 'image/jpeg',
            upsert: false,
          ),
        );
        uploadedPaths.add(path);
        finalPaths.add(path);
      }

      removedPaths = [
        for (final path in originalPaths)
          if (!finalPaths.contains(path)) path,
      ];

      // 2. Save everything in one transaction.
      await _client.rpc('save_item_edit', params: {
        'p_item_id': itemId,
        'p_title': title,
        'p_description': description,
        'p_condition': condition.dbValue,
        'p_year': manufactureYear,
        'p_photo_keys': finalPaths,
        'p_expected_keys': originalPaths,
      });
      saved = true;
      AppEvents.instance.markChanged({AppDataKind.listings});
    } on PostgrestException catch (e) {
      debugPrint('save_item_edit failed: code=${e.code}, '
          'message=${e.message}, details=${e.details}, hint=${e.hint}');
      throw ItemException(_messageFor(e));
    } on StorageException catch (e) {
      debugPrint('Item photo upload failed: ${e.message}');
      throw const ItemException(
        'Could not upload the photos. Check your connection and try again.',
      );
    } finally {
      if (saved) {
        // Hidden photos are removed from storage. The database refuses any
        // file that a trade or offer still refers to, so that is safe.
        await _removeFiles(removedPaths);
      } else {
        // Nothing was saved, so the new uploads are unused and can go.
        await _removeFiles(uploadedPaths);
      }
    }
  }

  /// Deletes an item through delete_item(). An item with history is only
  /// hidden from inventory, and its photos stay. An item with no history is
  /// removed. Its files are then removed, unless the database still needs them.
  Future<void> deleteItem({
    required String itemId,
    required List<String> photoPaths,
  }) async {
    _requireUserId();

    try {
      await _client.rpc('delete_item', params: {'p_item_id': itemId});
    } on PostgrestException catch (e) {
      final message = e.code == 'P0001' && e.message.isNotEmpty
          ? e.message
          : 'Could not delete the item. Please try again.';
      throw ItemException(message);
    }

    await _removeFiles(photoPaths);
    AppEvents.instance.markChanged({AppDataKind.listings});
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