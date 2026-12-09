import 'package:flutter/material.dart';

import '../models/inventory_item.dart';
import '../services/item_service.dart';
import '../services/post_service.dart';
import '../theme/theme.dart';
import '../widgets/common/common.dart';
import '../widgets/listing_card.dart';
import '../widgets/omni_bottom_bar.dart';
import 'add_item_screen.dart';
import 'item_details_screen.dart';
import 'post_details_screen.dart';
import 'post_item_screen.dart';
import 'trade_screen.dart';
import '../services/profile_service.dart';
import '../widgets/notifications/notification_bell.dart';

/// Room under the content, so the last row clears the bottom bar.
const double _bottomClearance = 120;

enum _ItemAction { viewPost, details, removePost }

class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  final ItemService _service = ItemService();
  final PostService _postService = PostService();

  List<InventoryItem> _items = [];
  bool _loading = true;
  String? _error;

  String? _bannerTitle;
  String? _bannerSubtitle;

  final ProfileService _profileService = ProfileService();
  String? _avatarUrl;
  String _displayName = '';

  int get _unpostedCount => _items.where((i) => i.canPost).length;

  @override
  void initState() {
    super.initState();
    _load();
    _loadProfile();
  }

  void _showMessage(String text) {
    if (!mounted) return;
    showAppMessage(context, text);
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final items = await _service.fetchMyInventory();
      if (!mounted) return;
      setState(() {
        _items = items;
        _error = null;
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not load your inventory.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Loads the name and photo for the app bar. A failure keeps the default avatar.
  Future<void> _loadProfile() async {
    try {
      final profile = await _profileService.fetchMyProfile();
      if (!mounted) return;
      setState(() {
        _avatarUrl = profile.avatarUrl;
        _displayName = profile.displayName;
      });
    } catch (_) {
      // Keep the default avatar.
    }
  }

  InventoryItem? _itemById(String id) {
    for (final item in _items) {
      if (item.id == id) return item;
    }
    return null;
  }

  void _showBanner({required String title, required String subtitle}) {
    if (!mounted) return;
    setState(() {
      _bannerTitle = title;
      _bannerSubtitle = subtitle;
    });
  }

  void _clearBanner() {
    if (_bannerTitle == null) return;
    setState(() {
      _bannerTitle = null;
      _bannerSubtitle = null;
    });
  }

  // ---------------------------------------------------------------------------
  // Actions
  // ---------------------------------------------------------------------------

  Future<void> _openAddItem() async {
    final result = await Navigator.push<AddItemResult>(
      context,
      MaterialPageRoute(builder: (_) => const AddItemScreen()),
    );
    if (result == null || !mounted) return;

    await _load();
    if (result.posted) {
      _showBanner(
        title: 'Post created',
        subtitle: 'Other traders can now see it on Home',
      );
      return;
    }
    final added = _itemById(result.itemId);
    if (added != null) {
      _showBanner(title: added.title, subtitle: 'Added to your inventory');
    }
  }

  /// Opens the Post an Item screen. [itemIds] pre-selects items; an empty
  /// list opens the form with nothing chosen.
  Future<void> _openPost({List<String> itemIds = const []}) async {
    _clearBanner();
    final posted = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => PostItemScreen(initialItemIds: itemIds),
      ),
    );
    if (!mounted) return;

    await _load();
    if (posted == true) {
      _showBanner(
        title: 'Post created',
        subtitle: 'Other traders can now see it on Home',
      );
    }
  }

  Future<void> _openDetails(InventoryItem item) async {
    final outcome = await Navigator.push<ItemDetailsOutcome>(
      context,
      MaterialPageRoute(builder: (_) => ItemDetailsScreen(item: item)),
    );
    if (outcome == null || !mounted) return;

    await _load();
    if (outcome == ItemDetailsOutcome.deleted) {
      _showBanner(
        title: 'Item deleted',
        subtitle: 'It and its photos were removed',
      );
    }
  }

  /// Opens the trade that holds this item. The inventory reloads on return,
  /// because the trade may have changed the item.
  Future<void> _openTrade(InventoryItem item) async {
    final tradeId = item.tradeId;
    if (tradeId == null) return;

    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => TradeScreen(tradeId: tradeId)),
    );
    if (mounted) await _load();
  }

  Future<void> _onCardTap(InventoryItem item) async {
    _clearBanner();

    if (item.inTrade) {
      await _openTrade(item);
      return;
    }

    if (!item.isPosted) {
      await _openDetails(item);
      return;
    }

    // Posted: show the choices.
    final action = await showModalBottomSheet<_ItemAction>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
      ),
      builder: (sheetContext) {
        final colors = sheetContext.colors;
        final texts = sheetContext.texts;

        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.lg,
                  AppSpacing.lg,
                  AppSpacing.sm,
                ),
                child: Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: texts.titleSmall,
                ),
              ),
              ListTile(
                leading: const Icon(Icons.info_outline_rounded),
                title: const Text('View details'),
                onTap: () => Navigator.pop(sheetContext, _ItemAction.details),
              ),
              ListTile(
                leading: const Icon(Icons.storefront_outlined),
                title: const Text('View post'),
                onTap: () => Navigator.pop(sheetContext, _ItemAction.viewPost),
              ),
              ListTile(
                leading: Icon(Icons.remove_circle_outline, color: colors.error),
                title: Text(
                  'Remove post',
                  style: texts.bodyLarge?.copyWith(color: colors.error),
                ),
                onTap: () =>
                    Navigator.pop(sheetContext, _ItemAction.removePost),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
          ),
        );
      },
    );

    if (!mounted || action == null) return;
    switch (action) {
      case _ItemAction.viewPost:
        await _openOwnPost(item);
        break;
      case _ItemAction.details:
        await _openDetails(item);
        break;
      case _ItemAction.removePost:
        await _confirmRemovePost(item);
        break;
    }
  }

  /// Opens the post as the owner sees it. If the owner removes the post
  /// there, the screen pops with true and the inventory reloads.
  Future<void> _openOwnPost(InventoryItem item) async {
    final postId = item.postId;
    if (postId == null) return;

    final removed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => PostDetailsScreen(postId: postId)),
    );
    if (!mounted || removed != true) return;

    await _load();
    _showBanner(
      title: 'Post removed',
      subtitle: 'Its items are available to post again',
    );
  }

  Future<void> _confirmRemovePost(InventoryItem item) async {
    final postId = item.postId;
    if (postId == null) return;

    final count = _items.where((i) => i.postId == postId).length;
    final confirmed = await showConfirmDialog(
      context,
      title: 'Remove this post?',
      message: 'The post holds $count ${count == 1 ? 'item' : 'items'}. '
          'They become available again, and any pending offers on this '
          'post are cancelled.',
      confirmLabel: 'Remove',
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    try {
      await _postService.removePost(postId);
      await _load();
      _showBanner(
        title: 'Post removed',
        subtitle: 'Its items are available to post again',
      );
    } on PostException catch (e) {
      _showMessage(e.message);
      await _load();
    } catch (_) {
      _showMessage('Could not remove the post. Please try again.');
    }
  }

  void _onTab(OmniTab tab) {
    switch (tab) {
      case OmniTab.home:
        Navigator.pop(context);
        break;
      case OmniTab.browse:
        Navigator.pushNamed(context, '/browse');
        break;
      case OmniTab.inventory:
        break;
      case OmniTab.trades:
        Navigator.pushNamed(context, '/trades');
        break;
    }
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: OmniAppBar(
        brand: true,
        automaticallyImplyLeading: false,
        actions: [
          const NotificationBell(),
          const ThemeToggleButton(),
          ProfileButton(
            name: _displayName,
            url: _avatarUrl,
            onTap: () => Navigator.pushNamed(context, '/profile')
                .then((_) => _loadProfile()),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.lg,
                AppSpacing.lg,
                0,
              ),
              sliver: SliverToBoxAdapter(child: _buildHeader()),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              sliver: _buildGrid(),
            ),
            const SliverPadding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.lg,
                AppSpacing.xl,
                AppSpacing.lg,
                0,
              ),
              sliver: SliverToBoxAdapter(
                child: InfoBanner(
                  icon: Icons.info_outline_rounded,
                  message: 'An item can be in only one post at a time. '
                      'Remove its post to post it again.',
                ),
              ),
            ),
            // Room so the last row is never hidden behind the bottom bar.
            const SliverToBoxAdapter(child: SizedBox(height: _bottomClearance)),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _openAddItem,
        child: const Icon(Icons.add, size: 30),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      bottomNavigationBar: OmniBottomBar(
        selected: OmniTab.inventory,
        onSelect: _onTab,
      ),
    );
  }

  Widget _buildHeader() {
    final count = _items.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_bannerTitle != null) ...[
          _AddedBanner(
            title: _bannerTitle!,
            subtitle: _bannerSubtitle ?? '',
            onClose: _clearBanner,
          ),
          const SizedBox(height: AppSpacing.lg),
        ],
        _PostEntryCard(
          unpostedCount: _unpostedCount,
          onTap: () => _openPost(),
        ),
        const SizedBox(height: AppSpacing.xl),
        Text(
          '$count ${count == 1 ? 'item' : 'items'}',
          style: context.texts.titleSmall,
        ),
        const SizedBox(height: AppSpacing.md),
      ],
    );
  }

  Widget _buildGrid() {
    if (_loading && _items.isEmpty) {
      return const SliverFillRemaining(
        hasScrollBody: false,
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_error != null && _items.isEmpty) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: ErrorState(message: _error!, onRetry: () => _load()),
      );
    }

    if (_items.isEmpty) {
      return const SliverFillRemaining(
        hasScrollBody: false,
        child: Center(
          child: EmptyState(
            icon: Icons.inventory_2_outlined,
            message: 'No items yet. Tap + to add your first item.',
          ),
        ),
      );
    }

    return SliverGrid.count(
      crossAxisCount: 2,
      mainAxisSpacing: AppSpacing.md,
      crossAxisSpacing: AppSpacing.md,
      childAspectRatio: AppSizes.gridAspectRatio,
      children: [
        for (final item in _items)
          ItemListingCard(
            item: item,
            onTap: () => _onCardTap(item),
            onPost: () => _openPost(itemIds: [item.id]),
          ),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// Small widgets
// -----------------------------------------------------------------------------

/// The entry point for posting. Opens the Post an Item screen.
class _PostEntryCard extends StatelessWidget {
  const _PostEntryCard({required this.unpostedCount, required this.onTap});

  final int unpostedCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;
    final enabled = unpostedCount > 0;

    final subtitle = !enabled
        ? 'Add an item first to create a post'
        : unpostedCount == 1
        ? 'Post this item, and choose what you want back'
        : 'Bundle items together and choose what you want back';

    return AppCard(
      onTap: enabled ? onTap : null,
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: enabled ? colors.secondary : colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Icon(
              Icons.storefront_outlined,
              color: enabled ? colors.onSecondary : colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Create a post',
                  style: texts.titleMedium?.copyWith(
                    color: enabled ? colors.onSurface : colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: texts.bodySmall,
                ),
              ],
            ),
          ),
          Icon(
            Icons.chevron_right_rounded,
            color: enabled ? colors.primary : colors.onSurfaceVariant,
          ),
        ],
      ),
    );
  }
}

/// Confirms that an item was added or a post was created or removed.
class _AddedBanner extends StatelessWidget {
  const _AddedBanner({
    required this.title,
    required this.subtitle,
    required this.onClose,
  });

  final String title;
  final String subtitle;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final texts = context.texts;

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: semantic.successContainer,
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.check_rounded, size: 20, color: semantic.success),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: texts.titleSmall,
                ),
                if (subtitle.isNotEmpty)
                  Text(subtitle, style: texts.bodySmall),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Dismiss',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.close_rounded),
            onPressed: onClose,
          ),
        ],
      ),
    );
  }
}