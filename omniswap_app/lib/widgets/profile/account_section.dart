import 'package:flutter/material.dart';

import '../../services/account_service.dart';
import '../../theme/theme.dart';
import '../common/common.dart';

/// The Account card at the bottom of Edit profile: log out and delete.
class AccountSection extends StatelessWidget {
  const AccountSection({
    super.key,
    required this.busy,
    required this.onLogOut,
    required this.onDelete,
  });

  /// True while a log out is running. Both actions are disabled.
  final bool busy;
  final VoidCallback onLogOut;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        boxShadow: AppShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: context.colors.primaryContainer,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Icon(Icons.manage_accounts_rounded,
                    size: 18, color: context.colors.primary),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text('Account', style: context.texts.titleMedium),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          _AccountTile(
            icon: Icons.logout_rounded,
            title: 'Log out',
            subtitle: 'Sign out on this device',
            enabled: !busy,
            onTap: onLogOut,
          ),
          const SizedBox(height: AppSpacing.md),
          _AccountTile(
            icon: Icons.delete_forever_rounded,
            title: 'Delete account',
            subtitle: 'Permanently remove your account and data',
            danger: true,
            enabled: !busy,
            onTap: onDelete,
          ),
        ],
      ),
    );
  }
}

class _AccountTile extends StatelessWidget {
  const _AccountTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.danger = false,
    this.enabled = true,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool danger;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accent = danger ? colors.error : colors.primary;
    final tint = danger
        ? colors.error.withValues(alpha: 0.1)
        : colors.primaryContainer;

    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Material(
        color: danger
            ? colors.error.withValues(alpha: 0.04)
            : colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          onTap: enabled ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: tint,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: Icon(icon, size: 20, color: accent),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: context.texts.titleSmall?.copyWith(
                          color: danger ? colors.error : colors.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(subtitle, style: context.texts.bodySmall),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded,
                    color: accent.withValues(alpha: 0.7)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Log out sheet
// -----------------------------------------------------------------------------

/// Asks before logging out. Returns true when the user confirms.
Future<bool?> showLogOutSheet(
    BuildContext context, {
      required bool hasUnsavedChanges,
    }) {
  return showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
    ),
    builder: (_) => _ConfirmSheet(
      icon: Icons.logout_rounded,
      title: 'Log out of OmniSwap?',
      message: hasUnsavedChanges
          ? 'You have unsaved changes. They will be lost. '
          'This signs you out on all your devices.'
          : 'This signs you out on all your devices. '
          'You can sign back in anytime with Google.',
      confirmLabel: 'Log out',
      danger: false,
    ),
  );
}

class _ConfirmSheet extends StatelessWidget {
  const _ConfirmSheet({
    required this.icon,
    required this.title,
    required this.message,
    required this.confirmLabel,
    required this.danger,
  });

  final IconData icon;
  final String title;
  final String message;
  final String confirmLabel;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accent = danger ? colors.error : colors.primary;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xl,
          0,
          AppSpacing.xl,
          AppSpacing.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SheetIcon(icon: icon, color: accent),
            const SizedBox(height: AppSpacing.md),
            Text(
              title,
              textAlign: TextAlign.center,
              style: context.texts.titleLarge,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              message,
              textAlign: TextAlign.center,
              style: context.texts.bodyMedium
                  ?.copyWith(color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: AppSpacing.xl),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: ElevatedButton(
                    style: danger
                        ? ElevatedButton.styleFrom(
                      backgroundColor: colors.error,
                      foregroundColor: colors.onError,
                    )
                        : null,
                    onPressed: () => Navigator.pop(context, true),
                    child: Text(confirmLabel),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Delete account sheet
// -----------------------------------------------------------------------------

/// Shows what deleting will do, then asks the user to type DELETE.
/// Returns true once the account has been deleted.
Future<bool?> showDeleteAccountSheet(
    BuildContext context,
    AccountService service,
    ) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
    ),
    builder: (_) => _DeleteAccountSheet(service: service),
  );
}

class _DeleteAccountSheet extends StatefulWidget {
  const _DeleteAccountSheet({required this.service});

  final AccountService service;

  @override
  State<_DeleteAccountSheet> createState() => _DeleteAccountSheetState();
}

class _DeleteAccountSheetState extends State<_DeleteAccountSheet> {
  static const String _keyword = 'DELETE';

  final TextEditingController _confirmController = TextEditingController();

  AccountDeletionSummary? _summary;
  bool _loadingSummary = true;
  String? _loadError;
  bool _deleting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _confirmController.addListener(() => setState(() {}));
    _loadSummary();
  }

