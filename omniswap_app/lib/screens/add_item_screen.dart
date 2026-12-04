import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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

class AddItemScreen extends StatefulWidget {
  const AddItemScreen({super.key});

  @override
  State<AddItemScreen> createState() => _AddItemScreenState();
}

class _AddItemScreenState extends State<AddItemScreen> {
  final ItemService _service = ItemService();

  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();
  final TextEditingController _yearController = TextEditingController();

  final List<Uint8List> _photos = [];
  ItemCondition? _condition;
  bool _saving = false;
  bool _postingNow = false; // which button started the save

  bool get _canAddPhoto => _photos.length < ItemService.maxPhotos;

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _yearController.dispose();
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
    if (!_canAddPhoto) {
      _showMessage('You can add up to ${ItemService.maxPhotos} photos.');
      return;
    }
    final bytes = await pickPhotoBytes(context);
    if (bytes == null || !mounted) return;
    setState(() => _photos.add(bytes));
  }

  void _removePhoto(int index) {
    setState(() => _photos.removeAt(index));
  }

  // ---------------------------------------------------------------------------
  // Save
  // ---------------------------------------------------------------------------

  /// Validates the form, saves the item, and either returns to the caller or
  /// continues straight into the post form with the new item selected.
  Future<void> _save({required bool postNow}) async {
    final title = _titleController.text.trim();
    final description = _descriptionController.text.trim();
    final yearText = _yearController.text.trim();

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

    int? year;
    if (yearText.isNotEmpty) {
      year = int.tryParse(yearText);
      if (year == null || year < 1900 || year > 2100) {
        _showMessage('Enter a manufacture year between 1900 and 2100.');
        return;
      }
    }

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
        photos: List.unmodifiable(_photos),
      );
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
    return Scaffold(
      appBar: AppBar(title: const Text('Add Item')),
      body: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildPhotoSection(),
              const SizedBox(height: AppSpacing.xl),
              const FieldLabel('Title'),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _titleController,
                enabled: !_saving,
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
              const FieldLabel('Description'),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _descriptionController,
                enabled: !_saving,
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
                enabled: !_saving,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(4),
                ],
                decoration: const InputDecoration(hintText: 'e.g. 2021'),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: _buildSaveBar(),
    );
  }

  Widget _buildPhotoSection() {
    final tileCount = _photos.length + (_canAddPhoto ? 1 : 0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            FieldLabel('Photos (up to ${ItemService.maxPhotos})'),
            Text(
              '${_photos.length}/${ItemService.maxPhotos}',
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
            itemCount: tileCount,
            separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.md),
            itemBuilder: (context, index) {
              if (index == _photos.length) {
                return AddPhotoTile(onTap: _saving ? null : _addPhoto);
              }
              return RemovablePhotoTile(
                onRemove: _saving ? null : () => _removePhoto(index),
                child: Image.memory(_photos[index], fit: BoxFit.cover),
              );
            },
          ),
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