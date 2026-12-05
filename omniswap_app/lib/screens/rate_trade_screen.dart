import 'package:flutter/material.dart';

import '../models/trade_rating.dart';
import '../services/rating_service.dart';
import '../theme/theme.dart';
import '../widgets/common/common.dart';
import '../widgets/rating/rating_widgets.dart';

/// The rating prompt. It opens once, right after the trade ends, and the
/// user has two choices:
///   Submit rating: saves the stars and tags. This is the only rating.
///   Close:         ends the prompt. The trade can never be rated afterwards.
/// Back navigation counts as Close, so there is no third option.
///
/// Pops with true once a rating is saved, otherwise false.
class RateTradeScreen extends StatefulWidget {
  const RateTradeScreen({super.key, required this.tradeId, this.service});

  final String tradeId;

  /// Optional, so tests can inject a fake service.
  final RatingService? service;

  @override
  State<RateTradeScreen> createState() => _RateTradeScreenState();
}

class _RateTradeScreenState extends State<RateTradeScreen> {
  late final RatingService _service;

  TradeRatingState? _state;
  bool _loading = true;
  String? _error;
  bool _submitting = false;
  bool _closing = false;

  int _stars = 0;
  final Set<String> _tags = {};

  bool get _busy => _submitting || _closing;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? RatingService();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final state = await _service.fetchState(widget.tradeId);
      if (!mounted) return;
      setState(() => _state = state);
    } on RatingException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not load this trade. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _toggleTag(String key) {
    setState(() {
      if (!_tags.remove(key)) _tags.add(key);
    });
  }

  void _showMessage(String text) {
    if (!mounted) return;
    showAppMessage(context, text);
  }

  Future<void> _submit() async {
    if (_busy || _stars == 0) return;

    final name = _state?.giver?.name ?? 'your trader';
    setState(() => _submitting = true);

    // Taken first, because this screen is gone after a successful save.
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);

    try {
      await _service.submit(
        tradeId: widget.tradeId,
        stars: _stars,
        tags: _tags.toList(),
      );
      messenger.showSnackBar(
        SnackBar(content: Text('Thanks! Your rating for $name is saved.')),
      );
      navigator.pop(true);
    } on RatingException catch (e) {
      _showMessage(e.message);
    } catch (_) {
      _showMessage('Could not save your rating. Please try again.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  /// Records the close, so the trade can never be rated later. If the
  /// close fails, the screen stays open, so the user can try again.
  Future<void> _close() async {
    if (_busy) return;

    final state = _state;
    // Nothing to record when the prompt was never loaded or is already
    // answered. Leaving is enough.
    if (state == null || !state.canRate) {
      Navigator.of(context).pop(false);
      return;
    }

    setState(() => _closing = true);
    final navigator = Navigator.of(context);
    try {
      await _service.close(widget.tradeId);
      navigator.pop(false);
    } on RatingException catch (e) {
      _showMessage(e.message);
    } catch (_) {
      _showMessage('Could not close this rating. Please try again.');
    } finally {
      if (mounted) setState(() => _closing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = _state;

    return PopScope(
      // Back navigation is the same choice as Close, so it is handled here.
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Rate trader')),
        body: _buildBody(state),
        bottomNavigationBar: state == null || !state.applicable
            ? _buildCloseOnlyBar()
            : _buildBar(state),
      ),
    );
  }

  Widget _buildBody(TradeRatingState? state) {
    if (state == null) {
      if (_loading) {
        return const Center(child: CircularProgressIndicator());
      }
      return ErrorState(
        message: _error ?? 'Could not load this trade.',
        onRetry: _load,
      );
    }

    if (!state.applicable) {
      return const Center(
        child: EmptyState(
          icon: Icons.person_off_outlined,
          message: 'There is nobody to rate in this trade.',
        ),
      );
    }

    final giver = state.giver;
    final name = giver?.name ?? 'your trader';

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        _StatusBanner(state: state, name: name),
        const SizedBox(height: AppSpacing.lg),
        if (giver != null) _TraderCard(partner: giver),
        const SizedBox(height: AppSpacing.xl),
        if (state.rated) ...[
          const SectionLabel('Your rating'),
          const SizedBox(height: AppSpacing.md),
          AppCard(child: RatingSummary(state: state)),
        ] else if (state.canRate) ...[
          const SectionLabel('How was it?'),
          const SizedBox(height: AppSpacing.md),
          AppCard(
            child: StarPicker(
              value: _stars,
              enabled: !_busy,
              onChanged: (value) => setState(() => _stars = value),
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          const SectionLabel('What stood out? (optional)'),
          const SizedBox(height: AppSpacing.md),
          TagChoices(
            selected: _tags,
            enabled: !_busy,
            onToggle: _toggleTag,
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            'This is your only chance to rate this trade. Ratings are public '
                "and can't be changed later.",
            style: context.texts.bodySmall,
          ),
        ] else
          InfoBanner(
            icon: Icons.timer_off_outlined,
            message: _closedMessage(state),
          ),
      ],
    );
  }

  /// Submit and Close while the prompt is open.
  Widget _buildBar(TradeRatingState state) {
    if (!state.canRate) {
      return _BarShell(
        child: OutlinedButton(
          onPressed: _busy ? null : _close,
          child: const Text('Close'),
        ),
      );
    }

    final canSubmit = _stars > 0 && !_busy;

    return _BarShell(
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: _busy ? null : _close,
              child: _closing
                  ? _spinner(context.colors.onSurface)
                  : const Text('Close'),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            flex: 2,
            child: ElevatedButton(
              onPressed: canSubmit ? _submit : null,
              child: _submitting
                  ? _spinner(context.colors.onSecondary)
                  : const Text('Submit rating'),
            ),
          ),
        ],
      ),
    );
  }

  /// Shown when there is no state to answer, so the user can always leave.
  Widget _buildCloseOnlyBar() {
    return _BarShell(
      child: OutlinedButton(
        onPressed: _busy ? null : () => Navigator.of(context).pop(false),
        child: const Text('Close'),
      ),
    );
  }

  Widget _spinner(Color color) => SizedBox(
    height: 22,
    width: 22,
    child: CircularProgressIndicator(strokeWidth: 2.5, color: color),
  );

  String _closedMessage(TradeRatingState state) {
    return switch (state.reason) {
      'closed' =>
      'You closed the rating for this trade, so it can no longer be rated.',
      'window_closed' => 'The time to rate this trade has passed.',
      _ =>
      'Ratings are only for completed trades, and for trades cancelled '
          'because of an item problem or a no-show.',
    };
  }
}

