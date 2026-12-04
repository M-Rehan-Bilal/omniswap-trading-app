import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../controllers/profile_form_controller.dart';
import '../services/auth_service.dart';
import '../services/user_service.dart';
import '../theme/app_theme.dart';
import '../widgets/profile/profile_widgets.dart';

/// Shown when the user is signed in but has no profile row yet.
/// AuthGate shows it, and calls [onSaved] after the profile is saved.
class ProfileSetupScreen extends StatefulWidget {
  const ProfileSetupScreen({super.key, required this.onSaved});

  final Future<void> Function() onSaved;

  @override
  State<ProfileSetupScreen> createState() => _ProfileSetupScreenState();
}

class _ProfileSetupScreenState extends State<ProfileSetupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _form = ProfileFormController();
  final _auth = AuthService();
  final _users = UserService();

  late final User? _user;
  bool _submitted = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _user = _auth.currentUser;
    final user = _user;
    if (user != null) {
      // Pre-fill the name from Google. The user can edit it.
      _form.displayNameController.text = UserService.suggestedDisplayName(user);
    }
  }

  @override
  void dispose() {
    _form.dispose();
    super.dispose();
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  String _errorMessage(Object error) {
    if (error is SessionExpiredException) return error.toString();
    if (error is UserException) return error.message;
    return 'Could not create your account. Please try again.';
  }

  Future<void> _submit() async {
    if (_saving) return;

    // From now on, fields validate as the user types.
    setState(() => _submitted = true);

    final valid = _formKey.currentState?.validate() ?? false;
    final values = _form.values;
    if (!valid || values == null) return;

    setState(() => _saving = true);
    try {
      await _users.saveProfile(
        displayName: values.displayName,
        whatsappNumber: values.whatsappNumber,
        country: values.country,
        city: values.city,
        area: values.area,
      );
      if (!mounted) return;
      // AuthGate sees the new profile and shows Home.
      await widget.onSaved();
    } catch (e) {
      debugPrint('Save profile error: $e');
      _showError(_errorMessage(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Signs out so the user can pick another Google account on the welcome screen.
  Future<void> _switchAccount() async {
    await _auth.signOut();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Complete your profile')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Form(
          key: _formKey,
          autovalidateMode:
          _submitted ? AutovalidateMode.onUserInteraction : AutovalidateMode.disabled,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _AccountHeader(
                user: _user,
                busy: _saving,
                onSwitch: _switchAccount,
              ),
              const SizedBox(height: AppSpacing.lg),
              ProfileFormFields(controller: _form, enabled: !_saving),
              const SizedBox(height: AppSpacing.lg),
            ],
          ),
        ),
      ),
      bottomNavigationBar: ProfileSubmitBar(
        label: 'Create account',
        busy: _saving,
        onPressed: _submit,
      ),
    );
  }
}

/// The signed-in Google account. Shown once at the top of the setup form.
class _AccountHeader extends StatelessWidget {
  const _AccountHeader({
    required this.user,
    required this.busy,
    required this.onSwitch,
  });

  final User? user;
  final bool busy;
  final VoidCallback onSwitch;

  @override
  Widget build(BuildContext context) {
    final current = user;
    final name = current == null ? '' : UserService.suggestedDisplayName(current);
    final email = current?.email ?? '';
    final photo = current == null ? null : UserService.suggestedAvatarUrl(current);
    final initial = name.isEmpty ? '?' : name[0].toUpperCase();

    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        boxShadow: AppShadows.card,
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 24,
            backgroundColor: context.colors.primaryContainer,
            backgroundImage: photo == null ? null : NetworkImage(photo),
            child: photo == null
                ? Text(
              initial,
              style: context.texts.sectionTitle.copyWith(
                color: context.colors.primary,
              ),
            )
                : null,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.texts.bodyStrong,
                ),
                Text(
                  email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.texts.caption,
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: busy ? null : onSwitch,
            child: const Text('Switch'),
          ),
        ],
      ),
    );
  }
}