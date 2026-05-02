import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../widgets/app_ui.dart';

class MemberShellScreen extends StatelessWidget {
  const MemberShellScreen({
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
          AppNavItem(icon: Icons.home_outlined, label: 'Home'),
          AppNavItem(icon: Icons.inventory_2_outlined, label: 'Orders'),
          AppNavItem(
            icon: Icons.notifications_none_rounded,
            label: 'Notifications',
          ),
          AppNavItem(icon: Icons.person_outline_rounded, label: 'Profile'),
        ],
        onTap: (index) => _onTap(context, index),
      ),
      child: child,
    );
  }

  int get _currentIndex {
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

  void _onTap(BuildContext context, int index) {
    final target = switch (index) {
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
