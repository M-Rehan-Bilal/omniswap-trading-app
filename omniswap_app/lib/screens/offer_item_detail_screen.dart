import 'package:flutter/material.dart';

import '../models/post_details.dart';
import '../theme/omni_colors.dart';
import '../widgets/detail_widgets.dart' show ConditionChip, PageDots, SectionLabel;
import '../widgets/item_photo.dart';
import '../widgets/photo_viewer_screen.dart';

/// The full page of one item in an offer. It looks like the item page of a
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
    final description = item.description.trim();

    return Scaffold(
      backgroundColor: kOmniBg,
      appBar: AppBar(
        backgroundColor: kOmniSurface,
        elevation: 0,
        iconTheme: const IconThemeData(color: kOmniInk),
        title: Text(
          item.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w800, color: kOmniInk),
        ),
        actions: [
          if (_hasMany)
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Center(
                child: Text(
                  '${_itemIndex + 1} of ${widget.items.length}',
                  style: const TextStyle(color: kOmniMuted, fontSize: 13),
                ),
              ),
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildPhotos(item),
            if (item.photoCount > 1) ...[
              const SizedBox(height: 8),
              PageDots(count: item.photoCount, index: _photoIndex),
            ],
            const SizedBox(height: 16),
            Text(
              widget.subtitle,
              style: const TextStyle(color: kOmniMuted, fontSize: 13),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Text(
                    item.title,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: kOmniInk,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                ConditionChip(item.condition.label),
              ],
            ),
            if (item.manufactureYear != null) ...[
              const SizedBox(height: 4),
              Text(
                'Manufactured ${item.manufactureYear}',
                style: const TextStyle(color: kOmniMuted, fontSize: 14),
              ),
            ],
            const SizedBox(height: 20),
            const SectionLabel('ABOUT THIS ITEM'),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: kOmniSurface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: kOmniBorder),
              ),
              child: Text(
                description.isEmpty ? 'No description added.' : description,
                style: const TextStyle(
                  color: kOmniInk,
                  fontSize: 15,
                  height: 1.4,
                ),
              ),
            ),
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
      borderRadius: BorderRadius.circular(16),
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
                bottom: 12,
                right: 12,
                child: GestureDetector(
                  onTap: _openViewer,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: kOmniSurface,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${_photoIndex + 1}/${urls.length}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: kOmniInk,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(Icons.open_in_full,
                            size: 14, color: kOmniInk),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPager() {
    final isFirst = _itemIndex == 0;
    final isLast = _itemIndex == widget.items.length - 1;

    return Container(
      color: kOmniSurface,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: isFirst ? null : () => _move(-1),
                  icon: const Icon(Icons.chevron_left_rounded),
                  label: const Text(
                    'Previous',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: kOmniInk,
                    side: const BorderSide(color: kOmniBorder),
                    minimumSize: const Size.fromHeight(52),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton(
                  onPressed: isLast ? null : () => _move(1),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: kOmniYellow,
                    foregroundColor: kOmniInk,
                    disabledBackgroundColor: kOmniYellow.withOpacity(0.45),
                    disabledForegroundColor: kOmniInk.withOpacity(0.5),
                    elevation: 0,
                    minimumSize: const Size.fromHeight(52),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Next',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      SizedBox(width: 4),
                      Icon(Icons.chevron_right_rounded),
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