import 'package:flutter/material.dart';

import '../models/inventory_item.dart';
import '../models/post_details.dart';
import '../services/item_service.dart';
import '../services/trade_service.dart' show normalizeModelKey;
import '../theme/theme.dart';
import '../widgets/common/common.dart';
import 'review_offer_screen.dart';

/// Step 1 of making an offer: pick the items from your inventory that you
/// want to give for [post].
///
/// Rules (create_offer in the database enforces the same ones):
///  - If the owner is open to other offers, any items are accepted.
///  - Otherwise every selected item must be on the wants list, and the
///    selection must fully cover at least one wanted entry. A bundle counts
///    only when every one of its items is selected.
class MakeOfferScreen extends StatefulWidget {
  const MakeOfferScreen({super.key, required this.post, this.service});

  /// The post being offered for.
  final PostDetails post;

  /// Optional, so tests can inject a fake service.
  final ItemService? service;

  @override
  State<MakeOfferScreen> createState() => _MakeOfferScreenState();
}

class _MakeOfferScreenState extends State<MakeOfferScreen> {
  late final ItemService _service;

  List<InventoryItem> _inventory = [];

  /// Chosen item ids, in the order they were ticked.
  final List<String> _selectedIds = [];

  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? ItemService();
    _load();
  }

  // ---------------------------------------------------------------------------
  // Wanted entries
  // ---------------------------------------------------------------------------

  /// Each wanted entry as its set of normalised keys. A single item has one
  /// key, a bundle has several.
  late final List<Set<String>> _groupKeys = [
    for (final group in widget.post.wantGroups)
      {for (final name in group) normalizeModelKey(name)},
  ];

  /// Every wanted key from every entry, used for the "is it wanted" check.
  late final Set<String> _wantKeys = {
    for (final keys in _groupKeys) ...keys,
  };

  bool get _openToOthers => widget.post.acceptsOutsideWants;

  /// Inventory items are matched by title. The title is saved as model_name
  /// too, so the two keys are the same.
  String _keyOf(InventoryItem item) => normalizeModelKey(item.title);

  bool _isWanted(InventoryItem item) => _wantKeys.contains(_keyOf(item));

  // ---------------------------------------------------------------------------
  // Selection rules
  // ---------------------------------------------------------------------------

  List<InventoryItem> get _selectedItems {
    final byId = {for (final item in _inventory) item.id: item};
    return [
      for (final id in _selectedIds)
        if (byId[id] != null) byId[id]!,
    ];
  }

  /// Keys of every selected item.
  Set<String> get _selectedKeys => {
    for (final item in _selectedItems) _keyOf(item),
  };

  /// Indexes of the wanted entries that the selection covers in full.
  Set<int> get _coveredGroups => {
    for (var i = 0; i < _groupKeys.length; i++)
      if (_groupKeys[i].every(_selectedKeys.contains)) i,
  };

  /// Selected items that are NOT on the owner's wants list.
  List<InventoryItem> get _unwantedSelected => [
    for (final item in _selectedItems)
      if (!_isWanted(item)) item,
  ];

  /// True if this selected item breaks the owner's "only these items" rule.
  bool _isRejected(InventoryItem item) =>
      !_openToOthers && _selectedIds.contains(item.id) && !_isWanted(item);

  /// Open posts accept anything. Closed posts need every selected item to be
  /// wanted, and at least one wanted entry covered in full.
  bool get _isAcceptable {
    if (_selectedIds.isEmpty) return false;
    if (_openToOthers) return true;
    return _unwantedSelected.isEmpty && _coveredGroups.isNotEmpty;
  }

  /// Only shown after the user has picked something.
  bool get _showRejection => _selectedIds.isNotEmpty && !_isAcceptable;

  String? get _errorText {
    if (!_showRejection) return null;
    final owner = widget.post.owner.name;

    if (_unwantedSelected.isNotEmpty) {
      final names = _unwantedSelected.map((i) => i.title).join(', ');
      return '$owner only accepts the items they listed. '
          'Remove $names to continue.';
    }
    return '$owner only accepts whole wanted entries. '
        'Select every item in one entry, such as all items in a bundle.';
  }

  // ---------------------------------------------------------------------------
  // Data
  // ---------------------------------------------------------------------------

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await _service.fetchMyInventory();
      if (!mounted) return;
      final offerable = {
        for (final item in items)
          if (item.canOffer) item.id,
      };
      setState(() {
        _inventory = items;
        // Drop selections that can no longer be offered.
        _selectedIds.removeWhere((id) => !offerable.contains(id));
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load your inventory.';
        _loading = false;
      });
    }
  }

  void _toggle(InventoryItem item) {
    if (!item.canOffer) return;
    setState(() {
      if (!_selectedIds.remove(item.id)) _selectedIds.add(item.id);
    });
  }

  /// Opens the inventory so the user can add an item, then reloads.
  Future<void> _openInventory() async {
    await Navigator.pushNamed(context, '/inventory');
    if (mounted) _load();
  }

  void _continue() {
    final items = _selectedItems;
    if (items.isEmpty || !_isAcceptable) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ReviewOfferScreen(
          post: widget.post,
          offeredItems: items,
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return OmniScaffold(
      appBar: const OmniAppBar(title: Text('Make an Offer')),
      body: _buildBody(),
      bottomNavigationBar: _ContinueBar(
        enabled: _isAcceptable,
        errorText: _errorText,
        onPressed: _continue,
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    final error = _error;
    if (error != null) {
      return ErrorState(message: error, onRetry: _load);
    }

    return RefreshIndicator(
      onRefresh: _load,
      edgeOffset: kHeaderCurveDepth + AppSpacing.sm,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          _OfferingForCard(post: widget.post),
          const SizedBox(height: AppSpacing.lg),
          _WantsCard(
            groups: widget.post.wantGroups,
            openToOthers: _openToOthers,
            selectedKeys: _selectedKeys,
          ),
          const SizedBox(height: AppSpacing.xl),
          Row(
            children: [
              const Expanded(child: FieldLabel('Select from inventory')),
              Text(
                '${_selectedIds.length} selected',
                style: context.texts.labelMedium
                    ?.copyWith(color: context.colors.primary),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          if (_inventory.isEmpty)
            const InfoBanner(
              icon: Icons.inventory_2_outlined,
              message: 'Your inventory is empty. Add an item to make an offer.',
            ),
          for (final item in _inventory)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: _InventoryTile(
                item: item,
                selected: _selectedIds.contains(item.id),
                wanted: _isWanted(item),
                rejected: _isRejected(item),
                onTap: () => _toggle(item),
              ),
            ),
          const SizedBox(height: AppSpacing.xs),
          OutlinedButton.icon(
            onPressed: _openInventory,
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Add more items'),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Widgets
// -----------------------------------------------------------------------------

/// Everything the post is offering, one row per item.
class _OfferingForCard extends StatelessWidget {
  const _OfferingForCard({required this.post});

  final PostDetails post;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final count = post.items.length;

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text('Offering for', style: texts.bodySmall)),
              Text(
                '$count ${count == 1 ? 'item' : 'items'}',
                style: texts.bodySmall,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          for (var i = 0; i < count; i++) ...[
            if (i > 0) const SizedBox(height: AppSpacing.md),
            _OfferedItemRow(item: post.items[i]),
          ],
        ],
      ),
    );
  }
}

class _OfferedItemRow extends StatelessWidget {
  const _OfferedItemRow({required this.item});

  final PostDetailItem item;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;

    return Row(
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
                style: texts.titleMedium,
              ),
              const SizedBox(height: 2),
              Text(item.condition.label, style: texts.bodySmall),
            ],
          ),
        ),
      ],
    );
  }
}

