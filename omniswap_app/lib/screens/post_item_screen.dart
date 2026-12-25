import 'package:flutter/material.dart';

import '../config/app_limits.dart';
import '../models/inventory_item.dart';
import '../services/item_service.dart';
import '../services/post_service.dart';
import '../services/trade_service.dart' show normalizeModelKey;
import '../theme/theme.dart';
import '../widgets/common/common.dart';
import '../widgets/item_picker_sheet.dart';
import 'package:flutter/services.dart' show MaxLengthEnforcement;

/// Whether the entry being added is a single item or a bundle.
enum _WantMode { single, bundle }

class PostItemScreen extends StatefulWidget {
  const PostItemScreen({super.key, this.initialItemIds = const []});

  /// Items to pre-select when the screen opens (at most kMaxItemsPerPost are used).
  final List<String> initialItemIds;

  @override
  State<PostItemScreen> createState() => _PostItemScreenState();
}

class _PostItemScreenState extends State<PostItemScreen> {
  final ItemService _itemService = ItemService();
  final PostService _postService = PostService();
  final TextEditingController _wantController = TextEditingController();

  /// Every available item in the inventory, posted or not.
  List<InventoryItem> _inventory = [];

  /// Chosen item ids, in the order they were added.
  final List<String> _selectedIds = [];

  /// Saved wanted entries. Each inner list is one entry: one name for a
  /// single item, or two or more names for a bundle. Order does not matter.
  final List<List<String>> _wants = [];

  /// Names of the bundle being built. Not saved until the user saves it.
  final List<String> _pendingBundle = [];

