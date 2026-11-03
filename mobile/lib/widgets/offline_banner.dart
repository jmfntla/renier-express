import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:intl/intl.dart';

import '../config/design_tokens.dart';

/// Banner shown when a screen is rendering data served from the persistent
/// offline snapshot instead of a live fetch.
class OfflineDataBanner extends StatelessWidget {
  const OfflineDataBanner({required this.syncedAt, super.key});

  final DateTime syncedAt;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppStatusColors.warningTint,
        borderRadius: const BorderRadius.all(AppRadii.sm),
        border: Border.all(
          color: AppStatusColors.warning.withValues(alpha: 0.28),
        ),
      ),
      child: Row(
        children: [
          Icon(
            LucideIcons.cloudOff,
            size: 18,
            color: AppStatusColors.warning,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Offline — showing route data last synced '
              '${DateFormat('MMM d, h:mm a').format(syncedAt)}. '
              'Status updates need a connection.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppStatusColors.warning,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
