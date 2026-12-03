import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../controllers/profile_form_controller.dart';
import '../../data/countries.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';

/// White card with a titled section. Every section of the profile form uses it.
class ProfileSectionCard extends StatelessWidget {
  const ProfileSectionCard({
    super.key,
    required this.icon,
    required this.title,
    required this.children,
  });

  final IconData icon;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: context.colors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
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
                  borderRadius: BorderRadius.circular(AppRadius.field),
                ),
                child: Icon(icon, size: 18, color: context.colors.primary),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(title, style: context.texts.sectionTitle),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(height: AppSpacing.md),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// The three sections shared by Complete profile and Edit profile:
/// Personal, Location and WhatsApp.
class ProfileFormFields extends StatelessWidget {
  const ProfileFormFields({
    super.key,
    required this.controller,
    required this.enabled,
    this.email,
  });

  final ProfileFormController controller;
  final bool enabled;

  /// Shown as a read-only field when set (Edit profile). Null on the setup
  /// screen, where the Google account is shown above the form instead.
  final String? email;

  @override
  Widget build(BuildContext context) {
    // Rebuilds when the form changes, so the city list follows the country.
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final country = controller.country;
        final primary = context.colors.primary;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ProfileSectionCard(
              icon: Icons.person_rounded,
              title: 'Personal',
              children: [
                TextFormField(
                  controller: controller.displayNameController,
                  enabled: enabled,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  maxLength: 60,
                  validator: (_) => controller.validateDisplayName(),
                  decoration: InputDecoration(
                    labelText: 'Display name',
                    hintText: 'How other traders see you',
                    prefixIcon: Icon(Icons.badge_outlined, color: primary),
                  ),
                ),
                if (email != null)
                  ProfileReadOnlyField(
                    label: 'Email',
                    value: email!,
                    icon: Icons.mail_outline_rounded,
                    helper: 'Managed by your Google account',
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            ProfileSectionCard(
              icon: Icons.place_rounded,
              title: 'Location',
              children: [
                DropdownButtonFormField<CountryInfo>(
                  value: controller.country,
                  isExpanded: true,
                  hint: const Text('Select your country'),
                  decoration: InputDecoration(
                    labelText: 'Country',
                    prefixIcon: Icon(Icons.public_rounded, color: primary),
                  ),
                  items: [
                    for (final c in kCountries)
                      DropdownMenuItem<CountryInfo>(
                        value: c,
                        child: Text('${c.flag}  ${c.name}'),
                      ),
                  ],
                  onChanged: enabled ? controller.setCountry : null,
                  validator: (_) => controller.validateCountry(),
                ),
                DropdownButtonFormField<String>(
                  value: controller.city,
                  isExpanded: true,
                  hint: Text(
                    country == null ? 'Select a country first' : 'Select your city',
                  ),
                  decoration: InputDecoration(
                    labelText: 'City',
                    prefixIcon: Icon(Icons.location_city_rounded, color: primary),
                  ),
                  items: [
                    for (final city in ProfileFormController.citiesOf(country))
                      DropdownMenuItem<String>(value: city, child: Text(city)),
                  ],
                  onChanged: enabled && country != null ? controller.setCity : null,
                  validator: (_) => controller.validateCity(),
                ),
                TextFormField(
                  controller: controller.areaController,
                  enabled: enabled,
                  maxLength: 100,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  validator: (_) => controller.validateArea(),
                  decoration: InputDecoration(
                    labelText: 'Area',
                    hintText: 'e.g. DHA Phase 5, Gulberg',
                    helperText: 'Neighbourhood or district',
                    prefixIcon: Icon(Icons.map_outlined, color: primary),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            ProfileSectionCard(
              icon: Icons.chat_rounded,
              title: 'WhatsApp',
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CountryCodeChip(country: country),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: TextFormField(
                        controller: controller.whatsappController,
                        enabled: enabled && country != null,
                        keyboardType: TextInputType.phone,
                        textInputAction: TextInputAction.done,
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'[0-9 ]')),
                          LengthLimitingTextInputFormatter(15),
                        ],
                        validator: (_) => controller.validateWhatsapp(),
                        decoration: InputDecoration(
                          labelText: 'Number',
                          hintText: country?.phoneHint ?? 'Select a country first',
                          helperText: 'Traders contact you here',
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// Always-visible country code, to the left of the phone field.
/// It is a separate widget, so it never depends on the field's label or value.
class CountryCodeChip extends StatelessWidget {
  const CountryCodeChip({super.key, required this.country});

  final CountryInfo? country;

  @override
  Widget build(BuildContext context) {
    final c = country;
    final selected = c != null;

    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: selected ? context.colors.primaryContainer : context.colors.surface,
        borderRadius: BorderRadius.circular(AppRadius.field),
        border: Border.all(
          color: selected ? context.colors.primary : context.colors.outline,
          width: selected ? 1.5 : 1,
        ),
      ),
      child: Text(
        selected ? '${c.flag}  +${c.dialCode}' : '+ --',
        style: selected
            ? context.texts.dialCode
            : context.texts.bodyStrong.copyWith(color: context.colors.onSurfaceVariant),
      ),
    );
  }
}

/// A value that cannot be changed here, such as the Google email.
class ProfileReadOnlyField extends StatelessWidget {
  const ProfileReadOnlyField({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.helper,
  });

  final String label;
  final String value;
  final IconData icon;
  final String? helper;

  @override
  Widget build(BuildContext context) {
    final muted = context.colors.onSurfaceVariant;

    return TextFormField(
      initialValue: value,
      readOnly: true,
      style: TextStyle(color: muted),
      decoration: InputDecoration(
        labelText: label,
        helperText: helper,
        filled: true,
        fillColor: AppColors.surfaceMuted,
        prefixIcon: Icon(icon, color: muted),
        suffixIcon: Icon(Icons.lock_outline_rounded, color: muted),
      ),
    );
  }
}

/// Bottom button for both profile screens. Pass a null [onPressed] to disable it.
class ProfileSubmitBar extends StatelessWidget {
  const ProfileSubmitBar({
    super.key,
    required this.label,
    required this.busy,
    required this.onPressed,
  });

  final String label;
  final bool busy;
  final VoidCallback? onPressed;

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
          child: ElevatedButton(
            onPressed: busy ? null : onPressed,
            child: busy
                ? SizedBox(
              height: 22,
              width: 22,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: context.colors.onPrimary,
              ),
            )
                : Text(label),
          ),
        ),
      ),
    );
  }
}

/// Small pill showing the rating, e.g. "★ 3.00".
class RatingChip extends StatelessWidget {
  const RatingChip({super.key, required this.rating});

  final double rating;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
      decoration: BoxDecoration(
        color: context.colors.secondaryContainer,
        borderRadius: BorderRadius.circular(AppRadius.chip),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.star_rounded, size: 16, color: context.colors.primary),
          const SizedBox(width: AppSpacing.xs),
          Text(
            rating.toStringAsFixed(2),
            style: context.texts.bodyStrong.copyWith(color: context.colors.primary),
          ),
        ],
      ),
    );
  }
}