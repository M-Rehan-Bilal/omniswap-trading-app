import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MaxLengthEnforcement;

import '../config/app_limits.dart';
import '../models/item_condition.dart';
import '../services/item_service.dart';
import '../theme/theme.dart';
import '../widgets/common/common.dart';
import '../widgets/photo_picker.dart';
import 'post_item_screen.dart';

/// What this screen returns to its caller.
/// [posted] is true when the item was posted straight away.
class AddItemResult {
  const AddItemResult({required this.itemId, required this.posted});

  final String itemId;
  final bool posted;
}

/// One photo picked on this screen. Its key is unique, so the grid keeps
/// each photo's tile with it when photos are reordered.
class _PickedPhoto {
  _PickedPhoto(this.bytes);

  final Uint8List bytes;
  final Key key = UniqueKey();
}

class AddItemScreen extends StatefulWidget {
  const AddItemScreen({super.key});

  @override
  State<AddItemScreen> createState() => _AddItemScreenState();
}

class _AddItemScreenState extends State<AddItemScreen> {
  final ItemService _service = ItemService();

  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();

  /// Photos in display order. The first one is the cover, and it is saved first.
  final List<_PickedPhoto> _photos = [];
  ItemCondition? _condition;
  int _manufactureYear = kYearNotSet;
  bool _saving = false;
  bool _postingNow = false; // which button started the save

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  void _showMessage(String text) {
    if (!mounted) return;
    showAppMessage(context, text);
  }

  // ---------------------------------------------------------------------------
  // Photos
  // ---------------------------------------------------------------------------

  Future<void> _addPhoto() async {
    if (_saving) return;
    if (_photos.length >= ItemService.maxPhotos) {
      _showMessage('You can add up to ${ItemService.maxPhotos} photos.');
      return;
    }
    final bytes = await pickPhotoBytes(context);
    if (bytes == null || !mounted) return;
    setState(() => _photos.add(_PickedPhoto(bytes)));
  }

  void _removePhoto(int index) {
    if (_saving) return;
    setState(() => _photos.removeAt(index));
  }

  /// Makes the photo at [index] the cover by moving it to the front. The
  /// other photos keep their order. Nothing is uploaded until save, so this
  /// only changes the list.
  void _setCover(int index) {
    if (_saving || index <= 0 || index >= _photos.length) return;
    setState(() {
      final photo = _photos.removeAt(index);
      _photos.insert(0, photo);
    });
  }

  // ---------------------------------------------------------------------------
  // Save
  // ---------------------------------------------------------------------------

  /// Validates the form, saves the item, and either returns to the caller or
  /// continues straight into the post form with the new item selected.
  Future<void> _save({required bool postNow}) async {
    final title = _titleController.text.trim();
    final description = _descriptionController.text.trim();

    if (_photos.isEmpty) {
      _showMessage('Add at least one photo.');
      return;
    }
    if (title.isEmpty) {
      _showMessage('Enter a title.');
      return;
    }
    final condition = _condition;
    if (condition == null) {
      _showMessage('Choose a condition.');
      return;
    }

    // The dropdown only offers valid years, so no range check is needed here.
    final year = _manufactureYear == kYearNotSet ? null : _manufactureYear;

    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _postingNow = postNow;
    });

    String? itemId;
    try {
      itemId = await _service.addItemToInventory(
        title: title,
        description: description,
        condition: condition,
        manufactureYear: year,
        // List order is upload order, so the cover is the first photo.
        photos: List.unmodifiable([for (final photo in _photos) photo.bytes]),
      );
    } on ItemException catch (e) {
      _showMessage(e.message);
    } catch (_) {
      _showMessage('Could not save the item. Please try again.');
    }

    if (!mounted) return;
    setState(() => _saving = false);

    final savedId = itemId;
    if (savedId == null) return;

    if (!postNow) {
      Navigator.pop(context, AddItemResult(itemId: savedId, posted: false));
      return;
    }

    // Continue straight into the post form with this item selected.
    final posted = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => PostItemScreen(initialItemIds: [savedId]),
      ),
    );
    if (!mounted) return;
    Navigator.pop(
      context,
      AddItemResult(itemId: savedId, posted: posted == true),
    );
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return OmniScaffold(
      appBar: const OmniAppBar(title: Text('Add Item')),
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildPhotoSection(),
              const SizedBox(height: AppSpacing.xl),
              FieldLabel(
                'Title',
                counter: CharacterCounter(
                  controller: _titleController,
                  maxLength: kMaxItemTitleLength,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _titleController,
                enabled: !_saving,
                maxLength: kMaxItemTitleLength,
                maxLengthEnforcement: MaxLengthEnforcement.enforced,
                buildCounter: hideCharCounter,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText: 'e.g. PlayStation 5',
                ),
              ),
              const SizedBox(height: AppSpacing.xl),
              const FieldLabel('Condition'),
              const SizedBox(height: AppSpacing.sm),
              ConditionPicker(
                value: _condition,
                onChanged:
                _saving ? null : (c) => setState(() => _condition = c),
              ),
              const SizedBox(height: AppSpacing.xl),
              FieldLabel(
                'Description',
                optional: true,
                counter: CharacterCounter(
                  controller: _descriptionController,
                  maxLength: kMaxItemDescriptionLength,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _descriptionController,
                enabled: !_saving,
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
                onChanged: _saving
                    ? null
                    : (year) => setState(() => _manufactureYear = year),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: _buildSaveBar(),
    );
  }

  Widget _buildPhotoSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FieldLabel(
          'Photos',
          counter: StatusChip(
            label: '${_photos.length}/${ItemService.maxPhotos}',
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        PhotoGrid(
          photoCount: _photos.length,
          maxPhotos: ItemService.maxPhotos,
          keyFor: (index) => _photos[index].key,
          onAdd: _saving ? null : _addPhoto,
          onRemove: _saving ? null : _removePhoto,
          onSetCover: _saving ? null : _setCover,
          photoBuilder: (_, index) =>
              Image.memory(_photos[index].bytes, fit: BoxFit.cover),
        ),
      ],
    );
  }

  /// Two actions, pinned to the bottom so they are always in reach.
  /// "Save & post" is the primary action, since posting is the usual next step.
  Widget _buildSaveBar() {
    final colors = context.colors;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        boxShadow: AppShadows.bar,
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.md,
            AppSpacing.lg,
            AppSpacing.md,
          ),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _saving ? null : () => _save(postNow: false),
                  child: _saving && !_postingNow
                      ? _spinner(colors.onSurface)
                      : const Text('Save to inventory'),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _saving ? null : () => _save(postNow: true),
                  icon: const Icon(Icons.storefront_outlined, size: 18),
                  label: _saving && _postingNow
                      ? _spinner(colors.onSecondary)
                      : const Text('Save & post'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _spinner(Color color) => SizedBox(
    height: 22,
    width: 22,
    child: CircularProgressIndicator(strokeWidth: 2.5, color: color),
  );
}