import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../controllers/profile_form_controller.dart';
import '../models/user_profile.dart';
import '../services/account_service.dart';
import '../services/profile_service.dart';
import '../theme/theme.dart';
import '../widgets/app_hero.dart';
import '../widgets/common/common.dart';
import '../widgets/profile/account_section.dart';
import '../widgets/profile/profile_widgets.dart';
import '../controllers/profile_avatar_controller.dart';
import '../services/auth_service.dart';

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
    showAppMessage(context, text);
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
        setState(() =>
        _loadError = 'Could not load your profile. Please try again.');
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
      ProfileAvatarController.instance.refresh();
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
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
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
      ProfileAvatarController.instance.refresh();
    } catch (_) {
      _showMessage('Could not upload your photo. Please try again.');
    } finally {
      if (mounted) setState(() => _uploadingAvatar = false);
    }
  }

  // ---------------------------------------------------------------------------
  // Unsaved changes, account
  // ---------------------------------------------------------------------------

  Future<bool> _confirmDiscard() => showConfirmDialog(
    context,
    title: 'Discard changes?',
    message: 'You have unsaved changes.',
    confirmLabel: 'Discard',
    destructive: true,
  );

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
      final outcome = await _account.logOut();
      if (!mounted) return;
      _leaveToRoot(
        outcome == SignOutOutcome.everywhere
            ? 'You have been logged out on all devices.'
            : 'Logged out on this device. Log out again when online '
            'to end your other sessions.',
      );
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
      child: OmniScaffold(
        appBar: const OmniAppBar(title: Text('Edit profile')),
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
      return ErrorState(message: error, onRetry: _load);
    }

    final profile = _profile;
    if (profile == null) return const SizedBox.shrink();

    return SingleChildScrollView(
      padding: const EdgeInsets.only(top: kHeaderCurveDepth),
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
          style: context.texts.headlineMedium,
        ),
        const SizedBox(height: AppSpacing.sm),
        RatingChip(rating: profile.rating, decimals: 2),
        const SizedBox(height: AppSpacing.md),
        Text(
          'Tap the photo to change it',
          textAlign: TextAlign.center,
          style: context.texts.bodyMedium?.copyWith(
            color: context.semantic.onMedia.withValues(alpha: 0.85),
          ),
        ),
      ],
    );
  }
}

/// Avatar with a yellow ring and a camera badge. Shows a spinner while uploading.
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
    final colors = context.colors;

    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 116,
        height: 116,
        child: Stack(
          alignment: Alignment.center,
          children: [
            AppAvatar(name: name, url: url, radius: 52, ringed: true),
            if (uploading)
              Container(
                width: 110,
                height: 110,
                decoration: BoxDecoration(
                  color: colors.scrim.withValues(alpha: 0.4),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: context.semantic.onMedia,
                  ),
                ),
              ),
            Positioned(
              right: 4,
              bottom: 4,
              child: Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: colors.secondary,
                  shape: BoxShape.circle,
                  border: Border.all(color: colors.surface, width: 2.5),
                ),
                child: Icon(
                  Icons.camera_alt_rounded,
                  size: 16,
                  color: colors.onSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}