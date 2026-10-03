import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Sends system back from a root tab to the role's home tab.
class RootTabBackGuard extends StatelessWidget {
  const RootTabBackGuard({
    required this.homePath,
    required this.currentLocation,
    required this.child,
    super.key,
  });

  final String homePath;
  final String currentLocation;
  final Widget child;

  // Tab changes use go(), so only the exact home path should let the root
  // navigator report an unhandled back press and close the activity.
  bool get _isOnHomeTab => currentLocation == homePath;

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      canPop: _isOnHomeTab,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_isOnHomeTab) {
          context.go(homePath);
        }
      },
      child: child,
    );
  }
}
