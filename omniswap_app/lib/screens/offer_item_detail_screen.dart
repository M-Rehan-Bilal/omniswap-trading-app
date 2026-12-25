import 'package:flutter/material.dart';

import '../models/post_details.dart';
import '../theme/theme.dart';
import '../widgets/common/common.dart';
import '../widgets/photo_viewer_screen.dart';

/// The full page of one item in an offer. It matches the item page of a
/// post, so an item reads the same everywhere in the app.
///
/// When [items] has more than one entry (the other side of the trade), the
/// Previous and Next buttons move through them without a new screen.
class OfferItemDetailScreen extends StatefulWidget {
  const OfferItemDetailScreen({
    super.key,
    required this.items,
    required this.initialIndex,
    required this.subtitle,
  }) : assert(items.length > 0);

  final List<PostDetailItem> items;
  final int initialIndex;

  /// Who this item belongs to, e.g. "Offered by Muhammad Rehan".
  final String subtitle;

  @override
  State<OfferItemDetailScreen> createState() => _OfferItemDetailScreenState();
}

class _OfferItemDetailScreenState extends State<OfferItemDetailScreen> {
  late int _itemIndex = widget.initialIndex;
  int _photoIndex = 0;

  PostDetailItem get _item => widget.items[_itemIndex];
  bool get _hasMany => widget.items.length > 1;

  void _move(int delta) {
    final next = _itemIndex + delta;
    if (next < 0 || next >= widget.items.length) return;
    setState(() {
      _itemIndex = next;
      _photoIndex = 0;
    });
  }

  void _openViewer() {
    final urls = _item.photoUrls;
    if (urls.isEmpty) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => PhotoViewerScreen(
          urls: urls,
          initialIndex: _photoIndex,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final item = _item;
    final texts = context.texts;
    final colors = context.colors;
    final description = item.description.trim();

    return OmniScaffold(
      appBar: OmniAppBar(
        title: Text(
          item.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (_hasMany)
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.lg),
              child: Center(
                child: Text(
                  '${_itemIndex + 1} of ${widget.items.length}',
                  style: texts.bodySmall,
                ),
              ),
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildPhotos(item),
            if (item.photoCount > 1) ...[
              const SizedBox(height: AppSpacing.sm),
              PageDots(count: item.photoCount, index: _photoIndex),
            ],
            const SizedBox(height: AppSpacing.lg),
            Text(
              widget.subtitle,
              style: texts.bodySmall,
            ),
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: [
                Expanded(
                  child: Text(item.title, style: texts.headlineMedium),
                ),
                const SizedBox(width: AppSpacing.md),
                StatusChip(label: item.condition.label),
              ],
            ),
            if (item.manufactureYear != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Manufactured ${item.manufactureYear}',
                style: texts.bodyMedium
                    ?.copyWith(color: colors.onSurfaceVariant),
              ),
            ],
            const SizedBox(height: AppSpacing.xl),
            const SectionLabel('About this item'),
            const SizedBox(height: AppSpacing.sm),            AppCard(
              child: Text(
                description.isEmpty ? 'No description added.' : description,
                style: texts.bodyLarge,
              ),
            ),
            if (item.isLegacy) ...[
              const SizedBox(height: AppSpacing.md),
              const InfoBanner(
                icon: Icons.history_rounded,
                message: 'The original details of this item were not recorded. '
                    'The details shown are the latest ones we have.',
              ),
            ],
          ],
        ),
      ),
      bottomNavigationBar: _hasMany ? _buildPager() : null,
    );
  }

  /// The photo strip. Swipe for more photos, tap to open full screen.
  Widget _buildPhotos(PostDetailItem item) {
    final urls = item.photoUrls;
    final hasPhotos = urls.isNotEmpty;

    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: SizedBox(
        height: 300,
        width: double.infinity,
        child: Stack(
          children: [
            PageView.builder(
              // A new key starts the photos at the first one for each item.
              key: ValueKey(_itemIndex),
              itemCount: hasPhotos ? urls.length : 1,
              onPageChanged: (i) => setState(() => _photoIndex = i),
              itemBuilder: (_, i) => GestureDetector(
                onTap: hasPhotos ? _openViewer : null,
                child: ItemPhoto(
                  url: hasPhotos ? urls[i] : null,
                  iconSize: 56,
                ),
              ),
            ),
            if (hasPhotos)
              Positioned(
                bottom: AppSpacing.md,
                right: AppSpacing.md,
                child: GestureDetector(
                  onTap: _openViewer,
                  child: StatusChip(
                    label: '${_photoIndex + 1}/${urls.length}',
                    icon: Icons.open_in_full_rounded,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPager() {
    final colors = context.colors;
    final isFirst = _itemIndex == 0;
    final isLast = _itemIndex == widget.items.length - 1;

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
                child: OutlinedButton.icon(
                  onPressed: isFirst ? null : () => _move(-1),
                  icon: const Icon(Icons.chevron_left_rounded),
                  label: const Text('Previous'),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: ElevatedButton(
                  onPressed: isLast ? null : () => _move(1),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Next'),
                      SizedBox(width: AppSpacing.xs),
                      Icon(Icons.chevron_right_rounded, size: 18),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}