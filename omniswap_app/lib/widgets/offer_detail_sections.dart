import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../data/countries.dart';
import '../models/offer_details.dart';
import '../theme/app_colors.dart';
import '../theme/omni_colors.dart';
import 'detail_widgets.dart' show ConditionChip, SectionLabel;
import 'item_photo.dart';

// -----------------------------------------------------------------------------
// Shared helpers
// -----------------------------------------------------------------------------

/// Same card look as the post page's seller card.
BoxDecoration _cardDecoration() => BoxDecoration(
  color: kOmniSurface,
  borderRadius: BorderRadius.circular(20),
  boxShadow: [
    BoxShadow(
      color: AppColors.primary.withOpacity(0.06),
      blurRadius: 16,
      offset: const Offset(0, 6),
    ),
  ],
);

String _itemCount(int n) => '$n ${n == 1 ? 'item' : 'items'}';

void _showSnack(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.primary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        content: Text(text, style: const TextStyle(color: AppColors.onPrimary)),
      ),
    );
}

Future<void> _open(
    BuildContext context,
    Uri uri,
    LaunchMode mode,
    String failText,
    ) async {
  try {
    final ok = await launchUrl(uri, mode: mode);
    if (!ok && context.mounted) _showSnack(context, failText);
  } catch (_) {
    if (context.mounted) _showSnack(context, failText);
  }
}

Future<void> _copy(BuildContext context, String number) async {
  await Clipboard.setData(ClipboardData(text: number));
  await HapticFeedback.lightImpact();
  if (context.mounted) _showSnack(context, 'Phone number copied');
}

/// "+966554490123" becomes "+966 554 490 123". Pakistani numbers use the
/// 3 + 7 grouping shown on the post page. Unknown codes are returned as-is.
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

// -----------------------------------------------------------------------------
// Contact card
// -----------------------------------------------------------------------------

/// The other person in the offer, with the same contact layout as the post
/// page: identity, then a copyable number, then Call and WhatsApp.
class OfferPersonCard extends StatelessWidget {
  const OfferPersonCard({
    super.key,
    required this.roleLabel,
    required this.name,
    required this.person,
    required this.whatsappNumber,
    required this.detailsLoading,
    required this.detailsFailed,
    required this.onRetry,
  });

  /// Small heading, e.g. "POST OWNER" or "OFFERED BY".
  final String roleLabel;

  /// Known from the offer list, so it shows before the details load.
  final String name;

  /// Null until the details load.
  final OfferPerson? person;

  /// Null when contact is not available for this offer.
  final String? whatsappNumber;

