import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/countries.dart';
import '../theme/theme.dart';
import 'common/common.dart';

/// "+923001234567" becomes "+92 300 1234567". Other known countries are
/// grouped in threes after the country code. Unknown codes are returned as-is.
String formatPhone(String number) {
  final pk = RegExp(r'^\+92(\d{3})(\d{7})$').firstMatch(number);
  if (pk != null) return '+92 ${pk[1]} ${pk[2]}';

  for (final country in kCountries) {
    final prefix = '+${country.dialCode}';
    if (!number.startsWith(prefix)) continue;

    final national = number.substring(prefix.length);
    final groups = <String>[];
    for (var i = 0; i < national.length; i += 3) {
      final end = i + 3 > national.length ? national.length : i + 3;
      groups.add(national.substring(i, end));
    }
    return '$prefix ${groups.join(' ')}';
  }
  return number;
}

/// The copyable number, then Call and WhatsApp buttons.
/// [whatsappMessage] is optional text pre-filled in the WhatsApp chat.
class ContactSection extends StatelessWidget {
  const ContactSection({
    super.key,
    required this.number,
    this.whatsappMessage,
  });

  final String number;
  final String? whatsappMessage;

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: number));
    await HapticFeedback.lightImpact();
    if (context.mounted) showAppMessage(context, 'Phone number copied');
  }

  Future<void> _open(BuildContext context, Uri uri, String failText) async {
    try {
      final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && context.mounted) showAppMessage(context, failText);
    } catch (_) {
      if (context.mounted) showAppMessage(context, failText);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final texts = context.texts;
    final digits = number.replaceAll(RegExp(r'\D'), '');
    final message = whatsappMessage;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: colors.primaryContainer,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            onTap: () => _copy(context),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.xs,
                AppSpacing.md,
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: colors.primary,
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                    child: Icon(Icons.phone_rounded,
                        size: 20, color: colors.onPrimary),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          formatPhone(number),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: texts.titleMedium,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'WhatsApp number · Tap to copy',
                          style: texts.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Copy number',
                    onPressed: () => _copy(context),
                    icon: Icon(Icons.copy_rounded, color: colors.primary),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _open(
                  context,
                  Uri(scheme: 'tel', path: number),
                  'Could not open the dialer.',
                ),
                icon: const Icon(Icons.call_rounded, size: 18),
                label: const Text('Call'),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              flex: 2,
              child: ElevatedButton.icon(
                onPressed: () => _open(
                  context,
                  Uri.https(
                    'wa.me',
                    '/$digits',
                    message == null ? null : {'text': message},
                  ),
                  'Could not open WhatsApp.',
                ),
                icon: const Icon(Icons.chat_rounded, size: 18),
                label: const Text('WhatsApp'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}