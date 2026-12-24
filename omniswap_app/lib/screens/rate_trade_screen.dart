import 'dart:async';

import 'package:flutter/material.dart';

import '../models/trade_rating.dart';
import '../services/rating_service.dart';
import '../theme/theme.dart';
import '../widgets/common/common.dart';
import '../widgets/rating/rating_widgets.dart';

/// The rating prompt. It opens once, on the spot, when a trade ends while the
/// user is looking at it. It is never reached from History or the Trades
/// list, and it cannot be reopened later.
///
/// The user has two choices, and both are final:
///   Submit rating: saves the stars and feedback. This is the only rating.
///   Skip:          records that the user chose not to rate.
/// Back works like Skip. Both ask for confirmation first.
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
  /// Longest wait for the server before a request is treated as failed.
  static const Duration _requestTimeout = Duration(seconds: 10);

  late final RatingService _service;

  TradeRatingState? _state;
  bool _loading = true;
  String? _loadError;
  bool _submitting = false;
  bool _skipping = false;

  int _stars = 0;
  final Set<String> _tags = {};

  bool get _busy => _submitting || _skipping;

  /// Only an open prompt has choices to make.
  bool get _canAnswer => _state?.canRate ?? false;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? RatingService();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final state = await _service
          .fetchState(widget.tradeId)
          .timeout(_requestTimeout);
      if (!mounted) return;
      setState(() => _state = state);
    } on RatingException catch (e) {
      if (mounted) setState(() => _loadError = e.message);
    } catch (_) {
      if (mounted) {
        setState(() => _loadError = 'Could not load this trade. Please try again.');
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

  /// Leaves the screen. Nothing here waits on the server.
  void _leave() {
    if (mounted) Navigator.of(context).pop(false);
  }

  /// Back gesture and the system back button. While a rating can still be
  /// given, back means Skip, so it asks first. Otherwise it simply leaves.
  void _onBack() {
    if (_busy) return;
    if (_canAnswer) {
      unawaited(_requestSkip());
    } else {
      _leave();
    }
  }

  Future<void> _submit() async {
    if (_busy || _stars == 0 || !_canAnswer) return;

    final name = _state?.giver?.name ?? 'your trader';
    setState(() => _submitting = true);

    // Taken first, because this screen is gone after a successful save.
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);

    try {
      await _service
          .submit(
        tradeId: widget.tradeId,
        stars: _stars,
        tags: _tags.toList(),
      )
          .timeout(_requestTimeout);
      messenger.showSnackBar(
        SnackBar(content: Text('Thanks! Your rating for $name is saved.')),
      );
      navigator.pop(true);
    } on RatingException catch (e) {
      _showMessage(e.message);
    } catch (_) {
      _showMessage('Could not save your rating. Check your connection and try again.');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  /// Confirms first, because skipping cannot be undone. Stars and feedback
  /// are discarded, so the dialog says so when something was picked.
  Future<void> _requestSkip() async {
    if (_busy) return;

    final name = _state?.giver?.name ?? 'this trader';
    final hasChoices = _stars > 0 || _tags.isNotEmpty;

    final confirmed = await showConfirmDialog(
      context,
      title: 'Skip rating?',
      message: hasChoices
          ? 'Your stars and feedback will be discarded, and you will not be '
          'able to rate $name for this trade.'
          : "You won't be able to rate $name for this trade later.",
      confirmLabel: 'Skip',
      cancelLabel: 'Back to rating',
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    await _skip();
  }

  /// Records the skip, then leaves. A failed or slow record never keeps the
  /// user on this screen. The prompt is never offered again, so a missed
  /// record has no effect the user can see.
  Future<void> _skip() async {
    setState(() => _skipping = true);
    try {
      await _service.close(widget.tradeId).timeout(_requestTimeout);
    } catch (e) {
      debugPrint('Recording the skipped rating failed: $e');
    }
    _leave();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      // Back is handled here, so it can ask before skipping.
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: OmniScaffold(
        appBar: const OmniAppBar(title: Text('Rate trader')),
        body: _buildBody(),
        bottomNavigationBar: _buildBar(),
      ),
    );
  }

  Widget _buildBody() {
    final state = _state;

    if (state == null) {
      if (_loading) {
        return const Center(child: CircularProgressIndicator());
      }
      return ErrorState(
        message: _loadError ?? 'Could not load this trade.',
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
        if (giver != null) ...[
          _TraderCard(partner: giver),
          const SizedBox(height: AppSpacing.xl),
        ],
        ..._answerSection(state),
      ],
    );
  }

  /// The part that changes with the state: the saved rating, the choices,
  /// or the reason no rating is possible.
  List<Widget> _answerSection(TradeRatingState state) {
    if (state.rated) {
      return [
        const SectionLabel('Your rating'),
        const SizedBox(height: AppSpacing.md),
        AppCard(child: RatingSummary(state: state)),
      ];
    }

    if (state.canRate) {
      return [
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
          'Rating is optional and you can only do it now. Ratings are public '
              "and can't be changed after you submit.",
          style: context.texts.bodySmall,
        ),
      ];
    }

    return [
      InfoBanner(
        icon: Icons.timer_off_outlined,
        message: _closedMessage(state),
      ),
    ];
  }

  Widget? _buildBar() {
    final state = _state;

    if (state == null) {
      if (_loading) return null;
      return _BarShell(
        child: OutlinedButton(
          onPressed: _leave,
          child: const Text('Close'),
        ),
      );
    }

    if (!_canAnswer) {
      return _BarShell(
        child: ElevatedButton(
          onPressed: _leave,
          child: const Text('Done'),
        ),
      );
    }

    final colors = context.colors;
    final canSubmit = _stars > 0 && !_busy;

    return _BarShell(
      hint: _stars == 0 ? 'Pick a star rating to submit, or skip.' : null,
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: _busy ? null : () => unawaited(_requestSkip()),
              child: _skipping
                  ? _spinner(colors.onSurface)
                  : const Text('Skip'),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            flex: 2,
            child: ElevatedButton(
              onPressed: canSubmit ? _submit : null,
              child: _submitting
                  ? _spinner(colors.onSecondary)
                  : const Text('Submit rating'),
            ),
          ),
        ],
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
      'closed' => 'You skipped rating this trade, so it can no longer be rated.',
      'window_closed' => 'The time to rate this trade has passed.',
      _ => 'Ratings are only for completed trades, and for trades cancelled '
          'because of an item problem or a no-show.',
    };
  }
}

// -----------------------------------------------------------------------------
// Widgets
// -----------------------------------------------------------------------------

/// Says how the trade ended, and invites a rating only while one is possible.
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
            ? 'Trade completed. How did it go with $name?'
            : 'Trade completed.',
        highlighted: state.canRate,
      );
    }

    if (state.status == 'cancelled') {
      final key = state.cancelReason;
      final reason = key == null
          ? 'This trade was cancelled.'
          : 'This trade was cancelled: ${cancelReasonText(key)}.';
      return InfoBanner(
        icon: Icons.cancel_outlined,
        message: state.canRate ? '$reason You can rate $name, or skip.' : reason,
        highlighted: state.canRate,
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

/// The bottom bar, with the same look as the other screens. An optional
/// hint sits above the buttons.
class _BarShell extends StatelessWidget {
  const _BarShell({required this.child, this.hint});

  final Widget child;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final hintText = hint;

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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (hintText != null) ...[
                Text(
                  hintText,
                  textAlign: TextAlign.center,
                  style: context.texts.bodySmall,
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
              child,
            ],
          ),
        ),
      ),
    );
  }
}