import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../widgets/app_ui.dart';
import '../../widgets/pod_outbox_drainer.dart';
import '../../widgets/rider_location_broadcaster.dart';
import '../../widgets/root_tab_back_guard.dart';

/// The rule for root-tab app bars (QA F7), shared by all three role shells:
///
/// * A destination reachable from [AppNavBar] is a *root* tab — nothing sits
///   under it on the stack — so it never renders a back affordance. Screens
///   pushed on top of a tab keep theirs.
/// * The Home tab uses [GreetingHeader] (left-aligned pin and name, bell on the
///   right). Every other root tab uses [CenteredTitleBar] with a centred title
///   and no `leading`; `trailing` may carry one action.
class RiderShellScreen extends StatelessWidget {
  const RiderShellScreen({
    required this.child,
    required this.currentLocation,
    super.key,
  });

  final Widget child;
  final String currentLocation;

  @override
  Widget build(BuildContext context) {
    return RootTabBackGuard(
      homePath: '/rider',
      currentLocation: currentLocation,
      child: AppShell(
        bottomNavigationBar: AppNavBar(
          currentIndex: _currentIndex,
          items: const [
            AppNavItem(icon: Icons.grid_view_rounded, label: 'Batches'),
            AppNavItem(icon: Icons.history_rounded, label: 'History'),
            AppNavItem(icon: Icons.notifications_none_rounded, label: 'Alerts'),
            AppNavItem(icon: Icons.person_outline_rounded, label: 'Profile'),
          ],
          onTap: (index) => _onTap(context, index),
        ),
        child: Stack(
          children: [
            child,
            const RiderLocationBroadcaster(),
            const PodOutboxDrainer(),
          ],
        ),
      ),
    );
  }

  int get _currentIndex {
    if (currentLocation.startsWith('/rider/history')) {
      return 1;
    }
    if (currentLocation.startsWith('/rider/notifications')) {
      return 2;
    }
    if (currentLocation.startsWith('/rider/profile')) {
      return 3;
    }
    return 0;
  }

  void _onTap(BuildContext context, int index) {
    final target = switch (index) {
      0 => '/rider',
      1 => '/rider/history',
      2 => '/rider/notifications',
      3 => '/rider/profile',
      _ => '/rider',
    };

    if (target == currentLocation) {
      return;
    }
    context.go(target);
  }
}