  @override
  void dispose() {
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _loadSummary() async {
    setState(() {
      _loadingSummary = true;
      _loadError = null;
    });
    try {
      final summary = await widget.service.fetchDeletionSummary();
      if (!mounted) return;
      setState(() => _summary = summary);
    } catch (_) {
      if (!mounted) return;
      setState(() =>
      _loadError = 'Could not check your account. Please try again.');
    } finally {
      if (mounted) setState(() => _loadingSummary = false);
    }
  }

  bool get _typedKeyword =>
      _confirmController.text.trim().toUpperCase() == _keyword;

  bool get _canDelete =>
      !_deleting && (_summary?.canDelete ?? false) && _typedKeyword;

  Future<void> _delete() async {
    if (!_canDelete) return;
    setState(() {
      _deleting = true;
      _error = null;
    });
    try {
      await widget.service.deleteAccount();
      if (mounted) Navigator.of(context).pop(true);
    } on AccountException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) {
        setState(() =>
        _error = 'Could not delete your account. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final summary = _summary;
    final blocked = summary != null && !summary.canDelete;
    final showConfirm = !_loadingSummary && _loadError == null && !blocked;

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.xl,
          0,
          AppSpacing.xl,
          AppSpacing.xl + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SheetIcon(icon: Icons.delete_forever_rounded, color: colors.error),
            const SizedBox(height: AppSpacing.md),
            Text(
              'Delete your account?',
              textAlign: TextAlign.center,
              style: context.texts.titleLarge,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'This cannot be undone.',
              textAlign: TextAlign.center,
              style: context.texts.bodyMedium
                  ?.copyWith(color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: AppSpacing.lg),
            _buildBody(summary, blocked),
            if (showConfirm) ...[
              const SizedBox(height: AppSpacing.lg),
              FieldLabel('Type $_keyword to confirm'),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                controller: _confirmController,
                enabled: !_deleting,
                textCapitalization: TextCapitalization.characters,
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _delete(),
                decoration: InputDecoration(
                  hintText: _keyword,
                  suffixIcon: _typedKeyword
                      ? Icon(Icons.check_circle_rounded,
                      color: context.semantic.success)
                      : null,
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.md),
              _Notice(
                icon: Icons.error_outline_rounded,
                text: _error!,
                color: colors.error,
              ),
            ],
            const SizedBox(height: AppSpacing.xl),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed:
                    _deleting ? null : () => Navigator.pop(context, false),
                    child: Text(blocked ? 'Go back' : 'Cancel'),
                  ),
                ),
                if (!blocked) ...[
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: colors.error,
                        foregroundColor: colors.onError,
                        disabledBackgroundColor:
                        colors.error.withValues(alpha: 0.3),
                        disabledForegroundColor: colors.onError,
                      ),
                      onPressed: _canDelete ? _delete : null,
                      child: _deleting
                          ? SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: colors.onError,
                        ),
                      )
                          : const Text('Delete account'),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(AccountDeletionSummary? summary, bool blocked) {
    if (_loadingSummary) {
      return const SizedBox(
        height: 96,
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_loadError != null) {
      return Column(
        children: [
          _Notice(
            icon: Icons.cloud_off_rounded,
            text: _loadError!,
            color: context.colors.error,
          ),
          const SizedBox(height: AppSpacing.sm),
          TextButton(onPressed: _loadSummary, child: const Text('Try again')),
        ],
      );
    }

    if (summary == null) return const SizedBox.shrink();

    if (blocked) {
      final n = summary.openTrades;
      return _Notice(
        icon: Icons.schedule_rounded,
        text: 'You have ${_plural(n, 'trade')} in progress. Complete or cancel '
            '${n == 1 ? 'it' : 'them'} first, then come back here.',
        color: context.colors.error,
      );
    }

    final impacts = <_Impact>[
      if (summary.activePosts > 0)
        _Impact(
          icon: Icons.storefront_outlined,
          text: 'Close your ${_plural(summary.activePosts, 'active post')}.',
        ),
      if (summary.pendingOffers > 0)
        _Impact(
          icon: Icons.close_rounded,
          text: 'Cancel ${_plural(summary.pendingOffers, 'pending offer')}.',
        ),
      if (summary.unpostedItems > 0)
        _Impact(
          icon: Icons.inventory_2_outlined,
          text: 'Delete ${_plural(summary.unpostedItems, 'unposted item')}. '
              "Items in past trades stay in the other person's history.",
        ),
      const _Impact(
        icon: Icons.history_rounded,
        text: 'Past trades stay visible to the other person, '
            'under "Deleted user".',
      ),
      const _Impact(
        icon: Icons.phone_disabled_rounded,
        text: 'Your Google sign-in and WhatsApp number are released.',
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: context.colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Column(children: impacts),
    );
  }

  static String _plural(int n, String word) => '$n $word${n == 1 ? '' : 's'}';
}

class _Impact extends StatelessWidget {
  const _Impact({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: context.colors.primary),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(text, style: context.texts.bodyMedium),
          ),
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({
    required this.icon,
    required this.text,
    required this.color,
  });

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(text, style: context.texts.bodyMedium),
          ),
        ],
      ),
    );
  }
}