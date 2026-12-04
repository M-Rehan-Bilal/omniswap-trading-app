import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../controllers/profile_form_controller.dart';
import '../models/user_profile.dart';
import '../services/profile_service.dart';
import '../theme/app_theme.dart';
import '../widgets/app_hero.dart';
import '../widgets/profile/profile_widgets.dart';
import '../services/account_service.dart';
import '../widgets/profile/account_section.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({super.key, this.service});

  /// Optional, so tests can inject a fake service.
  final ProfileService? service;

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _picker = ImagePicker();
  final _form = ProfileFormController();
  late final ProfileService _service;

  final _account = AccountService();
  bool _loggingOut = false;

  /// Set when the screen is closing because the user logged out or deleted
  /// the account. Stops the unsaved-changes prompt from appearing.
  bool _leaving = false;

  UserProfile? _profile;
  bool _loading = true;
  bool _saving = false;
  bool _uploadingAvatar = false;
  bool _avatarChanged = false;
  bool _submitted = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? ProfileService();
    _load();
  }

  @override
  void dispose() {
    _form.dispose();
    super.dispose();
  }

  bool get _isDirty {
    final profile = _profile;
    return profile != null && _form.differsFrom(profile);
  }

  void _showMessage(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  // ---------------------------------------------------------------------------
  // Data
  // ---------------------------------------------------------------------------

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final profile = await _service.fetchMyProfile();
      if (!mounted) return;
      _form.loadFromProfile(profile);
      setState(() => _profile = profile);
    } catch (_) {
      if (mounted) {
        setState(() => _loadError = 'Could not load your profile. Please try again.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    if (_saving) return;

    setState(() => _submitted = true);
    final valid = _formKey.currentState?.validate() ?? false;
    final values = _form.values;
    if (!valid || values == null) return;

    setState(() => _saving = true);
    try {
      final updated = await _service.updateMyProfile(
        displayName: values.displayName,
        whatsappNumber: values.whatsappNumber,
        country: values.country,
        city: values.city,
        area: values.area,
      );
      if (!mounted) return;
      Navigator.of(context).pop(updated);
    } on PostgrestException catch (e) {
      // 23505 = unique_violation: this WhatsApp number belongs to another account.
      _showMessage(e.code == '23505'
          ? 'This WhatsApp number is already used by another account.'
          : 'Could not save your profile. Please try again.');
    } catch (_) {
      _showMessage('Could not save your profile. Please try again.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ---------------------------------------------------------------------------
  // Avatar
  // ---------------------------------------------------------------------------

  Future<void> _changeAvatar() async {
    if (_uploadingAvatar || _saving) return;

    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.card)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(Icons.photo_camera_rounded,
                  color: sheetContext.colors.primary),
              title: const Text('Take photo'),
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.camera),
            ),
            ListTile(
              leading: Icon(Icons.photo_library_rounded,
                  color: sheetContext.colors.primary),
              title: const Text('Choose from gallery'),
              onTap: () => Navigator.of(sheetContext).pop(ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;

    try {
      final picked = await _picker.pickImage(
        source: source,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 85,
      );
      if (picked == null) return;
      await _uploadAvatar(await picked.readAsBytes());
    } catch (_) {
      _showMessage('Could not get that photo. Please try again.');
    }
  }

  Future<void> _uploadAvatar(Uint8List bytes) async {
    setState(() => _uploadingAvatar = true);
    try {
      final updated = await _service.uploadAvatar(bytes);
      if (!mounted) return;
      setState(() {
        _profile = updated;
        _avatarChanged = true;
      });
    } catch (_) {
      _showMessage('Could not upload your photo. Please try again.');
    } finally {
      if (mounted) setState(() => _uploadingAvatar = false);
    }
  }

  // ---------------------------------------------------------------------------
  // Unsaved changes
  // ---------------------------------------------------------------------------

  Future<bool> _confirmDiscard() async {
    final discard = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Discard changes?'),
        content: const Text('You have unsaved changes.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep editing'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(foregroundColor: dialogContext.colors.error),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    return discard ?? false;
  }

  // ---------------------------------------------------------------------------
  // Account
  // ---------------------------------------------------------------------------

  /// Goes back to the first screen. Once the session ends, AuthGate shows
  /// the welcome screen there.
  void _leaveToRoot(String message) {
    _leaving = true;
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).popUntil((route) => route.isFirst);
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _logOut() async {
    if (_loggingOut) return;

    final confirmed = await showLogOutSheet(
      context,
      hasUnsavedChanges: _isDirty,
    );
    if (confirmed != true || !mounted) return;

    setState(() => _loggingOut = true);
    try {
      await _account.logOut();
      if (mounted) _leaveToRoot('You have been logged out.');
    } catch (_) {
      _showMessage('Could not log out. Please try again.');
    } finally {
      if (mounted) setState(() => _loggingOut = false);
    }
  }

  Future<void> _openDelete() async {
    final deleted = await showDeleteAccountSheet(context, _account);
    if (deleted == true && mounted) {
      _leaveToRoot('Your account has been deleted.');
    }
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _leaving) return;
        if (_isDirty) {
          final discard = await _confirmDiscard();
          if (!discard || !mounted) return;
        }
        if (!mounted) return;
        Navigator.of(context).pop(_avatarChanged ? _profile : null);
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Edit profile')),
        body: _buildBody(),
        bottomNavigationBar: _profile == null || _loading
            ? null
            : ListenableBuilder(
          listenable: _form,
          builder: (context, _) => ProfileSubmitBar(
            label: 'Save changes',
            busy: _saving || _uploadingAvatar,
            onPressed: _isDirty ? _save : null,
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    final error = _loadError;
    if (error != null) {
      return _LoadError(message: error, onRetry: _load);
    }

    final profile = _profile;
    if (profile == null) return const SizedBox.shrink();

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppHero(
            safeTop: false,
            child: _HeroContent(
              profile: profile,
              uploading: _uploadingAvatar,
              onAvatarTap: _changeAvatar,
            ),
          ),
          Form(
            key: _formKey,
            autovalidateMode: _submitted
                ? AutovalidateMode.onUserInteraction
                : AutovalidateMode.disabled,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: ProfileFormFields(
                controller: _form,
                enabled: !_saving,
                email: profile.email,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              0,
              AppSpacing.lg,
              AppSpacing.xxl,
            ),
            child: AccountSection(
              busy: _loggingOut,
              onLogOut: _logOut,
              onDelete: _openDelete,
            ),
          ),
        ],
      ),
    );
  }
}

/// Blue header with the avatar, name and rating.
class _HeroContent extends StatelessWidget {
  const _HeroContent({
    required this.profile,
    required this.uploading,
    required this.onAvatarTap,
  });

  final UserProfile profile;
  final bool uploading;
  final VoidCallback onAvatarTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _AvatarPicker(
          url: profile.avatarUrl,
          name: profile.displayName,
          uploading: uploading,
          onTap: onAvatarTap,
        ),
        const SizedBox(height: AppSpacing.lg),
        Text(
          profile.displayName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: context.texts.heroTitle,
        ),
        const SizedBox(height: AppSpacing.sm),
        RatingChip(rating: profile.rating),
        const SizedBox(height: AppSpacing.md),
        Text('Tap the photo to change it', style: context.texts.heroSubtitle),
      ],
    );
  }
}