// -----------------------------------------------------------------------------
// Widgets
// -----------------------------------------------------------------------------

/// Says how the trade ended, and what the user can do now.
class _StatusBanner extends StatelessWidget {
  const _StatusBanner({required this.state, required this.name});

  final TradeRatingState state;
  final String name;

  @override
  Widget build(BuildContext context) {
    if (state.status == 'completed') {
      return InfoBanner(
        icon: Icons.check_circle_outline_rounded,
        message: state.canRate
            ? 'Trade completed. Rate $name now, or close this screen.'
            : 'Trade completed.',
        highlighted: state.canRate,
      );
    }

    if (state.status == 'cancelled') {
      final key = state.cancelReason;
      return InfoBanner(
        icon: Icons.cancel_outlined,
        message: key == null
            ? 'This trade was cancelled.'
            : 'This trade was cancelled: ${cancelReasonText(key)}.',
      );
    }

    return const SizedBox.shrink();
  }
}

/// The trader being rated: avatar, name, what they did, and their rating.
class _TraderCard extends StatelessWidget {
  const _TraderCard({required this.partner});

  final RatingPartner partner;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;
    final rating = partner.rating;

    return AppCard(
      child: Row(
        children: [
          AppAvatar(
            name: partner.name,
            url: partner.avatarUrl,
            radius: 30,
            ringed: true,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  partner.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: texts.titleMedium,
                ),
                const SizedBox(height: AppSpacing.xs),
                Text('Gave you items in this trade', style: texts.bodySmall),
              ],
            ),
          ),
          if (rating != null) ...[
            const SizedBox(width: AppSpacing.sm),
            RatingChip(rating: rating),
          ],
        ],
      ),
    );
  }
}

/// The bottom bar, with the same look as the other screens.
class _BarShell extends StatelessWidget {
  const _BarShell({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.colors.surface,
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
          child: child,
        ),
      ),
    );
  }
}