  _WantMode _mode = _WantMode.single;
  bool _acceptsOutside = false;
  bool _loading = true;
  bool _submitting = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _loadInventory();
  }

  @override
  void dispose() {
    _wantController.dispose();
    super.dispose();
  }

  void _showMessage(String text) {
    if (!mounted) return;
    showAppMessage(context, text);
  }

  InventoryItem? _itemById(String id) {
    for (final item in _inventory) {
      if (item.id == id) return item;
    }
    return null;
  }

  List<InventoryItem> get _selectedItems {
    final result = <InventoryItem>[];
    for (final id in _selectedIds) {
      final item = _itemById(id);
      if (item != null) result.add(item);
    }
    return result;
  }

  // ---------------------------------------------------------------------------
  // Loading
  // ---------------------------------------------------------------------------

  Future<void> _loadInventory() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      await _syncInventory();

      // Pre-select the items passed in, skipping any that cannot be posted.
      if (_selectedIds.isEmpty) {
        for (final id in widget.initialItemIds) {
          if (_selectedIds.length >= kMaxItemsPerPost) break;
          final item = _itemById(id);
          if (item != null && item.canPost && !_selectedIds.contains(id)) {
            _selectedIds.add(id);
          }
        }
      }

      if (!mounted) return;
      setState(() => _loading = false);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = 'Could not load your inventory.';
      });
    }
  }

  /// Reloads the inventory and drops selected items that can no longer be
  /// posted, for example because they were posted elsewhere in the meantime.
  Future<void> _syncInventory() async {
    final items = await _itemService.fetchMyInventory();
    if (!mounted) return;

    final postable = {for (final item in items) if (item.canPost) item.id};
    final removed = _selectedIds.where((id) => !postable.contains(id)).length;

    setState(() {
      _inventory = items;
      _selectedIds.removeWhere((id) => !postable.contains(id));
    });

    if (removed > 0) {
      _showMessage(
        '$removed selected item(s) can no longer be posted and were removed.',
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Items
  // ---------------------------------------------------------------------------

  Future<void> _openItemPicker() async {
    if (_submitting) return;

    final chosen = await showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
      ),
      builder: (_) => ItemPickerSheet(
        items: _inventory,
        initialSelected: List<String>.of(_selectedIds),
        maxItems: kMaxItemsPerPost,
      ),
    );

    if (chosen == null || !mounted) return;
    setState(() {
      _selectedIds
        ..clear()
        ..addAll(chosen);
    });
  }

  void _removeSelected(String id) {
    setState(() => _selectedIds.remove(id));
  }

  // ---------------------------------------------------------------------------
  // Wanted entries
  // ---------------------------------------------------------------------------

  /// Trims and collapses spaces, as the database does.
  static String _tidy(String raw) => raw.trim().replaceAll(RegExp(r'\s+'), ' ');

  /// Returns a message if [text] cannot be a wanted item, otherwise null.
  String? _checkName(String text) {
    if (text.length > kMaxWantLength) {
      return 'Keep each wanted item under $kMaxWantLength characters.';
    }
    if (normalizeModelKey(text).isEmpty) {
      return 'Wanted items need at least one letter or number.';
    }
    return null;
  }

  /// True if a new entry with these names may be added to the list.
  bool _canAddEntry(List<String> names) {
    if (_wants.length >= kMaxWantsPerPost) {
      _showMessage(
        'You can add up to $kMaxWantsPerPost wanted items or bundles.',
      );
      return false;
    }
    final signature = _signatureOf(names);
    if (_wants.any((entry) => _signatureOf(entry) == signature)) {
      _showMessage('That wanted item is already in your list.');
      return false;
    }
    return true;
  }

  /// Same idea as the database signature: sorted keys joined by "|".
  static String _signatureOf(Iterable<String> names) =>
      (names.map(normalizeModelKey).toList()..sort()).join('|');

  /// Adds the text in the field. In single mode it becomes its own entry.
  /// In bundle mode it joins the bundle being built. Returns false when
  /// something was wrong and a message was shown.
  bool _addFromField() {
    final text = _tidy(_wantController.text);
    if (text.isEmpty) return true;

    final problem = _checkName(text);
    if (problem != null) {
      _showMessage(problem);
      return false;
    }

    if (_mode == _WantMode.single) {
      if (!_canAddEntry([text])) return false;
      setState(() => _wants.add([text]));
    } else {
      final key = normalizeModelKey(text);
      if (_pendingBundle.any((name) => normalizeModelKey(name) == key)) {
        _showMessage('"$text" is already in this bundle.');
        return false;
      }
      if (_pendingBundle.length >= kMaxItemsPerWantBundle) {
        _showMessage('A bundle can hold up to $kMaxItemsPerWantBundle items.');
        return false;
      }
      setState(() => _pendingBundle.add(text));
    }

    _wantController.clear();
    return true;
  }

  /// Saves the bundle being built as one entry. Needs at least two items.
  /// Returns true when nothing is pending or the bundle was saved.
  bool _saveBundle() {
    if (_pendingBundle.isEmpty) return true;

    if (_pendingBundle.length < 2) {
      _showMessage('A bundle needs at least 2 items. Add another, or clear it.');
      return false;
    }
    if (!_canAddEntry(_pendingBundle)) return false;

    setState(() {
      _wants.add(List<String>.of(_pendingBundle));
      _pendingBundle.clear();
    });
    return true;
  }

  // ---------------------------------------------------------------------------
  // Submit
  // ---------------------------------------------------------------------------

  Future<void> _submit() async {
    if (_submitting) return;

    // Anything typed or still being built is added first.
    if (!_addFromField() || !_saveBundle()) return;

    if (_selectedIds.isEmpty) {
      _showMessage('Choose at least one item to post.');
      return;
    }
    if (_wants.isEmpty && !_acceptsOutside) {
      _showMessage(
        'Add a wanted item, or turn on "Also accept outside wants".',
      );
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() => _submitting = true);
    try {
      await _postService.createPost(
        itemIds: List<String>.of(_selectedIds),
        acceptsOutsideWants: _acceptsOutside,
        wantGroups: [for (final entry in _wants) List<String>.of(entry)],
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } on PostException catch (e) {
      _showMessage(e.message);
      // Refresh so the user sees which items are still available.
      try {
        await _syncInventory();
      } catch (_) {}
    } catch (_) {
      _showMessage('Could not create the post. Please try again.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // Don't let the user leave while the post is being created.
      canPop: !_submitting,
      child: OmniScaffold(
        appBar: const OmniAppBar(title: Text('Post an Item')),
        // The submit bar is a bottomNavigationBar, so the body already stops
        // above it. Only the top safe area is needed here.
        body: SafeArea(bottom: false, child: _buildBody()),
        bottomNavigationBar:
        _loading || _loadError != null ? null : _buildSubmitBar(),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final error = _loadError;
    if (error != null) {
      return ErrorState(message: error, onRetry: _loadInventory);
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.xxl,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildItemsSection(),
          const SizedBox(height: AppSpacing.xl),
          _buildWantsSection(),
        ],
      ),
    );
  }

  Widget _buildItemsSection() {
    final selected = _selectedItems;
    final full = _selectedIds.length >= kMaxItemsPerPost;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(child: FieldLabel('Items in this post')),
            Text(
              '${_selectedIds.length}/$kMaxItemsPerPost',
              style: context.texts.bodySmall,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        OutlinedButton.icon(
          onPressed: _submitting ? null : _openItemPicker,
          icon: const Icon(Icons.add_rounded, size: 18),
          label: Text(_selectedIds.isEmpty ? 'Add item' : 'Change items'),
        ),
        const SizedBox(height: AppSpacing.md),
        if (selected.isEmpty)
          const InfoBanner(
            icon: Icons.info_outline_rounded,
            message: 'No items yet. Tap Add item to choose from your inventory.',
          ),
        for (final item in selected)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: _SelectedItemTile(
              item: item,
              onRemove: _submitting ? null : () => _removeSelected(item.id),
            ),
          ),
        if (full)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.xs),
            child: Text(
              'A post can hold up to $kMaxItemsPerPost items.',
              style: context.texts.bodySmall,
            ),
          ),
      ],
    );
  }

  /// Wanted entries, with the outside-offers toggle near the top so it is
  /// visible without scrolling.
  Widget _buildWantsSection() {
    final full = _wants.length >= kMaxWantsPerPost;
    final enabled = !_submitting && !full;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: FieldLabel('What I want in return', optional: true),
            ),
            Text(
              '${_wants.length}/$kMaxWantsPerPost',
              style: context.texts.bodySmall,
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Ask for a single item, or a bundle of items you want together.',
          style: context.texts.bodySmall,
        ),
        const SizedBox(height: AppSpacing.md),
        _buildOutsideToggle(),
        const SizedBox(height: AppSpacing.lg),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<_WantMode>(
            segments: const [
              ButtonSegment(
                value: _WantMode.single,
                label: Text('Single item'),
                icon: Icon(Icons.sell_outlined, size: 18),
              ),
              ButtonSegment(
                value: _WantMode.bundle,
                label: Text('Bundle'),
                icon: Icon(Icons.layers_rounded, size: 18),
              ),
            ],
            selected: {_mode},
            showSelectedIcon: false,
            onSelectionChanged: _submitting
                ? null
                : (selection) => setState(() => _mode = selection.first),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        _buildComposer(enabled: enabled),
        if (full)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: Text(
              'You have reached the limit of $kMaxWantsPerPost wanted items.',
              style: context.texts.bodySmall,
            ),
          ),
        const SizedBox(height: AppSpacing.lg),
        _buildSavedWants(),
      ],
    );
  }

  /// A compact, tappable card with a switch. The whole row toggles the value,
  /// and the switch uses the brand yellow when it is on.
  Widget _buildOutsideToggle() {
    final colors = context.colors;
    final texts = context.texts;
    final on = _acceptsOutside;

    return AppCard(
      highlighted: on,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      onTap: _submitting
          ? null
          : () => setState(() => _acceptsOutside = !_acceptsOutside),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Icon(Icons.swap_horiz_rounded, size: 20, color: colors.primary),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Also accept outside wants', style: texts.titleSmall),
                const SizedBox(height: 2),
                Text(
                  on
                      ? 'Offers for items you did not list are allowed.'
                      : 'Only offers for the wants below are accepted.',
                  style: texts.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Switch(
            value: on,
            onChanged: _submitting
                ? null
                : (value) => setState(() => _acceptsOutside = value),
            thumbColor: WidgetStateProperty.resolveWith(
                  (states) => states.contains(WidgetState.selected)
                  ? colors.onSecondary
                  : colors.surface,
            ),
            trackColor: WidgetStateProperty.resolveWith(
                  (states) => states.contains(WidgetState.selected)
                  ? colors.secondary
                  : colors.surfaceContainerHighest,
            ),
          ),
        ],
      ),
    );
  }

  /// The input for the current mode, plus the bundle controls in bundle mode.
  /// The counter sits in the label row above the field, like the item forms.
  Widget _buildComposer({required bool enabled}) {
    final colors = context.colors;
    final isBundle = _mode == _WantMode.bundle;
    final canSaveBundle = enabled && _pendingBundle.length >= 2;

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          FieldLabel(
            isBundle ? 'Bundle item' : 'Wanted item',
            counter: CharacterCounter(
              controller: _wantController,
              maxLength: kMaxWantLength,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _wantController,
                  enabled: enabled,
                  maxLength: kMaxWantLength,
                  maxLengthEnforcement: MaxLengthEnforcement.enforced,
                  buildCounter: hideCharCounter,
                  textInputAction: TextInputAction.done,
                  textCapitalization: TextCapitalization.words,
                  onSubmitted: (_) => _addFromField(),
                  decoration: InputDecoration(
                    hintText: isBundle
                        ? 'Add an item to the bundle'
                        : 'e.g. iPhone 15',
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              IconButton.filled(
                tooltip: isBundle ? 'Add to bundle' : 'Add',
                style: IconButton.styleFrom(
                  backgroundColor: colors.secondary,
                  foregroundColor: colors.onSecondary,
                  disabledBackgroundColor:
                  colors.secondary.withValues(alpha: 0.3),
                ),
                onPressed: enabled
                    ? () {
                  _addFromField();
                }
                    : null,
                icon: const Icon(Icons.add_rounded),
              ),
            ],
          ),
          if (isBundle) ...[
            const SizedBox(height: AppSpacing.md),
            if (_pendingBundle.isEmpty)
              Text(
                'Add at least 2 items. Order does not matter.',
                style: context.texts.bodySmall,
              )
            else
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: [
                  for (final name in _pendingBundle)
                    InputChip(
                      label: Text(name),
                      onDeleted: enabled
                          ? () => setState(() => _pendingBundle.remove(name))
                          : null,
                    ),
                ],
              ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: enabled && _pendingBundle.isNotEmpty
                        ? () => setState(() => _pendingBundle.clear())
                        : null,
                    child: const Text('Clear'),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  flex: 2,
                  child: ElevatedButton.icon(
                    onPressed: canSaveBundle
                        ? () {
                      if (_addFromField()) _saveBundle();
                    }
                        : null,
                    icon: const Icon(Icons.layers_rounded, size: 18),
                    label: Text('Save bundle (${_pendingBundle.length})'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  /// The saved entries. Single items show one name, bundles show all names.
  Widget _buildSavedWants() {
    if (_wants.isEmpty) {
      return InfoBanner(
        icon: Icons.info_outline_rounded,
        message: _acceptsOutside
            ? 'Nothing listed yet. Traders can still offer any item.'
            : 'Nothing listed yet. Add what you would like in return, or turn on '
            'outside offers above.',
      );
    }

    return Column(
      children: [
        for (final entry in _wants)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: _WantTile(
              names: entry,
              onRemove: _submitting
                  ? null
                  : () => setState(() => _wants.remove(entry)),
            ),
          ),
      ],
    );
  }

  /// The bottom action. A hairline border separates it from the form. A soft
  /// shadow is not used, because it hazes the content above.
  Widget _buildSubmitBar() {
    final colors = context.colors;
    final count = _selectedIds.length;
    final label = count == 0
        ? 'Post items'
        : 'Post $count ${count == 1 ? 'item' : 'items'}';

    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(top: BorderSide(color: colors.outlineVariant)),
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
          child: ElevatedButton(
            onPressed: _submitting ? null : _submit,
            child: _submitting
                ? SizedBox(
              height: 22,
              width: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: colors.onSecondary,
              ),
            )
                : Text(label),
          ),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Small widgets
// -----------------------------------------------------------------------------

class _SelectedItemTile extends StatelessWidget {
  const _SelectedItemTile({required this.item, required this.onRemove});

  final InventoryItem item;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Row(
        children: [
          SizedBox(
            width: 56,
            height: 56,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: ItemPhoto(url: item.coverUrl, iconSize: 22),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: texts.titleSmall,
                ),
                const SizedBox(height: 2),
                Text(item.condition.label, style: texts.bodySmall),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Remove from post',
            onPressed: onRemove,
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
    );
  }
}

/// One saved wanted entry. A single item shows one name, a bundle shows
/// every name as a chip, with the item count above them.
class _WantTile extends StatelessWidget {
  const _WantTile({required this.names, required this.onRemove});

  final List<String> names;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;
    final isBundle = names.length > 1;

    return AppCard(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.xs,
        AppSpacing.md,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Icon(
              isBundle ? Icons.layers_rounded : Icons.sell_outlined,
              size: 20,
              color: colors.primary,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isBundle ? 'Bundle · ${names.length} items' : 'Single item',
                  style: texts.bodySmall,
                ),
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    for (final name in names) StatusChip(label: name),
                  ],
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Remove',
            onPressed: onRemove,
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
    );
  }
}