/// Circular avatar with an accent ring and a camera badge.
class _AvatarPicker extends StatelessWidget {
  const _AvatarPicker({
    required this.url,
    required this.name,
    required this.uploading,
    required this.onTap,
  });

  final String? url;
  final String name;
  final bool uploading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final initial = name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();

    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 116,
        height: 116,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                color: context.colors.secondary,
                shape: BoxShape.circle,
              ),
              child: CircleAvatar(
                radius: 52,
                backgroundColor: context.colors.primaryContainer,
                backgroundImage: url == null ? null : NetworkImage(url!),
                child: url == null
                    ? Text(
                  initial,
                  style: context.texts.heroTitle.copyWith(
                    fontSize: 36,
                    color: context.colors.primary,
                  ),
                )
                    : null,
              ),
            ),
            if (uploading)
              Container(
                width: 110,
                height: 110,
                decoration: BoxDecoration(
                  color: context.colors.scrim.withValues(alpha: 0.4),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: context.colors.onPrimary,
                  ),
                ),
              ),
            Positioned(
              right: 4,
              bottom: 4,
              child: Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: context.colors.secondary,
                  shape: BoxShape.circle,
                  border: Border.all(color: context.colors.surface, width: 2.5),
                ),
                child: Icon(
                  Icons.camera_alt_rounded,
                  size: 16,
                  color: context.colors.onSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off_rounded, size: 48, color: context.colors.primary),
            const SizedBox(height: AppSpacing.md),
            Text(message, textAlign: TextAlign.center, style: context.texts.caption),
            const SizedBox(height: AppSpacing.lg),
            FilledButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}