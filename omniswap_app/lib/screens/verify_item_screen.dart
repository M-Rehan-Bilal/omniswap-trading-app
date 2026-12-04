import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/trade_action_service.dart';
import '../theme/theme.dart';
import '../widgets/common/common.dart';

/// Reasons for cancelling a trade. The keys match the cancel_reason enum in the database.
const Map<String, String> _cancelReasons = {
  'changed_mind': 'Changed my mind',
  'item_unavailable': 'Item not available',
  'no_show': 'Other person did not show up',
  'verification_failed': 'Code or item did not match',
  'other': 'Other',
};

/// Where I check the items I receive and enter the other person's code.
class VerifyItemScreen extends StatefulWidget {
  const VerifyItemScreen({
    super.key,
    required this.tradeId,
    required this.itemTitles,
    required this.itemPhotoUrl,
    required this.fromName,
  });

  final String tradeId;

  /// The items I am receiving.
  final List<String> itemTitles;
  final String? itemPhotoUrl;

  /// The person who gives me the items.
  final String fromName;

  @override
  State<VerifyItemScreen> createState() => _VerifyItemScreenState();
}

class _VerifyItemScreenState extends State<VerifyItemScreen> {
  final TradeActionService _service = TradeActionService();
  final TextEditingController _codeController = TextEditingController();

  bool _matchesDescription = false;
  bool _matchesCondition = false;
  bool _busy = false;

  String get _code => _codeController.text.toUpperCase();

  bool get _canComplete =>
      !_busy && _code.length == 6 && _matchesDescription && _matchesCondition;

  @override
  void initState() {
    super.initState();
    // Rebuild on every keystroke so the boxes and the button stay in sync.
    _codeController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  void _showMessage(String text) {
    if (!mounted) return;
    showAppMessage(context, text);
  }

  /// Sends the code to the database. The database checks it against the other
  /// person's code, and completes the trade when both sides have verified.
  Future<void> _completeTrade() async {
    if (!_canComplete) return;
    setState(() => _busy = true);

    final navigator = Navigator.of(context);
    try {
      await _service.verifyReceipt(tradeId: widget.tradeId, code: _code);
      navigator.pop(true); // Trade screen reloads
    } on TradeActionException catch (e) {
      _showMessage(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Asks for a reason, then cancels the trade. The reason is required.
  Future<void> _rejectAndCancel() async {
    if (_busy) return;

    final reason = await _pickCancelReason();
    if (reason == null || !mounted) return;

    setState(() => _busy = true);
    final navigator = Navigator.of(context);
    try {
      await _service.cancelTrade(tradeId: widget.tradeId, reason: reason);
      navigator.pop(true); // Trade screen reloads
    } on TradeActionException catch (e) {
      _showMessage(e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Shows the reason list. Returns the chosen key, or null if the user backs out.
  Future<String?> _pickCancelReason() {
    String? reason;

    return showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (innerContext, setDialogState) {
          final colors = innerContext.colors;

          return AlertDialog(
            title: const Text('Cancel this trade?'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Choose a reason. It is required.',
                  style: innerContext.texts.bodyMedium,
                ),
                const SizedBox(height: AppSpacing.sm),
                for (final entry in _cancelReasons.entries)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(entry.value),
                    trailing: reason == entry.key
                        ? Icon(Icons.check_circle, color: colors.primary)
                        : Icon(Icons.circle_outlined, color: colors.outline),
                    onTap: () => setDialogState(() => reason = entry.key),
                  ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Keep trade'),
              ),
              TextButton(
                onPressed: reason == null
                    ? null
                    : () => Navigator.pop(dialogContext, reason),
                style: TextButton.styleFrom(foregroundColor: colors.error),
                child: const Text('Cancel trade'),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Scaffold(
      appBar: AppBar(title: const Text('Verify item')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          _ReceivingCard(
            titles: widget.itemTitles,
            fromName: widget.fromName,
            photoUrl: widget.itemPhotoUrl,
          ),
          const SizedBox(height: AppSpacing.xl),
          FieldLabel("${widget.fromName}'s trade code"),
          const SizedBox(height: AppSpacing.md),
          _buildCodeInput(),
          const SizedBox(height: AppSpacing.xl),
          const SectionLabel('Check what you received'),
          const SizedBox(height: AppSpacing.sm),
          AppCard(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
            child: Column(
              children: [
                CheckboxListTile(
                  value: _matchesDescription,
                  onChanged: _busy
                      ? null
                      : (value) =>
                      setState(() => _matchesDescription = value ?? false),
                  title: const Text('Matches the description'),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                ),
                const Divider(height: 1),
                CheckboxListTile(
                  value: _matchesCondition,
                  onChanged: _busy
                      ? null
                      : (value) =>
                      setState(() => _matchesCondition = value ?? false),
                  title: const Text('Matches the condition'),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          Center(
            child: TextButton(
              onPressed: _busy ? null : _rejectAndCancel,
              style: TextButton.styleFrom(foregroundColor: colors.error),
              child: const Text('Reject and cancel trade'),
            ),
          ),
          Center(
            child: Text(
              'A reason is required',
              style: context.texts.bodySmall,
            ),
          ),
        ],
      ),
      bottomNavigationBar: _buildCompleteBar(),
    );
  }

  /// Six boxes that show the typed code. One transparent text field sits on
  /// top, so tapping the boxes opens the keyboard.
  Widget _buildCodeInput() {
    final code = _code;

    return Stack(
      children: [
        IgnorePointer(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (var i = 0; i < 6; i++)
                CodeBox(char: i < code.length ? code[i] : ''),
            ],
          ),
        ),
        Positioned.fill(
          child: TextField(
            controller: _codeController,
            enabled: !_busy,
            textCapitalization: TextCapitalization.characters,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
              LengthLimitingTextInputFormatter(6),
            ],
            // Hide the typed text and caret, because the boxes show the code.
            style: const TextStyle(color: Colors.transparent),
            cursorColor: Colors.transparent,
            // The theme fills inputs white. Turn that off and remove the
            // borders, so the code boxes underneath stay visible.
            decoration: const InputDecoration(
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              disabledBorder: InputBorder.none,
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ),
      ],
    );
  }

  /// The pinned "Complete trade" button, with a hint until it can be used.
  Widget _buildCompleteBar() {
    final colors = context.colors;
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
                  'Enter the code and tick both checks to continue.',
                  textAlign: TextAlign.center,
                  style: context.texts.bodySmall,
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