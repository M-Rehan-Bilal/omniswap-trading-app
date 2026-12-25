import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MaxLengthEnforcement;

import '../config/app_limits.dart';
import '../models/inventory_item.dart';
import '../models/item_condition.dart';
import '../services/item_service.dart';
import '../theme/theme.dart';
import '../widgets/common/common.dart';
import '../widgets/photo_picker.dart';
import '../widgets/photo_viewer_screen.dart';

/// What happened on this screen, so the inventory knows what to show.
enum ItemDetailsOutcome { updated, deleted }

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

  /// Stable identity for the grid, so a reordered photo keeps its own tile.
  final Key key = UniqueKey();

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
  late ItemCondition _condition;
  late int _manufactureYear;

  /// Photos in display order. The first one is the cover.
  late List<_PhotoDraft> _photos;

  int _photoIndex = 0;
  bool _editing = false;
  bool _saving = false;
  bool _deleting = false;

  /// Editing needs the item unposted, not in a trade, and not held by an
  /// offer or proposed trade.
  bool get _editLocked => !widget.item.canEdit;

  /// Deleting is allowed for a posted item, but not for one in a trade.
  bool get _deleteLocked => !widget.item.canDelete;

  String get _editLockMessage =>
      widget.item.editLockReason ?? 'This item cannot be edited right now.';

  @override
  void initState() {
    super.initState();
    _titleController = TextEditingController();
    _descriptionController = TextEditingController();
    _fillFromItem();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  void _fillFromItem() {
    final item = widget.item;
    _titleController.text = item.title;
    _descriptionController.text = item.description;
    _condition = item.condition;
    _manufactureYear = item.manufactureYear ?? kYearNotSet;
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
    if (_editLocked) {
      _showMessage(_editLockMessage);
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

  /// Opens the full-screen viewer at the photo that was tapped. Only photos
  /// whose signed URL loaded can be shown, so the index is mapped onto them.
  void _openViewer(int index) {
    final tapped = _photos[index];
    final urls = [
      for (final photo in _photos)
        if (photo.url != null) photo.url!,
    ];
    final tappedUrl = tapped.url;
    if (urls.isEmpty || tappedUrl == null) return;

    final initial = urls.indexOf(tappedUrl);
    Navigator.push(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => PhotoViewerScreen(
          urls: urls,
          initialIndex: initial < 0 ? 0 : initial,
        ),
      ),
    );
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
    setState(() {
      _photos.removeAt(index);
      if (_photoIndex >= _photos.length) {
        _photoIndex = _photos.isEmpty ? 0 : _photos.length - 1;
      }
    });
  }

  /// Makes the photo at [index] the cover by moving it to the front. The
  /// other photos keep their order. Nothing is saved until "Save changes".
  void _setCover(int index) {
    if (index <= 0 || index >= _photos.length) return;
    setState(() {
      final photo = _photos.removeAt(index);
      _photos.insert(0, photo);
    });
    _showMessage('Cover updated. Save changes to keep it.');
  }

  Future<void> _save() async {
    if (_editLocked) {
      _showMessage(_editLockMessage);
      return;
    }

    final title = _titleController.text.trim();
    final description = _descriptionController.text.trim();

    if (_photos.isEmpty) {
      _showMessage('Keep at least one photo.');
      return;
    }
    if (title.isEmpty) {
      _showMessage('Enter a title.');
      return;
    }

    final year = _manufactureYear == kYearNotSet ? null : _manufactureYear;

    // Every photo, in the order it should be saved. The first one is the cover.
    final photos = [
      for (final photo in _photos)
        if (photo.isNew)
          ItemPhotoEdit.added(photo.bytes!)
        else
          ItemPhotoEdit.existing(photo.path!),
    ];

    setState(() => _saving = true);
    try {
      await _service.saveItemEdit(
        itemId: widget.item.id,
        title: title,
        description: description,
        condition: _condition,
        manufactureYear: year,
        photos: photos,
        originalPaths: List<String>.of(widget.item.photoPaths),
      );

      if (!mounted) return;
      Navigator.pop(context, ItemDetailsOutcome.updated);
    } on ItemException catch (e) {
      _showMessage(e.message);
    } catch (e) {
      debugPrint('Save item edit failed: $e');
      _showMessage('Could not save changes. Please try again.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Asks first, then deletes the item. Pops with [ItemDetailsOutcome.deleted]
  /// so the inventory reloads and shows its confirmation.
  Future<void> _confirmDelete() async {
    if (_deleting || _saving) return;
    if (_deleteLocked) {
      _showMessage(
        'This item is in a trade right now, so it cannot be deleted.',
      );
      return;
    }

    final posted = widget.item.isPosted;
    final confirmed = await showConfirmDialog(
      context,
      title: 'Delete this item?',
      message: posted
          ? 'The item will be removed from its post and from your inventory. '
          "This can't be undone."
          : "The item will be removed from your inventory. This can't be undone.",
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    setState(() => _deleting = true);
    try {
      await _service.deleteItem(
        itemId: widget.item.id,
        photoPaths: List<String>.of(widget.item.photoPaths),
      );
      if (!mounted) return;
      Navigator.pop(context, ItemDetailsOutcome.deleted);
    } on ItemException catch (e) {
      _showMessage(e.message);
    } catch (e) {
      debugPrint('Delete item failed: $e');
      _showMessage('Could not delete the item. Please try again.');
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canEdit = _editing && !_saving;

    return OmniScaffold(
      appBar: OmniAppBar(
        title: Text(_editing ? 'Edit Item' : 'Item Details'),
        actions: [
          if (!_editing && !_editLocked)
            TextButton(onPressed: _startEditing, child: const Text('Edit')),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_editLocked) ...[
                InfoBanner(
                  icon: Icons.lock_outline_rounded,
                  message: _editLockMessage,
                  highlighted: true,
                ),
                const SizedBox(height: AppSpacing.lg),
              ],
              _buildPhotos(canEdit),
              const SizedBox(height: AppSpacing.xl),
              FieldLabel(
                'Title',
                counter: _editing
                    ? CharacterCounter(
                  controller: _titleController,
                  maxLength: kMaxItemTitleLength,
                )
                    : null,
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _titleController,
                enabled: canEdit,
                maxLength: kMaxItemTitleLength,
                maxLengthEnforcement: MaxLengthEnforcement.enforced,
                buildCounter: hideCharCounter,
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
              FieldLabel(
                'Description',
                optional: true,
                counter: _editing
                    ? CharacterCounter(
                  controller: _descriptionController,
                  maxLength: kMaxItemDescriptionLength,
                )
                    : null,
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _descriptionController,
                enabled: canEdit,
                minLines: 3,
                maxLines: 5,
                maxLength: kMaxItemDescriptionLength,
                maxLengthEnforcement: MaxLengthEnforcement.enforced,
                buildCounter: hideCharCounter,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText: 'Add a description',
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              const FieldLabel('Manufacture year', optional: true),
              const SizedBox(height: AppSpacing.sm),
              ManufactureYearDropdown(
                value: _manufactureYear,
                onChanged: canEdit
                    ? (year) => setState(() => _manufactureYear = year)
                    : null,
              ),
              if (_editing) ...[
                const SizedBox(height: AppSpacing.xxl),
                _buildActionButtons(),
              ],
              if (!_editing && !_deleteLocked) ...[
                const SizedBox(height: AppSpacing.xxl),
                _buildDeleteSection(),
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

  /// View mode: a swipeable carousel with dots. The first photo carries a
  /// "Cover" label. Tap a photo, or the counter, to open it full screen.
  Widget _buildCarousel() {
    final hasPhotos = _photos.isNotEmpty;

    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: SizedBox(
            height: 260,
            width: double.infinity,
            child: Stack(
              children: [
                hasPhotos
                    ? PageView.builder(
                  itemCount: _photos.length,
                  onPageChanged: (index) =>
                      setState(() => _photoIndex = index),
                  itemBuilder: (_, index) => GestureDetector(
                    onTap: () => _openViewer(index),
                    child: ItemPhoto(
                      url: _photos[index].url,
                      iconSize: 56,
                    ),
                  ),
                )
                    : const ItemPhoto(url: null, iconSize: 56),
                if (hasPhotos && _photoIndex == 0)
                  Positioned(
                    top: AppSpacing.md,
                    left: AppSpacing.md,
                    child: StatusChip(
                      label: 'Cover',
                      tone: ChipTone.accent,
                      icon: Icons.star_rounded,
                    ),
                  ),
                if (hasPhotos)
                  Positioned(
                    bottom: AppSpacing.md,
                    right: AppSpacing.md,
                    child: GestureDetector(
                      onTap: () => _openViewer(_photoIndex),
                      child: StatusChip(
                        label: '${_photoIndex + 1}/${_photos.length}',
                        icon: Icons.open_in_full_rounded,
                      ),
                    ),
                  ),
              ],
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

  /// Edit mode: every photo in a grid. The first photo is the cover. Tap any
  /// other photo to make it the cover, × to remove one, and the add tile at
  /// the end while there is room.
  Widget _buildPhotoEditor(bool canEdit) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FieldLabel(
          'Photos',
          counter: StatusChip(
            label: '${_photos.length}/$kMaxPhotosPerItem',
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        PhotoGrid(
          photoCount: _photos.length,
          maxPhotos: kMaxPhotosPerItem,
          keyFor: (index) => _photos[index].key,
          onAdd: canEdit ? _addPhoto : null,
          onRemove: canEdit ? _removePhoto : null,
          onSetCover: canEdit ? _setCover : null,
          photoBuilder: (_, index) {
            final draft = _photos[index];
            return draft.isNew
                ? Image.memory(draft.bytes!, fit: BoxFit.cover)
                : ItemPhoto(url: draft.url, iconSize: 20);
          },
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

  /// Delete area at the bottom of the view. It is set apart with a red tint,
  /// so it reads as a separate, deliberate action.
  Widget _buildDeleteSection() {
    final colors = context.colors;
    final texts = context.texts;
    final busy = _deleting;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: colors.errorContainer.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: colors.error.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: colors.surface,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.delete_outline_rounded,
                  size: 18,
                  color: colors.error,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(
                  'Delete this item',
                  style: texts.titleSmall?.copyWith(color: colors.error),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'The item is removed from your inventory and from its post. This '
                "can't be undone. Offers and trades that used the item keep "
                'their record. An item in a trade in progress cannot be deleted.',
            style: texts.bodySmall,
          ),
          const SizedBox(height: AppSpacing.md),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: busy || _saving ? null : _confirmDelete,
              icon: busy
                  ? SizedBox(
                height: 18,
                width: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: colors.error,
                ),
              )
                  : const Icon(Icons.delete_outline_rounded, size: 18),
              label: const Text('Delete item'),
              style: OutlinedButton.styleFrom(
                foregroundColor: colors.error,
                side: BorderSide(color: colors.error),
              ),
            ),
          ),
        ],
      ),
    );
  }
}