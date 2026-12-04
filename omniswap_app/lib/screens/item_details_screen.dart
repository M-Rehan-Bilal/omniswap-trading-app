import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/app_limits.dart';
import '../models/inventory_item.dart';
import '../models/item_condition.dart';
import '../services/item_service.dart';
import '../theme/theme.dart';
import '../widgets/common/common.dart';
import '../widgets/photo_picker.dart';

/// One photo on the details screen. An existing photo has a storage path.
/// A photo picked in this session has only bytes until save uploads it.
class _PhotoDraft {
  _PhotoDraft.existing({required this.path, required this.url}) : bytes = null;

  _PhotoDraft.added(this.bytes)
      : path = null,
        url = null;

  final String? path;
  final String? url;
  final Uint8List? bytes;

  bool get isNew => bytes != null;
}

class ItemDetailsScreen extends StatefulWidget {
  const ItemDetailsScreen({super.key, required this.item});

  final InventoryItem item;

  @override
  State<ItemDetailsScreen> createState() => _ItemDetailsScreenState();
}

class _ItemDetailsScreenState extends State<ItemDetailsScreen> {
  final ItemService _service = ItemService();

  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _yearController;
  late ItemCondition _condition;
  late List<_PhotoDraft> _photos;

  int _photoIndex = 0;
  bool _editing = false;
  bool _saving = false;

