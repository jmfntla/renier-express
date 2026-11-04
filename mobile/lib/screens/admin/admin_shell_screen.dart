import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../widgets/app_ui.dart';
import '../../widgets/root_tab_back_guard.dart';

/// The rule for root-tab app bars (QA F7), shared by all three role shells:
///
/// * A destination reachable from [AppNavBar] is a *root* tab — nothing sits
///   under it on the stack — so it never renders a back affordance. Screens
///   pushed on top of a tab keep theirs.
/// * The Home tab uses [GreetingHeader] (left-aligned pin and name, bell on the
///   right). Every other root tab uses [CenteredTitleBar] with a centred title
///   and no `leading`; `trailing` may carry one action.
class AdminShellScreen extends StatelessWidget {
  const AdminShellScreen({
    required this.child,
    required this.currentLocation,
    super.key,
  });

  final Widget child;
  final String currentLocation;

  @override
  Widget build(BuildContext context) {
    return RootTabBackGuard(
      homePath: '/admin',
      currentLocation: currentLocation,
      child: AppShell(
        bottomNavigationBar: AppNavBar(
          currentIndex: _currentIndex,
          items: const [
            AppNavItem(icon: Icons.home_outlined, label: 'Home'),
            AppNavItem(icon: Icons.grid_view_rounded, label: 'Manage'),
            AppNavItem(icon: Icons.notifications_none_rounded, label: 'Alerts'),
            AppNavItem(icon: Icons.tune_rounded, label: 'Settings'),
          ],
          onTap: (index) => _onTap(context, index),
        ),
        child: child,
      ),
    );
  }

  int get _currentIndex {
    if (currentLocation.startsWith('/admin/orders') ||
        currentLocation.startsWith('/admin/batches')) {
      return 1;
    }
    if (currentLocation.startsWith('/admin/notifications')) {
      return 2;
    }
    if (currentLocation.startsWith('/admin/profile')) {
      return 3;
    }
    return 0;
  }

  void _onTap(BuildContext context, int index) {
    final target = switch (index) {
      0 => '/admin',
      1 => '/admin/orders',
      2 => '/admin/notifications',
      3 => '/admin/profile',
      _ => '/admin',
    };

    if (target == currentLocation) {
      return;
    }
    context.go(target);
  }
}
