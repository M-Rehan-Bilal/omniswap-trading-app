import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/trade_summary.dart';
import '../services/cycle_service.dart';
import '../services/trade_action_service.dart';
import '../theme/theme.dart';
import '../widgets/common/common.dart';

/// Where both trade codes are checked, on one screen.
///
/// The top card shows my own code, so the other person can read it from my
/// phone. Below it I type the code of the person giving me items. Then I
/// confirm that the items match, and the verification is recorded.
///
/// The screen follows the trade live. When the other person confirms, a note
/// appears here at once. If the trade ends while this screen is open, it
/// closes and the trade screen takes over.
///
/// Pops with true once the trade changed (verified, cancelled or ended).
class VerifyItemScreen extends StatefulWidget {
  const VerifyItemScreen({
    super.key,
    required this.tradeId,
    required this.itemTitles,
    required this.itemPhotoUrl,
    required this.giverId,
    required this.fromName,
    required this.myCode,
  });

  final String tradeId;

  /// The items I am receiving.
  final List<String> itemTitles;
  final String? itemPhotoUrl;

  /// The person who gives me the items.
  final String giverId;
  final String fromName;

  /// My own code, shown here so the other person can read it from this screen.
  final String myCode;

  @override
  State<VerifyItemScreen> createState() => _VerifyItemScreenState();
}

class _VerifyItemScreenState extends State<VerifyItemScreen> {
  static const int _codeLength = 6;

  final TradeActionService _service = TradeActionService();
  final CycleService _cycles = CycleService();
  final TextEditingController _codeController = TextEditingController();
  final FocusNode _codeFocus = FocusNode();

  RealtimeChannel? _watch;
  bool _accepted = false;
  bool _busy = false;

  /// True once the other person has confirmed receiving my items.
  bool _giverVerified = false;

  /// The typed code in upper case.
  String get _code => _codeController.text.toUpperCase();

  bool get _codeReady => _code.length == _codeLength;

  bool get _canComplete => !_busy && _codeReady && _accepted;

  String get _hint => _codeReady
      ? 'Accept the items to continue.'
      : "Type ${widget.fromName}'s code to continue.";

  @override
  void initState() {
    super.initState();
    _codeController.addListener(_refresh);
    _codeFocus.addListener(_refresh);
    _watch = _service.watchTrade(widget.tradeId, _refreshState);
    _refreshState();
  }

