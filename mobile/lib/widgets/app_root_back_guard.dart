import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Handles system back when no pushed page remains in the app navigator.
class AppRootBackGuard extends StatelessWidget {
  const AppRootBackGuard({
    required this.currentLocation,
    required this.fallbackPath,
    required this.child,
    super.key,
  });

  final String currentLocation;
  final String? fallbackPath;
  final Widget child;

  // A role home (or signed-out login) is the only route allowed to close the
  // activity. Restricted flows have no fallback, so back stays in the app.
  bool get _isAtExitRoute =>
      fallbackPath != null && currentLocation == fallbackPath;

  bool get _canReturnToFallback => fallbackPath != null && !_isAtExitRoute;

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      canPop: _isAtExitRoute,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _canReturnToFallback) {
          context.go(fallbackPath!);
        }
      },
      child: child,
    );
  }
}
