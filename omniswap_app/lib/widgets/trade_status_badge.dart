import 'package:flutter/material.dart';

import '../models/trade_summary.dart';
import '../theme/omni_colors.dart';

/// Small pill showing a trade's status. Used by the Accepted and History lists.
class TradeStatusBadge extends StatelessWidget {
  const TradeStatusBadge({super.key, required this.status});

  final TradeStatus status;

  @override
  Widget build(BuildContext context) {
    final Color bg;
    final Color fg;
    final IconData icon;

    switch (status) {
      case TradeStatus.proposed:
      case TradeStatus.pending:
        bg = kOmniYellow;
        fg = kOmniInk;
        icon = Icons.sync_rounded;
        break;
      case TradeStatus.completed:
        bg = const Color(0xFFD9F2E3);
        fg = const Color(0xFF1E7A46);
        icon = Icons.check_circle_outline;
        break;
      case TradeStatus.cancelled:
        bg = kOmniChipBg;
        fg = kOmniMuted;
        icon = Icons.remove_circle_outline;
        break;
      case TradeStatus.expired:
        bg = kOmniErrorBg;
        fg = kOmniError;
        icon = Icons.timer_off_outlined;
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: fg),
          const SizedBox(width: 4),
          Text(
            status.label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}