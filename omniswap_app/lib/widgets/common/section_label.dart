import 'package:flutter/material.dart';

import '../../theme/theme.dart';

/// Small uppercase heading above a group of content.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(text.toUpperCase(), style: context.texts.labelSmall);
  }
}

/// Heading above a form input.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(text, style: context.texts.titleSmall);
  }
}