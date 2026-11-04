import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/design_tokens.dart';
import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/email_verification_banner.dart';

class PendingApprovalScreen extends ConsumerStatefulWidget {
  const PendingApprovalScreen({super.key, this.embeddedInShell = false});

  final bool embeddedInShell;

  @override
  ConsumerState<PendingApprovalScreen> createState() =>
      _PendingApprovalScreenState();
}

class _PendingApprovalScreenState extends ConsumerState<PendingApprovalScreen> {
  Timer? _pollTimer;
  bool _isChecking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_syncRegistrationStatus(forceRefresh: true));
    });
    _pollTimer = Timer.periodic(
      const Duration(seconds: 15),
      (_) => _syncRegistrationStatus(forceRefresh: true),
    );
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(sessionProvider);
    final content = Column(
      children: [
        TestKeys.semantics(
          TestKeys.pendingApprovalHeader,
          AppTopBar(
            // No brand text on this screen, so the pin carries the name.
            leading: const BrandPin(
              height: 36,
              semanticLabel: 'Renier Express',
            ),
            title: 'Registration Submitted',
            subtitle: user?.fullName ?? 'Member',
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              SurfaceCard(
                tint: AppStatusColors.pendingTint,
                borderColor: AppStatusColors.pending.withValues(alpha: 0.28),
                child: Column(
                  children: [
                    Container(
                      width: 76,
                      height: 76,
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: const BorderRadius.all(AppRadii.md),
                      ),
                      child: const Icon(
                        Icons.schedule_rounded,
                        size: 38,
                        color: AppStatusColors.pending,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Your account is pending verification.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Stay signed in so we can deliver your approval update here as soon as the review is complete.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppStatusColors.pending,
                      ),
                    ),
                  ],
                ),
              ),
              // A member who just registered is holding a live confirmation code
              // and lands here, not on a profile screen, so without this the one
              // place that mentions the code is the email itself.
              const EmailVerificationBanner(margin: EdgeInsets.only(top: 20)),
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
                          'Notifications and profile updates stay available while you wait.',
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
        ),
      ],
    );

    if (widget.embeddedInShell) {
      return content;
    }

    return AppShell(child: content);
  }

  Future<void> _syncRegistrationStatus({bool forceRefresh = false}) async {
    if (!mounted) return;
    final session = ref.read(sessionProvider);
    final token = session?.accessToken;
    if (_isChecking || session == null || token == null || token.isEmpty) {
      return;
    }

    _isChecking = true;
    try {
      final notifications = await ref
          .read(backendRepositoryProvider)
          .notifications(token, forceRefresh: forceRefresh);
      if (!mounted) return;
      final statusUpdate = _findStatusUpdate(notifications, session.id);
      if (statusUpdate == null) {
        return;
      }

      await ref
          .read(sessionProvider.notifier)
          .updateRegistrationStatus(
            statusUpdate.status,
            rejectionReason: statusUpdate.rejectionReason,
          );
    } catch (_) {
      // Polling must not interrupt the pending state experience.
    } finally {
      _isChecking = false;
    }
  }

  _PendingStatusUpdate? _findStatusUpdate(
    List<NotificationItem> notifications,
    String profileId,
  ) {
    for (final item in notifications) {
      final itemProfileId = item.data?['profileId']?.toString();
      if (itemProfileId != profileId) {
        continue;
      }

      final title = item.title.toLowerCase();
      if (title.contains('registration approved')) {
        return const _PendingStatusUpdate(RegistrationStatus.approved);
      }
      if (title.contains('registration rejected')) {
        return _PendingStatusUpdate(
          RegistrationStatus.rejected,
          rejectionReason: item.body,
        );
      }
    }
    return null;
  }
}

class _PendingStatusUpdate {
  const _PendingStatusUpdate(this.status, {this.rejectionReason});

  final RegistrationStatus status;
  final String? rejectionReason;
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