  /// Posted items are view-only. The database enforces the same rule.
  bool get _locked => widget.item.isPosted;

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController();
    _descriptionController = TextEditingController();
    _yearController = TextEditingController();
    _fillFromItem();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _yearController.dispose();
    super.dispose();
  }

  void _fillFromItem() {
    final item = widget.item;
    _titleController.text = item.title;
    _descriptionController.text = item.description;
    _yearController.text = item.manufactureYear?.toString() ?? '';
    _condition = item.condition;
    _photos = [
      for (final path in item.photoPaths)
        _PhotoDraft.existing(path: path, url: item.urlByPath[path]),
    ];
  }

  void _showMessage(String text) {
    if (!mounted) return;
    showAppMessage(context, text);
  }

  void _startEditing() {
    if (_locked) {
      _showMessage('Remove the post to edit this item.');
      return;
    }
    setState(() => _editing = true);
  }

  void _cancelEditing() {
    setState(() {
      _fillFromItem();
      _photoIndex = 0;
      _editing = false;
    });
  }

  Future<void> _addPhoto() async {
    if (_photos.length >= kMaxPhotosPerItem) {
      _showMessage('You can add up to $kMaxPhotosPerItem photos.');
      return;
    }
    final bytes = await pickPhotoBytes(context);
    if (bytes == null || !mounted) return;
    setState(() => _photos.add(_PhotoDraft.added(bytes)));
  }

  void _removePhoto(int index) {
    setState(() => _photos.removeAt(index));
  }

  Future<void> _save() async {
    if (_locked) {
      _showMessage('Remove the post to edit this item.');
      return;
    }

    final title = _titleController.text.trim();
    final yearText = _yearController.text.trim();

    if (_photos.isEmpty) {
      _showMessage('Keep at least one photo.');
      return;
    }
    if (title.isEmpty) {
      _showMessage('Enter a title.');
      return;
    }

    int? year;
    if (yearText.isNotEmpty) {
      year = int.tryParse(yearText);
      if (year == null || year < 1900 || year > 2100) {
        _showMessage('Enter a manufacture year between 1900 and 2100.');
        return;
      }
    }

    final keptPaths = [
      for (final photo in _photos)
        if (!photo.isNew) photo.path!,
    ];
    final newPhotos = [
      for (final photo in _photos)
        if (photo.isNew) photo.bytes!,
    ];
    final removedPaths = [
      for (final path in widget.item.photoPaths)
        if (!keptPaths.contains(path)) path,
    ];

    setState(() => _saving = true);
    try {
      // Details first. Saving them again on a retry is harmless.
      await _service.updateItem(
        itemId: widget.item.id,
        title: title,
        description: _descriptionController.text.trim(),
        condition: _condition,
        manufactureYear: year,
      );

      if (removedPaths.isNotEmpty || newPhotos.isNotEmpty) {
        await _service.updateItemPhotos(
          itemId: widget.item.id,
          keptPaths: keptPaths,
          removedPaths: removedPaths,
          newPhotos: newPhotos,
        );
      }

      if (!mounted) return;
      Navigator.pop(context, true); // Inventory reloads when it sees true
    } catch (_) {
      _showMessage('Could not save changes. Please try again.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canEdit = _editing && !_saving;

    return Scaffold(
      appBar: AppBar(
        title: Text(_editing ? 'Edit Item' : 'Item Details'),
        actions: [
          if (!_editing && !_locked)
            TextButton(onPressed: _startEditing, child: const Text('Edit')),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_locked) ...[
                const InfoBanner(
                  icon: Icons.lock_outline_rounded,
                  message: "This item is in a post, so it can't be edited. "
                      'Remove the post to make changes.',
                  highlighted: true,
                ),
                const SizedBox(height: AppSpacing.lg),
              ],
              _buildPhotos(canEdit),
              const SizedBox(height: AppSpacing.xl),
              const FieldLabel('Title'),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _titleController,
                enabled: canEdit,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(hintText: 'Item title'),
              ),
              const SizedBox(height: AppSpacing.xl),
              const FieldLabel('Condition'),
              const SizedBox(height: AppSpacing.sm),
              ConditionPicker(
                value: _condition,
                onChanged: canEdit
                    ? (c) => setState(() => _condition = c)
                    : null,
              ),
              const SizedBox(height: AppSpacing.xl),
              const FieldLabel('Description'),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _descriptionController,
                enabled: canEdit,
                minLines: 3,
                maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText: 'Add a description',
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const FieldLabel('Manufacture year'),
                  Text('Optional', style: context.texts.bodySmall),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _yearController,
                enabled: canEdit,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(4),
                ],
                decoration: const InputDecoration(hintText: 'e.g. 2021'),
              ),
              if (_editing) ...[
                const SizedBox(height: AppSpacing.xxl),
                _buildActionButtons(),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPhotos(bool canEdit) {
    return _editing ? _buildPhotoEditor(canEdit) : _buildCarousel();
  }

  /// View mode: a large swipeable carousel with dots.
  Widget _buildCarousel() {
    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: SizedBox(
            height: 260,
            width: double.infinity,
            child: _photos.isEmpty
                ? const ItemPhoto(url: null, iconSize: 56)
                : PageView.builder(
              itemCount: _photos.length,
              onPageChanged: (index) =>
                  setState(() => _photoIndex = index),
              itemBuilder: (_, index) =>
                  ItemPhoto(url: _photos[index].url, iconSize: 56),
            ),
          ),
        ),
        if (_photos.length > 1) ...[
          const SizedBox(height: AppSpacing.sm),
          PageDots(count: _photos.length, index: _photoIndex),
        ],
      ],
    );
  }

  /// Edit mode: a strip with a remove button on each photo and an add tile.
  Widget _buildPhotoEditor(bool canEdit) {
    final canAdd = canEdit && _photos.length < kMaxPhotosPerItem;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const FieldLabel('Photos'),
            Text(
              '${_photos.length}/$kMaxPhotosPerItem',
              style: context.texts.bodySmall,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        SizedBox(
          height: 86,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(top: 6, right: 6),
            itemCount: _photos.length + (canAdd ? 1 : 0),
            separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.md),
            itemBuilder: (context, index) {
              if (index == _photos.length) {
                return AddPhotoTile(onTap: _addPhoto);
              }
              final draft = _photos[index];
              return RemovablePhotoTile(
                onRemove: canEdit ? () => _removePhoto(index) : null,
                child: draft.isNew
                    ? Image.memory(draft.bytes!, fit: BoxFit.cover)
                    : ItemPhoto(url: draft.url, iconSize: 20),
              );
            },
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'The first photo is the cover.',
          style: context.texts.bodySmall,
        ),
      ],
    );
  }

  Widget _buildActionButtons() {
    final colors = context.colors;

    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: _saving ? null : _cancelEditing,
            child: const Text('Cancel'),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: ElevatedButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? SizedBox(
              height: 22,
              width: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: colors.onSecondary,
              ),
            )
                : const Text('Save changes'),
          ),
        ),
      ],
    );
  }
}