import 'package:flutter/material.dart';

import '../models/inventory_item.dart';
import '../theme/theme.dart';
import 'common/common.dart';

/// Lets the user pick items from their inventory for a post.
/// Returns the chosen item ids in order, or null if the sheet is dismissed.
class ItemPickerSheet extends StatefulWidget {
  const ItemPickerSheet({
    super.key,
    required this.items,
    required this.initialSelected,
    required this.maxItems,
  });

  final List<InventoryItem> items;
  final List<String> initialSelected;
  final int maxItems;

  @override
  State<ItemPickerSheet> createState() => _ItemPickerSheetState();
}

class _ItemPickerSheetState extends State<ItemPickerSheet> {
  late final List<String> _selected = List.of(widget.initialSelected);

  bool get _limitReached => _selected.length >= widget.maxItems;

  void _toggle(InventoryItem item) {
    // Deselecting is always allowed, even for items that are now posted.
    if (_selected.contains(item.id)) {
      setState(() => _selected.remove(item.id));
      return;
    }
    if (!item.canPost || _limitReached) return;
    setState(() => _selected.add(item.id));
  }

  String get _helperText {
    if (_limitReached) {
      return 'A post holds up to ${widget.maxItems} items. '
          'Deselect one to choose another.';
    }
    return 'Items already in another post are greyed out. '
        'Remove that post to free them.';
  }

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final height = MediaQuery.of(context).size.height * 0.75;

    return SafeArea(
      child: SizedBox(
        height: height,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.lg,
                AppSpacing.lg,
                AppSpacing.xs,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text('Choose items', style: texts.titleMedium),
                  ),
                  Text(
                    '${_selected.length}/${widget.maxItems} selected',
                    style: texts.bodySmall,
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                0,
                AppSpacing.lg,
                AppSpacing.md,
              ),
              child: Text(_helperText, style: texts.bodySmall),
            ),
            const Divider(height: 1),
            Expanded(
              child: widget.items.isEmpty
                  ? const Center(
                child: EmptyState(
                  icon: Icons.inventory_2_outlined,
                  message: 'Your inventory is empty. Add an item first.',
                ),
              )
                  : ListView.builder(
                itemCount: widget.items.length,
                itemBuilder: (_, index) =>
                    _buildRow(widget.items[index]),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: ElevatedButton(
                onPressed: () =>
                    Navigator.pop(context, List<String>.of(_selected)),
                child: Text(
                  _selected.isEmpty ? 'Done' : 'Done (${_selected.length})',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRow(InventoryItem item) {
    final texts = context.texts;
    final colors = context.colors;
    final blocked = !item.canPost;
    final selected = _selected.contains(item.id);
    // A selected item stays tappable so it can be deselected.
    final enabled = selected || (!blocked && !_limitReached);

    return ListTile(
      enabled: enabled,
      onTap: enabled ? () => _toggle(item) : null,
      leading: SizedBox(
        width: 48,
        height: 48,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          child: ItemPhoto(url: item.coverUrl, iconSize: 20),
        ),
      ),
      title: Text(
        item.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: texts.titleSmall,
      ),
      subtitle: Text(
        item.inTrade
            ? 'In a trade'
            : item.isPosted
            ? 'In a post'
            : item.condition.label,
        style: texts.bodySmall,
      ),
      trailing: Checkbox(
        value: selected,
        onChanged: enabled ? (_) => _toggle(item) : null,
        activeColor: colors.primary,
      ),
    );
  }
}