  final bool detailsLoading;
  final bool detailsFailed;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final p = person;
    final displayName = (p?.name ?? name).trim();
    final location = p?.location ?? '';
    final rating = p?.rating;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionLabel(roleLabel),
          const SizedBox(height: 14),
          Row(
            children: [
              _Avatar(name: displayName, url: p?.avatarUrl),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: kOmniInk,
                      ),
                    ),
                    if (location.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(Icons.place_rounded,
                              size: 14, color: kOmniMuted),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              location,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: kOmniMuted,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              if (rating != null) ...[
                const SizedBox(width: 10),
                _RatingChip(rating: rating),
              ],
            ],
          ),
          const SizedBox(height: 18),
          const Divider(height: 1, color: Color(0xFFE6EAF1)),
          const SizedBox(height: 18),
          const SectionLabel('CONTACT'),
          const SizedBox(height: 12),
          _buildContact(context, displayName),
        ],
      ),
    );
  }

  Widget _buildContact(BuildContext context, String displayName) {
    if (detailsLoading) {
      return _InfoBox(
        leading: const SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: AppColors.primary,
          ),
        ),
        text: 'Loading contact...',
      );
    }

    if (detailsFailed) {
      return _InfoBox(
        leading: const Icon(Icons.cloud_off_rounded,
            size: 18, color: kOmniMuted),
        text: 'Could not load contact details.',
        trailing: TextButton(onPressed: onRetry, child: const Text('Retry')),
      );
    }

    final number = whatsappNumber;
    if (number == null) {
      return const _InfoBox(
        leading: Icon(Icons.lock_outline_rounded, size: 18, color: kOmniMuted),
        text: 'Contact is shared while the offer is pending or its trade '
            'is in progress.',
      );
    }

    final digits = number.replaceAll(RegExp(r'\D'), '');
    final greeting =
        'Hi $displayName, I am contacting you about our OmniSwap trade.';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _PhoneRow(number: number),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _open(
                  context,
                  Uri(scheme: 'tel', path: number),
                  LaunchMode.externalApplication,
                  'Could not open the dialer.',
                ),
                icon: const Icon(Icons.call_rounded, size: 18),
                label: const Text('Call'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  side: const BorderSide(color: AppColors.primary, width: 1.5),
                  minimumSize: const Size.fromHeight(50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: ElevatedButton.icon(
                onPressed: () => _open(
                  context,
                  Uri.https('wa.me', '/$digits', {'text': greeting}),
                  LaunchMode.externalApplication,
                  'Could not open WhatsApp.',
                ),
                icon: const Icon(Icons.chat_rounded, size: 18),
                label: const Text('WhatsApp'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: AppColors.onPrimary,
                  elevation: 0,
                  minimumSize: const Size.fromHeight(50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// The copyable number row, identical in style to the post page.
class _PhoneRow extends StatelessWidget {
  const _PhoneRow({required this.number});

  final String number;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.primary.withOpacity(0.06),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _copy(context, number),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.phone_rounded,
                  size: 20,
                  color: AppColors.onPrimary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      formatPhone(number),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.2,
                        color: kOmniInk,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'WhatsApp number · Tap to copy',
                      style: TextStyle(color: kOmniMuted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Copy number',
                onPressed: () => _copy(context, number),
                icon: const Icon(Icons.copy_rounded, color: AppColors.primary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Grey box used for loading, failure and locked-contact messages.
class _InfoBox extends StatelessWidget {
  const _InfoBox({required this.leading, required this.text, this.trailing});

  final Widget leading;
  final String text;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      decoration: BoxDecoration(
        color: const Color(0xFFF4F6FA),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          leading,
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(color: kOmniMuted, fontSize: 13),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.name, required this.url});

  final String name;
  final String? url;

  @override
  Widget build(BuildContext context) {
    final initial = name.isEmpty ? '?' : name[0].toUpperCase();

    return Container(
      padding: const EdgeInsets.all(2.5),
      decoration: const BoxDecoration(
        color: AppColors.accent,
        shape: BoxShape.circle,
      ),
      child: CircleAvatar(
        radius: 26,
        backgroundColor: AppColors.primary.withOpacity(0.1),
        backgroundImage: url != null ? NetworkImage(url!) : null,
        child: url == null
            ? Text(
          initial,
          style: const TextStyle(
            color: AppColors.primary,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        )
            : null,
      ),
    );
  }
}

class _RatingChip extends StatelessWidget {
  const _RatingChip({required this.rating});

  final double rating;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.accent.withOpacity(0.3),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.star_rounded, size: 16, color: AppColors.primary),
          const SizedBox(width: 3),
          Text(
            rating.toStringAsFixed(1),
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: AppColors.primary,
            ),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// Exchange card
// -----------------------------------------------------------------------------

/// One item in an exchange lane. [onTap] is null while the details are
/// still loading, so the item is shown but cannot be opened yet.
class ExchangeItem {
  const ExchangeItem({
    required this.title,
    required this.url,
    this.condition,
    this.detail,
    this.onTap,
  });

  final String title;
  final String? url;

  /// e.g. "Like New".
  final String? condition;

  /// e.g. "Made 2021 · 2 photos".
  final String? detail;

  final VoidCallback? onTap;
}

/// The whole exchange: what goes out on top, what comes back below.
class OfferExchangeCard extends StatelessWidget {
  const OfferExchangeCard({
    super.key,
    required this.topHeading,
    required this.topIcon,
    required this.topItems,
    required this.topEmptyText,
    required this.bottomHeading,
    required this.bottomIcon,
    required this.bottomItems,
    required this.bottomEmptyText,
    required this.loading,
    required this.failed,
    required this.onRetry,
  });

  final String topHeading;
  final IconData topIcon;
  final List<ExchangeItem> topItems;
  final String topEmptyText;

  final String bottomHeading;
  final IconData bottomIcon;
  final List<ExchangeItem> bottomItems;
  final String bottomEmptyText;

  final bool loading;
  final bool failed;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Exchange',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: kOmniInk,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${_itemCount(topItems.length)} for '
                          '${_itemCount(bottomItems.length)}',
                      style: const TextStyle(color: kOmniMuted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              if (loading)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (failed) ...[
            _FailedBanner(onRetry: onRetry),
            const SizedBox(height: 16),
          ],
          ExchangeLane(
            heading: topHeading,
            icon: topIcon,
            items: topItems,
            emptyText: topEmptyText,
          ),
          const _SwapDivider(),
          ExchangeLane(
            heading: bottomHeading,
            icon: bottomIcon,
            items: bottomItems,
            emptyText: bottomEmptyText,
          ),
          const SizedBox(height: 16),
          const Row(
            children: [
              Icon(Icons.touch_app_outlined, size: 14, color: kOmniMuted),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Tap an item to see its photos and full details',
                  style: TextStyle(color: kOmniMuted, fontSize: 12),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// One side of the exchange: a heading with a count, then one row per item.
class ExchangeLane extends StatelessWidget {
  const ExchangeLane({
    super.key,
    required this.heading,
    required this.icon,
    required this.items,
    required this.emptyText,
  });

  final String heading;
  final IconData icon;
  final List<ExchangeItem> items;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: const BoxDecoration(
                color: kOmniSelectedBg,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 18, color: kOmniBlue),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                heading,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: kOmniInk,
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: kOmniBg,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                _itemCount(items.length),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: kOmniMuted,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (items.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: kOmniBg,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              emptyText,
              style: const TextStyle(color: kOmniMuted, fontSize: 13),
            ),
          )
        else ...[
          for (final item in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _ExchangeRow(item: item),
            ),
        ],
      ],
    );
  }
}

/// One item as a row: photo, title, condition, detail line, and a chevron
/// when it can be opened.
class _ExchangeRow extends StatelessWidget {
  const _ExchangeRow({required this.item});

  final ExchangeItem item;

  @override
  Widget build(BuildContext context) {
    final tappable = item.onTap != null;

    return Material(
      color: kOmniSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: kOmniBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: item.onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              SizedBox(
                width: 72,
                height: 72,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: ItemPhoto(url: item.url, iconSize: 26),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: kOmniInk,
                      ),
                    ),
                    if (item.condition != null) ...[
                      const SizedBox(height: 6),
                      ConditionChip(item.condition!),
                    ],
                    if (item.detail != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        item.detail!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: kOmniMuted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (tappable) ...[
                const SizedBox(width: 8),
                Container(
                  width: 32,
                  height: 32,
                  decoration: const BoxDecoration(
                    color: kOmniSelectedBg,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: kOmniBlue,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SwapDivider extends StatelessWidget {
  const _SwapDivider();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        children: [
          const Expanded(child: Divider(height: 1, color: kOmniBorder)),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: kOmniSelectedBg,
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.swap_vert_rounded, size: 16, color: kOmniBlue),
                SizedBox(width: 4),
                Text(
                  'Swap',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: kOmniBlue,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(child: Divider(height: 1, color: kOmniBorder)),
        ],
      ),
    );
  }
}

class _FailedBanner extends StatelessWidget {
  const _FailedBanner({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
      decoration: BoxDecoration(
        color: kOmniErrorBg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, size: 18, color: kOmniError),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'Could not load item details.',
              style: TextStyle(color: kOmniInk, fontSize: 13),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}