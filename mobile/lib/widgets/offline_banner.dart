import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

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
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.dividerColor),
      ),
      child: Row(
        children: [
          Icon(
            Icons.cloud_off_rounded,
            size: 18,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Offline — showing route data last synced '
              '${DateFormat('MMM d, h:mm a').format(syncedAt)}. '
              'Status updates need a connection.',
              style: theme.textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}
