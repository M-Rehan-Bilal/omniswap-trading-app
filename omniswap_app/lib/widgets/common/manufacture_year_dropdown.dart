import 'package:flutter/material.dart';

/// Stored in place of "no year". It is the first entry in the dropdown and
/// is saved to the database as null.
const int kYearNotSet = 0;

/// Earliest year that can be chosen. Matches the items.manufacture_year check.
const int kEarliestManufactureYear = 1900;

/// Manufacture year as a dropdown, newest first, starting at the current year.
/// Pass [kYearNotSet] for "not set".
class ManufactureYearDropdown extends StatelessWidget {
  const ManufactureYearDropdown({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final int value;
  final ValueChanged<int>? onChanged;

  /// Current year down to [kEarliestManufactureYear].
  static List<int> get years {
    final latest = DateTime.now().year;
    return [
      for (var year = latest; year >= kEarliestManufactureYear; year--) year,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final changed = onChanged;

    return DropdownButtonFormField<int>(
      value: value,
      isExpanded: true,
      menuMaxHeight: 320,
      decoration: const InputDecoration(
        prefixIcon: Icon(Icons.calendar_today_outlined),
      ),
      items: [
        const DropdownMenuItem<int>(
          value: kYearNotSet,
          child: Text('Not set'),
        ),
        for (final year in years)
          DropdownMenuItem<int>(value: year, child: Text('$year')),
      ],
      onChanged: changed == null
          ? null
          : (selected) => changed(selected ?? kYearNotSet),
    );
  }
}