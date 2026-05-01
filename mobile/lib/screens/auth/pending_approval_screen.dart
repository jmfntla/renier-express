import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/design_tokens.dart';
import '../../config/test_keys.dart';
import '../../providers/session_provider.dart';
import '../../widgets/app_ui.dart';

class PendingApprovalScreen extends ConsumerWidget {
  const PendingApprovalScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(sessionProvider);

    return AppShell(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
        children: [
          TestKeys.semantics(
            TestKeys.pendingApprovalHeader,
            AppTopBar(
              title: 'Registration Submitted',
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
          ),
          SurfaceCard(
            tint: AppColors.amberTint,
            borderColor: AppColors.amber,
            child: Column(
              children: [
                Container(
                  width: 76,
                  height: 76,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: const Icon(
                    Icons.schedule_rounded,
                    size: 38,
                    color: AppColors.amber,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Your account is pending verification.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  'We will review your DCPH membership details before booking access is enabled.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          SurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                SectionHeader(title: 'What happens next'),
                SizedBox(height: 16),
                _PendingStep(
                  number: '1',
                  title: 'Profile review',
                  description: 'An admin checks your registration details.',
                ),
                SizedBox(height: 12),
                _PendingStep(
                  number: '2',
                  title: 'Community verification',
                  description: 'Your DCPH membership details are matched.',
                ),
                SizedBox(height: 12),
                _PendingStep(
                  number: '3',
                  title: 'Approval notice',
                  description:
                      'You can log back in once the account is approved.',
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          SurfaceCard(
            tint: AppColors.surfaceAlt,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionHeader(title: 'Registered account'),
                const SizedBox(height: 12),
                _InfoRow(
                  icon: Icons.mail_outline_rounded,
                  label: 'Email',
                  value: user?.email ?? 'Not available',
                ),
                const SizedBox(height: 10),
                TestKeys.semantics(
                  TestKeys.pendingApprovalStatus,
                  _InfoRow(
                    icon: Icons.person_outline_rounded,
                    label: 'Status',
                    value: 'Awaiting admin approval',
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

class _PendingStep extends StatelessWidget {
  const _PendingStep({
    required this.number,
    required this.title,
    required this.description,
  });

  final String number;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 32,
          height: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppColors.primaryTint,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            number,
            style: Theme.of(
              context,
            ).textTheme.labelMedium?.copyWith(color: AppColors.primary),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 2),
              Text(description, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
      ],
    );
  }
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
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: AppColors.primaryTint,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: AppColors.primary),
        ),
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