  @override
  void dispose() {
    final watch = _watch;
    if (watch != null) _service.stopWatching(watch);
    _codeController.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  void _showMessage(String text) {
    if (!mounted) return;
    showAppMessage(context, text);
  }

  /// Reads the trade again after a change. Shows whether the other person has
  /// confirmed receiving, and closes this screen if the trade has ended.
  /// Paused while this screen is running its own action, so the two never
  /// pop the screen twice.
  Future<void> _refreshState() async {
    if (_busy) return;
    try {
      final status = await _service.fetchStatus(widget.tradeId);
      final people = await _cycles.fetchParticipants(widget.tradeId);
      if (!mounted || _busy) return;

      var giverVerified = false;
      for (final person in people) {
        if (person.userId == widget.giverId) giverVerified = person.verified;
      }
      setState(() => _giverVerified = giverVerified);

      if (status != TradeStatus.pending) {
        _showMessage('This trade is ${status.label.toLowerCase()} now.');
        Navigator.of(context).pop(true);
      }
    } catch (e) {
      debugPrint('Verify screen refresh failed: $e');
    }
  }

  /// Sends the typed code to the database. The database checks it against
  /// the giver's code. The trade completes only when everyone has verified.
  Future<void> _completeTrade() async {
    if (!_canComplete) return;
    setState(() => _busy = true);

    final navigator = Navigator.of(context);
    try {
      await _service.verifyReceipt(tradeId: widget.tradeId, code: _code);
      navigator.pop(true); // The trade screen reloads.
    } on TradeActionException catch (e) {
      if (!mounted) return;
      _showMessage(e.message);
      // Clear a wrong or rejected code, so the user can type it again.
      _codeController.clear();
      _codeFocus.requestFocus();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Asks for a reason, then cancels the trade. The reason is required.
  Future<void> _rejectAndCancel() async {
    if (_busy) return;

    final reason = await showCancelReasonDialog(
      context,
      title: 'Cancel this trade?',
    );
    if (reason == null || !mounted) return;

    setState(() => _busy = true);
    final navigator = Navigator.of(context);
    try {
      await _service.cancelTrade(tradeId: widget.tradeId, reason: reason);
      navigator.pop(true); // The trade screen reloads.
    } on TradeActionException catch (e) {
      _showMessage(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;
    final name = widget.fromName;

    return PopScope(
      // Do not leave while the trade is being verified or cancelled.
      canPop: !_busy,
      child: OmniScaffold(
        appBar: const OmniAppBar(title: Text('Verify items')),
        body: SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            children: [
              _ReceivingCard(
                titles: widget.itemTitles,
                fromName: name,
                photoUrl: widget.itemPhotoUrl,
              ),
              if (_giverVerified) ...[
                const SizedBox(height: AppSpacing.lg),
                InfoBanner(
                  icon: Icons.check_circle_outline_rounded,
                  message: '$name has confirmed receiving your items.',
                  highlighted: true,
                ),
              ],
              const SizedBox(height: AppSpacing.xl),

              // 1. My code, for the other person to read.
              const SectionLabel('Your code'),
              const SizedBox(height: AppSpacing.sm),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _slotRow(widget.myCode, filled: true, showCursor: false),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'Show this code to $name. They type it to confirm '
                          'they received your items.',
                      textAlign: TextAlign.center,
                      style: texts.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),

              // 2. Their code, typed here.
              SectionLabel("$name's code"),
              const SizedBox(height: AppSpacing.sm),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildCodeEntry(),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'Ask $name for their code, then type it here.',
                      textAlign: TextAlign.center,
                      style: texts.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xl),

              // 3. One confirmation.
              const SectionLabel('Check the items'),
              const SizedBox(height: AppSpacing.sm),
              AppCard(
                highlighted: _accepted,
                padding: EdgeInsets.zero,
                child: CheckboxListTile(
                  value: _accepted,
                  onChanged: _busy
                      ? null
                      : (value) => setState(() => _accepted = value ?? false),
                  controlAffinity: ListTileControlAffinity.leading,
                  activeColor: colors.primary,
                  checkColor: colors.onPrimary,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                    vertical: AppSpacing.xs,
                  ),
                  title: Text(
                    'I have checked the items and accept them',
                    style: texts.titleSmall,
                  ),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.xs),
                    child: Text(
                      'They match the description and condition agreed '
                          'in this trade.',
                      style: texts.bodySmall,
                    ),
                  ),
                ),
              ),

              const SizedBox(height: AppSpacing.xxl),
              Center(
                child: TextButton(
                  onPressed: _busy ? null : _rejectAndCancel,
                  style: TextButton.styleFrom(foregroundColor: colors.error),
                  child: const Text('Reject and cancel trade'),
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: _buildBottomBar(),
      ),
    );
  }

  /// Six boxes. A transparent text field sits on top, so tapping the boxes
  /// opens the keyboard. The box where the next character goes is highlighted.
  Widget _buildCodeEntry() {
    return Stack(
      children: [
        _slotRow(_code, filled: false, showCursor: true),
        Positioned.fill(
          child: TextField(
            controller: _codeController,
            focusNode: _codeFocus,
            enabled: !_busy,
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.done,
            autocorrect: false,
            enableSuggestions: false,
            showCursor: false,
            onSubmitted: (_) => _codeFocus.unfocus(),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
              LengthLimitingTextInputFormatter(_codeLength),
            ],
            style: const TextStyle(color: Colors.transparent),
            decoration: const InputDecoration(
              filled: false,
              isCollapsed: true,
              contentPadding: EdgeInsets.zero,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              disabledBorder: InputBorder.none,
              errorBorder: InputBorder.none,
              focusedErrorBorder: InputBorder.none,
            ),
          ),
        ),
      ],
    );
  }

  /// One row of six boxes showing [code]. [filled] gives every box the
  /// "own code" look. [showCursor] highlights the next empty box while
  /// the entry field has focus.
  Widget _slotRow(
      String code, {
        required bool filled,
        required bool showCursor,
      }) {
    final cursorAt = showCursor &&
        _codeFocus.hasFocus &&
        code.length < _codeLength
        ? code.length
        : -1;

    return Row(
      children: [
        for (var i = 0; i < _codeLength; i++) ...[
          if (i > 0) const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: _Slot(
              char: i < code.length ? code[i] : '',
              filled: filled || i < code.length,
              highlighted: i == cursorAt,
            ),
          ),
        ],
      ],
    );
  }

  /// The button is enabled only when the code is complete and the items are
  /// accepted. Until then, a short hint says what is missing.
  Widget _buildBottomBar() {
    final colors = context.colors;
    final texts = context.texts;
    final ready = _canComplete;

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
              if (!ready && !_busy) ...[
                Text(
                  _hint,
                  textAlign: TextAlign.center,
                  style: texts.bodySmall,
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
              ElevatedButton(
                onPressed: ready ? _completeTrade : null,
                child: _busy
                    ? SizedBox(
                  height: 22,
                  width: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: colors.onSecondary,
                  ),
                )
                    : const Text('Complete trade'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Widgets
// -----------------------------------------------------------------------------

/// One character box. A filled box uses the primary tint, and a highlighted
/// box has a stronger border, which marks where the next character goes.
class _Slot extends StatelessWidget {
  const _Slot({
    required this.char,
    required this.filled,
    required this.highlighted,
  });

  final String char;
  final bool filled;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      height: 56,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: filled ? colors.primaryContainer : colors.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(
          color: highlighted ? colors.primary : colors.outlineVariant,
          width: highlighted ? 2 : 1,
        ),
      ),
      child: Text(
        char.toUpperCase(),
        style: texts.titleLarge?.copyWith(
          color: filled ? colors.primary : colors.onSurface,
        ),
      ),
    );
  }
}

/// The items I am receiving, who gives them, and a photo of the first one.
class _ReceivingCard extends StatelessWidget {
  const _ReceivingCard({
    required this.titles,
    required this.fromName,
    required this.photoUrl,
  });

  final List<String> titles;
  final String fromName;
  final String? photoUrl;

  @override
  Widget build(BuildContext context) {
    final texts = context.texts;

    return AppCard(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionLabel('Receiving'),
                const SizedBox(height: AppSpacing.xs),
                Text(
                  titles.join(' + '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: texts.titleMedium,
                ),
                const SizedBox(height: 2),
                Text('from $fromName', style: texts.bodySmall),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          SizedBox(
            width: 56,
            height: 56,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: ItemPhoto(url: photoUrl, iconSize: 22),
            ),
          ),
        ],
      ),
    );
  }
}