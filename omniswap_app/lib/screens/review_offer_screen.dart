import 'package:flutter/material.dart';

import '../models/inventory_item.dart';
import '../models/post_details.dart';
import '../services/offer_service.dart';
import '../theme/theme.dart';
import '../widgets/common/common.dart';
import '../navigation/omni_nav.dart';

/// Step 2 of making an offer: shows what you give and what you get,
/// then sends the offer.
class ReviewOfferScreen extends StatefulWidget {
  const ReviewOfferScreen({
    super.key,
    required this.post,
    required this.offeredItems,
    this.service,
  });

  /// The post being offered for. Everything in it is what you get.
  final PostDetails post;

  /// The items from your inventory that you give.
  final List<InventoryItem> offeredItems;

  /// Optional, so tests can inject a fake service.
  final OfferService? service;

  @override
  State<ReviewOfferScreen> createState() => _ReviewOfferScreenState();
}

class _ReviewOfferScreenState extends State<ReviewOfferScreen> {
  late final OfferService _service;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? OfferService();
  }

  Future<void> _send() async {
    if (_sending) return;

    // Taken first, because this screen is gone after a successful send.
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);

    setState(() => _sending = true);
    try {
      await _service.createOffer(
        postId: widget.post.postId,
        itemIds: [for (final item in widget.offeredItems) item.id],
      );
      messenger.showSnackBar(const SnackBar(content: Text('Offer sent')));

      // My Offers lives under the Trades tab. Go back to the root screen,
      // then open it.
      navigator.pushNamedAndRemoveUntil<Object?>(
        '/trades',
            (route) => route.isFirst,
        arguments: OmniNav.tabArgument,
      );
    } on OfferException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Could not send the offer. Please try again.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final give = [
      for (final item in widget.offeredItems)
        _Entry(title: item.title, url: item.coverUrl),
    ];
    final get = [
      for (final item in widget.post.items)
        _Entry(title: item.title, url: item.coverUrl),
    ];

    return PopScope(
      // Don't let the user leave while the offer is being sent.
      canPop: !_sending,
      child: OmniScaffold(
        appBar: const OmniAppBar(title: Text('Review Offer')),
        body: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            _BundleCard(title: 'You give', entries: give),
            const SizedBox(height: AppSpacing.lg),
            _BundleCard(
              title: 'You get',
              subtitle: 'from ${widget.post.owner.name}',
              entries: get,
            ),
          ],
        ),
        bottomNavigationBar: _SendBar(sending: _sending, onPressed: _send),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Widgets
// -----------------------------------------------------------------------------

class _Entry {
  const _Entry({required this.title, required this.url});

  final String title;
  final String? url;
}

/// A card with a heading, photo tiles joined by "+", and one combined title
/// underneath, e.g. "PS5 + Android".
class _BundleCard extends StatelessWidget {
  const _BundleCard({
    required this.title,
    required this.entries,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final List<_Entry> entries;

  static const double _tileSize = 104;

  String get _combinedTitle => entries.map((e) => e.title).join(' + ');

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final colors = context.colors;
    final sub = subtitle;

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(title, style: texts.titleMedium),
              if (sub != null) ...[
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: texts.bodySmall,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.md),

          // Tiles in one row. Scrolls sideways if there are many items.
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var i = 0; i < entries.length; i++) ...[
                  if (i > 0)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                      ),
                      child: Text(
                        '+',
                        style: texts.titleMedium
                            ?.copyWith(color: colors.onSurfaceVariant),
                      ),
                    ),
                  _PhotoTile(url: entries[i].url, size: _tileSize),
                ],
              ],
            ),
          ),

          const SizedBox(height: AppSpacing.md),
          Text(
            _combinedTitle,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: texts.titleSmall,
          ),
        ],
      ),
    );
  }
}

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({required this.url, required this.size});

  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(AppSpacing.xs),
      decoration: BoxDecoration(
        color: context.colors.primaryContainer,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.sm),
        child: ItemPhoto(url: url, iconSize: 32),
      ),
    );
  }
}

/// The bottom Send Offer button.
class _SendBar extends StatelessWidget {
  const _SendBar({required this.sending, required this.onPressed});

  final bool sending;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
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
          child: ElevatedButton(
            onPressed: sending ? null : onPressed,
            child: sending
                ? SizedBox(
              height: 22,
              width: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: colors.onSecondary,
              ),
            )
                : const Text('Send Offer'),
          ),
        ),
      ),
    );
  }
}