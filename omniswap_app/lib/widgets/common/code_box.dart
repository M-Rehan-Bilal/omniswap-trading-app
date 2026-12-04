import 'package:flutter/material.dart';

import '../../theme/theme.dart';

/// One character of a trade code. Used both for the code you show and
/// the code you type in.
class CodeBox extends StatelessWidget {
  const CodeBox({
    super.key,
    required this.char,
    this.width = 44,
    this.height = 52,
  });

  final String char;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return Container(
      width: width,
      height: height,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Text(
        char.toUpperCase(),
        style: context.texts.titleLarge?.copyWith(color: colors.primary),
      ),
    );
  }
}