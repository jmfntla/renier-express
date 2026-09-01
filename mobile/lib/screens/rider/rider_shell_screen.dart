import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../widgets/app_ui.dart';
import '../../widgets/pod_outbox_drainer.dart';
import '../../widgets/rider_location_broadcaster.dart';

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
    return AppShell(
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
