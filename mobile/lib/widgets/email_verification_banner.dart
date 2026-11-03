import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../config/design_tokens.dart';
import '../config/test_keys.dart';
import '../providers/session_provider.dart';
import 'app_ui.dart';

/// Prompts an account whose email has never been confirmed.
///
/// A prompt rather than a gate: an unconfirmed address does not block anything
/// the member can otherwise do, so this states the one thing it actually costs
/// them — they cannot reset their own password — and gets out of the way.
/// Renders nothing once the address is confirmed, so callers can drop it into
/// a column unconditionally.
class EmailVerificationBanner extends ConsumerWidget {
  const EmailVerificationBanner({super.key, this.margin});

  final EdgeInsetsGeometry? margin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    if (session == null || session.emailVerified) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: margin ?? EdgeInsets.zero,
      child: TestKeys.semantics(
        TestKeys.verifyEmailBanner,
        SurfaceCard(
          key: TestKeys.verifyEmailBanner,
          tint: AppStatusColors.warningTint,
          borderColor: AppStatusColors.warning.withValues(alpha: 0.28),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                LucideIcons.mailDot,
                color: AppStatusColors.warning,
                size: 22,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Confirm your email',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Until ${session.email} is confirmed, you cannot reset '
                      'your own password.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: () => context.push('/account/verify-email'),
                child: const Text('Confirm'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
