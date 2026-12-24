import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/post_details.dart';
import '../theme/theme.dart';
import '../widgets/common/common.dart';
import '../widgets/photo_viewer_screen.dart';
import 'make_offer_screen.dart';

/// One item's page: all of its photos and details.
/// The whole post is passed in, so moving between items needs no new request.
class ItemDetailScreen extends StatefulWidget {
  const ItemDetailScreen({super.key, required this.post, required this.index});

  final PostDetails post;

  /// Position of the item to show in [post.items].
  final int index;

  @override
  State<ItemDetailScreen> createState() => _ItemDetailScreenState();
}

class _ItemDetailScreenState extends State<ItemDetailScreen> {
  int _photoIndex = 0;

  PostDetailItem get _item => widget.post.items[widget.index];

  bool get _isOwner =>
      widget.post.ownerId == Supabase.instance.client.auth.currentUser?.id;

  /// Replaces this page with another item of the same post.
  /// Back still goes to the bundle page.
  void _openItem(int index) {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => ItemDetailScreen(post: widget.post, index: index),
      ),
    );
  }

  void _openViewer() {
    Navigator.push(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => PhotoViewerScreen(
          urls: _item.photoUrls,
          initialIndex: _photoIndex,
        ),
      ),
    );
  }

  void _makeOffer() {
    // Offers always cover the whole post, even when the user opened one item.
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => MakeOfferScreen(post: widget.post)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final post = widget.post;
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
          if (post.isBundle)
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.lg),
              child: Center(
                child: Text(
                  '${widget.index + 1} of ${post.items.length}',
                  style: texts.bodySmall
                      ?.copyWith(color: context.semantic.onMedia),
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
            const SizedBox(height: AppSpacing.sm),
            Text(
              description.isEmpty ? 'No description added.' : description,
              style: texts.bodyLarge,
            ),
            if (post.isBundle) ...[
              const SizedBox(height: AppSpacing.xl),
              const SectionLabel('Other items in this bundle'),
              const SizedBox(height: AppSpacing.sm),
              _buildOtherItems(post),
            ],
          ],
        ),
      ),
      bottomNavigationBar: _isOwner
          ? null
          : MakeOfferBar(itemCount: post.items.length, onPressed: _makeOffer),
    );
  }

  /// The photo strip. Swipe to see every photo. Tap a photo, or the
  /// counter, to open it full screen.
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

  /// Thumbnails of the other items in the bundle. The current item is left out.
  Widget _buildOtherItems(PostDetails post) {
    final otherIndexes = [
      for (var i = 0; i < post.items.length; i++)
        if (i != widget.index) i,
    ];

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final i in otherIndexes)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(right: AppSpacing.md),
              child: _OtherItemTile(
                item: post.items[i],
                onTap: () => _openItem(i),
              ),
            ),
          ),
      ],
    );
  }
}

class _OtherItemTile extends StatelessWidget {
  const _OtherItemTile({required this.item, required this.onTap});

  final PostDetailItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.lg),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(AppRadius.lg),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.md),
                child: ItemPhoto(url: item.coverUrl, iconSize: 22),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            item.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.texts.labelMedium,
          ),
        ],
      ),
    );
  }
}