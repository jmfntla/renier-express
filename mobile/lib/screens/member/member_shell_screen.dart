import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../config/design_tokens.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/root_tab_back_guard.dart';

/// The rule for root-tab app bars (QA F7), shared by all three role shells:
///
/// * A destination reachable from [AppNavBar] is a *root* tab — nothing sits
///   under it on the stack — so it never renders a back affordance. Screens
///   pushed on top of a tab keep theirs.
/// * The Home tab uses [DashboardBrandBar] (left-aligned wordmark, bell on the
///   right). Every other root tab uses [CenteredTitleBar] with a centred title
///   and no `leading`; `trailing` may carry one action.
class MemberShellScreen extends ConsumerWidget {
  const MemberShellScreen({
    required this.child,
    required this.currentLocation,
    super.key,
  });

  final Widget child;
  final String currentLocation;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isPending =
        ref.watch(sessionProvider)?.registrationStatus ==
        RegistrationStatus.pending;
    final navItems = isPending
        ? const [
            AppNavItem(icon: LucideIcons.house, label: 'Home'),
            AppNavItem(icon: LucideIcons.user, label: 'Profile'),
          ]
        : const [
            AppNavItem(icon: LucideIcons.house, label: 'Home'),
            AppNavItem(icon: LucideIcons.package, label: 'Orders'),
            AppNavItem(
              icon: LucideIcons.bell,
              label: 'Notifications',
            ),
            AppNavItem(icon: LucideIcons.user, label: 'Profile'),
          ];

    return RootTabBackGuard(
      homePath: '/member',
      currentLocation: currentLocation,
      child: AppShell(
        bottomNavigationBar: AppNavBar(
          currentIndex: _currentIndex(isPending),
          items: navItems,
          onTap: (index) => _onTap(context, index, isPending),
        ),
        child: Column(
          children: [
            if (isPending && currentLocation != '/member')
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                color: AppColors.amberTint,
                child: Text(
                  'Your account is pending verification. Profile updates are still available.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppStatusColors.warning,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            Expanded(child: child),
          ],
        ),
      ),
    );
  }

  int _currentIndex(bool isPending) {
    if (isPending) {
      if (currentLocation.startsWith('/member/profile')) {
        return 1;
      }
      return 0;
    }

    if (currentLocation.startsWith('/member/orders')) {
      return 1;
    }
    if (currentLocation.startsWith('/member/notifications')) {
      return 2;
    }
    if (currentLocation.startsWith('/member/profile')) {
      return 3;
    }
    return 0;
  }

  void _onTap(BuildContext context, int index, bool isPending) {
    final target = isPending
        ? switch (index) {
            0 => '/member',
            1 => '/member/profile',
            _ => '/member',
          }
        : switch (index) {
            0 => '/member',
            1 => '/member/orders',
            2 => '/member/notifications',
            3 => '/member/profile',
            _ => '/member',
          };

    if (target == currentLocation) {
      return;
    }
    context.go(target);
  }
}
