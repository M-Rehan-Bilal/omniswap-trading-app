import 'package:flutter/material.dart';

import '../../services/account_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import 'profile_widgets.dart';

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
    return ProfileSectionCard(
      icon: Icons.manage_accounts_rounded,
      title: 'Account',
      children: [
        _AccountTile(
          icon: Icons.logout_rounded,
          title: 'Log out',
          subtitle: 'Sign out on this device',
          enabled: !busy,
          onTap: onLogOut,
        ),
        _AccountTile(
          icon: Icons.delete_forever_rounded,
          title: 'Delete account',
          subtitle: 'Permanently remove your account and data',
          danger: true,
          enabled: !busy,
          onTap: onDelete,
        ),
      ],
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
    final accent = danger ? AppColors.error : context.colors.primary;
    final tint = danger
        ? AppColors.error.withOpacity(0.1)
        : context.colors.primaryContainer;

    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Material(
        color: danger
            ? AppColors.error.withOpacity(0.04)
            : AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(AppRadius.field),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.field),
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
                    borderRadius: BorderRadius.circular(AppRadius.field),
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
                        style: context.texts.bodyStrong.copyWith(
                          color: danger ? AppColors.error : AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: context.texts.caption.copyWith(fontSize: 13),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: accent.withOpacity(0.7),
                ),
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
    backgroundColor: context.colors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.card)),
    ),
    builder: (_) => _ConfirmSheet(
      icon: Icons.logout_rounded,
      title: 'Log out of OmniSwap?',
      message: hasUnsavedChanges
          ? 'You have unsaved changes. They will be lost.'
          : 'You can sign back in anytime with Google.',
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
    final accent = danger ? AppColors.error : context.colors.primary;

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
            _SheetIcon(icon: icon, color: accent),
            const SizedBox(height: AppSpacing.md),
            Text(
              title,
              textAlign: TextAlign.center,
              style: context.texts.pageTitle.copyWith(fontSize: 20),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              message,
              textAlign: TextAlign.center,
              style: context.texts.caption,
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
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: accent,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadius.button),
                      ),
                    ),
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
    backgroundColor: context.colors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.card)),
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
      setState(() => _loadError = 'Could not check your account. Please try again.');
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
        setState(() => _error = 'Could not delete your account. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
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
            _SheetIcon(
              icon: Icons.delete_forever_rounded,
              color: AppColors.error,
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              'Delete your account?',
              textAlign: TextAlign.center,
              style: context.texts.pageTitle.copyWith(fontSize: 20),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'This cannot be undone.',
              textAlign: TextAlign.center,
              style: context.texts.caption,
            ),
            const SizedBox(height: AppSpacing.lg),
            _buildBody(summary, blocked),
            if (showConfirm) ...[
              const SizedBox(height: AppSpacing.lg),
              Text(
                'Type $_keyword to confirm',
                style: context.texts.bodyStrong,
              ),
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
                      ? const Icon(Icons.check_circle_rounded,
                      color: AppColors.success)
                      : null,
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: AppSpacing.md),
              _Notice(
                icon: Icons.error_outline_rounded,
                text: _error!,
                color: AppColors.error,
              ),
            ],
            const SizedBox(height: AppSpacing.xl),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _deleting ? null : () => Navigator.pop(context, false),
                    child: Text(blocked ? 'Go back' : 'Cancel'),
                  ),
                ),
                if (!blocked) ...[
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.error,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor:
                        AppColors.error.withOpacity(0.3),
                        minimumSize: const Size.fromHeight(52),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(AppRadius.button),
                        ),
                      ),
                      onPressed: _canDelete ? _delete : null,
                      child: _deleting
                          ? const SizedBox(
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white,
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
            color: AppColors.error,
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
        color: AppColors.error,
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
              'Items in past trades stay in the other person\'s history.',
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
        color: AppColors.surfaceMuted,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Column(children: impacts),
    );
  }

  static String _plural(int n, String word) =>
      '$n $word${n == 1 ? '' : 's'}';
}

class _SheetIcon extends StatelessWidget {
  const _SheetIcon({required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        width: 64,
        height: 64,
        decoration: BoxDecoration(
          color: color.withOpacity(0.1),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, size: 30, color: color),
      ),
    );
  }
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
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 14,
                height: 1.35,
                color: AppColors.ink,
              ),
            ),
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
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(AppRadius.field),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 13,
                height: 1.35,
                color: AppColors.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}