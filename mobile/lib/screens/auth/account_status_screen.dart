import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/design_tokens.dart';
import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../widgets/app_ui.dart';

class AccountStatusScreen extends ConsumerWidget {
  const AccountStatusScreen({required this.mode, super.key});

  final String mode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider);
    final config = _configForMode(mode, user);

    return AppShell(
      child: Column(
        children: [
          AppTopBar(
            // No brand text on this screen, so the pin carries the name.
            leading: const BrandPin(
              height: 36,
              semanticLabel: 'Renier Express',
            ),
            title: config.title,
            subtitle: user?.fullName ?? 'Member',
            actions: [
              TestKeys.semantics(
                TestKeys.accountStatusLogout,
                TextButton(
                  key: TestKeys.accountStatusLogout,
                  onPressed: () => ref.read(sessionProvider.notifier).logout(),
                  child: const Text('Sign Out'),
                ),
              ),
            ],
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              children: [
                SurfaceCard(
                  tint: config.tint,
                  borderColor: config.accent.withValues(alpha: 0.28),
                  child: Column(
                    children: [
                      Container(
                        width: 76,
                        height: 76,
                        decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: const BorderRadius.all(AppRadii.md),
                        ),
                        child: Icon(
                          config.icon,
                          size: 38,
                          color: config.accent,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        config.headline,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        config.message,
                        textAlign: TextAlign.center,
                        style: Theme.of(
                          context,
                        ).textTheme.bodyMedium?.copyWith(color: config.accent),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                SurfaceCard(
                  tint: AppColors.surface,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SectionHeader(title: 'Account details'),
                      const SizedBox(height: 12),
                      _InfoRow(
                        icon: Icons.mail_outline_rounded,
                        label: 'Email',
                        value: user?.email ?? 'Not available',
                      ),
                      const SizedBox(height: 10),
                      _InfoRow(
                        icon: Icons.info_outline_rounded,
                        label: 'Status',
                        value: config.statusLabel,
                      ),
                      if (user?.rejectionReason != null &&
                          user!.rejectionReason!.trim().isNotEmpty) ...[
                        const SizedBox(height: 10),
                        _InfoRow(
                          icon: Icons.notes_rounded,
                          label: 'Details',
                          value: user.rejectionReason!,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AccountStatusConfig {
  const _AccountStatusConfig({
    required this.title,
    required this.headline,
    required this.message,
    required this.statusLabel,
    required this.icon,
    required this.tint,
    required this.accent,
  });

  final String title;
  final String headline;
  final String message;
  final String statusLabel;
  final IconData icon;
  final Color tint;
  final Color accent;
}

_AccountStatusConfig _configForMode(String mode, SessionUser? user) {
  if (mode == 'suspended' || (user != null && !user.isActive)) {
    return const _AccountStatusConfig(
      title: 'Account Suspended',
      headline: 'Your account is currently suspended.',
      message:
          'Please contact the Renier Express admin team before creating new bookings.',
      statusLabel: 'Suspended',
      icon: Icons.block_rounded,
      tint: AppStatusColors.errorTint,
      accent: AppStatusColors.error,
    );
  }

  return const _AccountStatusConfig(
    title: 'Registration Update',
    headline: 'Your registration was not approved yet.',
    message:
        'Please review the details below and coordinate with the admin team before signing in again.',
    statusLabel: 'Rejected',
    icon: Icons.highlight_off_rounded,
    tint: AppStatusColors.warningTint,
    accent: AppStatusColors.warning,
  );
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconTile.neutral(icon: icon),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 2),
              Text(value, style: Theme.of(context).textTheme.titleMedium),
            ],
          ),
        ),
      ],
    );
  }
}