/// What the owner wants in return. Each entry is one chip. A bundle chip
/// shows how many of its items are selected, and turns blue only when all
/// of them are.
class _WantsCard extends StatelessWidget {
  const _WantsCard({
    required this.groups,
    required this.openToOthers,
    required this.selectedKeys,
  });

  final List<List<String>> groups;
  final bool openToOthers;

  /// Normalised keys of the selected items.
  final Set<String> selectedKeys;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final colors = context.colors;

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionLabel('Wants in return'),
          const SizedBox(height: AppSpacing.sm),
          if (groups.isEmpty)
            Text(
              openToOthers ? 'Open to any item' : 'No wants listed',
              style: texts.bodySmall,
            )
          else
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final group in groups)
                  _WantChip(names: group, selectedKeys: selectedKeys),
              ],
            ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Icon(Icons.info_outline_rounded,
                  size: 16, color: colors.onSurfaceVariant),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  openToOthers
                      ? 'Also open to other offers'
                      : 'Only accepting the entries above. '
                      'A bundle needs all of its items.',
                  style: texts.bodySmall,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _WantChip extends StatelessWidget {
  const _WantChip({required this.names, required this.selectedKeys});

  /// The item names in this entry. One name is a single item.
  final List<String> names;
  final Set<String> selectedKeys;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;
    final keys = [for (final name in names) normalizeModelKey(name)];
    final have = keys.where(selectedKeys.contains).length;
    final matched = have == keys.length;
    final partial = have > 0 && !matched;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: matched ? colors.primaryContainer : colors.surface,
        borderRadius: BorderRadius.circular(AppRadius.pill),
        border: Border.all(
          color: matched
              ? colors.primary
              : partial
              ? colors.secondary
              : colors.outline,
          width: partial || matched ? 1.5 : 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (matched) ...[
            Icon(Icons.check_rounded, size: 14, color: colors.primary),
            const SizedBox(width: AppSpacing.xs),
          ],
          Flexible(
            child: Text(names.join(' + '), style: texts.bodyMedium),
          ),
          if (keys.length > 1) ...[
            const SizedBox(width: AppSpacing.sm),
            Text(
              '$have/${keys.length}',
              style: texts.labelMedium
                  ?.copyWith(color: colors.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }
}

/// One inventory item. Selected items get a blue border and tinted fill.
/// A selected item the owner does not want gets a red border and a
/// "Not wanted" tag. "Items in a trade are greyed out. Items in a post can still be offered."
class _InventoryTile extends StatelessWidget {
  const _InventoryTile({
    required this.item,
    required this.selected,
    required this.wanted,
    required this.rejected,
    required this.onTap,
  });

  final InventoryItem item;
  final bool selected;

  /// True if the post owner listed this item in any wanted entry.
  final bool wanted;

  /// True if this item is selected but the owner does not accept it.
  final bool rejected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;
    final enabled = item.canOffer;

    final Color fill = rejected
        ? colors.errorContainer
        : selected
        ? colors.primaryContainer
        : colors.surface;
    final Color border = rejected
        ? colors.error
        : selected
        ? colors.primary
        : colors.outlineVariant;

    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Material(
        color: fill,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(color: border, width: selected ? 1.5 : 1),
        ),
        child: InkWell(
          onTap: enabled ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xs,
              AppSpacing.md,
              AppSpacing.md,
              AppSpacing.md,
            ),
            child: Row(
              children: [
                Checkbox(
                  value: selected,
                  onChanged: enabled ? (_) => onTap() : null,
                  activeColor: rejected ? colors.error : colors.primary,
                  checkColor: colors.onPrimary,
                  side: BorderSide(color: colors.onSurfaceVariant, width: 1.5),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                ),
                SizedBox(
                  width: 72,
                  height: 72,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    child: ItemPhoto(url: item.coverUrl, iconSize: 28),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: texts.titleMedium,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              item.inTrade
                                  ? 'In a trade'
                                  : [
                                item.condition.label,
                                if (item.isPosted) 'In a post',
                              ].join(' · '),
                              style: texts.bodySmall,
                            ),
                          ),
                          if (wanted && enabled) ...[
                            const SizedBox(width: AppSpacing.sm),
                            const StatusChip(
                              label: 'Wanted',
                              tone: ChipTone.accent,
                            ),
                          ],
                          if (rejected) ...[
                            const SizedBox(width: AppSpacing.sm),
                            const StatusChip(
                              label: 'Not wanted',
                              tone: ChipTone.danger,
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The bottom Continue button. When the owner would reject the current
/// selection, the reason is shown just above it and the button is disabled.
class _ContinueBar extends StatelessWidget {
  const _ContinueBar({
    required this.enabled,
    required this.onPressed,
    this.errorText,
  });

  final bool enabled;
  final VoidCallback onPressed;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final error = errorText;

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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (error != null) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(AppSpacing.md),
                  decoration: BoxDecoration(
                    color: colors.errorContainer,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(color: colors.error),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.error_outline_rounded,
                          size: 18, color: colors.error),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(error, style: context.texts.bodyMedium),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              ElevatedButton(
                onPressed: enabled ? onPressed : null,
                child: const Text('Continue'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}