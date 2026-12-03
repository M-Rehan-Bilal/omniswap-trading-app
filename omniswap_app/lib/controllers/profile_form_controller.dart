import 'package:flutter/material.dart';

import '../data/countries.dart';
import '../models/user_profile.dart';

/// Cleaned, validated values, ready to save.
class ProfileFormValues {
  const ProfileFormValues({
    required this.displayName,
    required this.whatsappNumber,
    required this.country,
    required this.city,
    required this.area,
  });

  final String displayName;

  /// International format, e.g. +923001234567.
  final String whatsappNumber;
  final String country;
  final String city;
  final String area;
}

/// Holds the state of the profile form. Country and city are plain values
/// owned by this controller, so the dropdowns, the phone prefix and the
/// validators always read the same source.
class ProfileFormController extends ChangeNotifier {
  ProfileFormController() {
    displayNameController.addListener(() => notifyListeners());
    whatsappController.addListener(() => notifyListeners());
    areaController.addListener(() => notifyListeners());
  }

  final TextEditingController displayNameController = TextEditingController();
  final TextEditingController whatsappController = TextEditingController();
  final TextEditingController areaController = TextEditingController();

  CountryInfo? _country;
  String? _city;

  CountryInfo? get country => _country;
  String? get city => _city;

  /// Picks a country. The city is cleared, because it belongs to the old country.
  void setCountry(CountryInfo? value) {
    _country = value;
    _city = null;
    notifyListeners();
  }

  void setCity(String? value) {
    _city = value;
    notifyListeners();
  }

  /// Fills the form from a saved profile.
  void loadFromProfile(UserProfile profile) {
    final match = findCountry(profile.country);
    _country = match;
    _city = citiesOf(match).contains(profile.city) ? profile.city : null;
    displayNameController.text = profile.displayName;
    areaController.text = profile.area;
    whatsappController.text = _nationalNumber(profile.whatsappNumber, match);
    notifyListeners();
  }

  static CountryInfo? findCountry(String name) {
    for (final c in kCountries) {
      if (c.name == name) return c;
    }
    return null;
  }

  static List<String> citiesOf(CountryInfo? country) =>
      country?.cities ?? const <String>[];

  // ---------------------------------------------------------------------------
  // Validators. Each returns an error message, or null when the field is valid.
  // ---------------------------------------------------------------------------

  String? validateDisplayName() {
    final value = displayNameController.text.trim();
    if (value.isEmpty) return 'Enter your display name';
    if (value.length < 2) return 'Use at least 2 characters';
    return null;
  }

  String? validateCountry() {
    return _country == null ? 'Select your country' : null;
  }

  String? validateCity() {
    if (_country == null) return 'Select a country first';
    return _city == null ? 'Select your city' : null;
  }

  String? validateArea() {
    return areaController.text.trim().isEmpty ? 'Enter your area' : null;
  }

  String? validateWhatsapp() {
    final c = _country;
    if (c == null) return 'Select a country first';
    if (whatsappController.text.trim().isEmpty) {
      return 'Enter your WhatsApp number';
    }
    if (c.normalizePhone(whatsappController.text) == null) {
      return c.phoneError;
    }
    return null;
  }

  /// The cleaned values, or null if anything is missing or invalid.
  ProfileFormValues? get values {
    final c = _country;
    final city = _city;
    if (c == null || city == null) return null;

    final whatsapp = c.normalizePhone(whatsappController.text);
    final name = displayNameController.text.trim();
    final area = areaController.text.trim();
    if (whatsapp == null || name.isEmpty || area.isEmpty) return null;

    return ProfileFormValues(
      displayName: name,
      whatsappNumber: whatsapp,
      country: c.name,
      city: city,
      area: area,
    );
  }

  /// True if the form differs from the saved profile. Used by Edit profile.
  bool differsFrom(UserProfile profile) {
    final whatsapp = _country?.normalizePhone(whatsappController.text) ??
        whatsappController.text.trim();
    return displayNameController.text.trim() != profile.displayName ||
        _country?.name != profile.country ||
        _city != profile.city ||
        areaController.text.trim() != profile.area ||
        whatsapp != profile.whatsappNumber;
  }

  /// Removes the country code, so the field shows only the local number.
  static String _nationalNumber(String international, CountryInfo? country) {
    if (country == null) return international;
    final prefix = '+${country.dialCode}';
    return international.startsWith(prefix)
        ? international.substring(prefix.length)
        : international;
  }

  @override
  void dispose() {
    displayNameController.dispose();
    whatsappController.dispose();
    areaController.dispose();
    super.dispose();
  }
}