import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../config/design_tokens.dart';

/// Footer showing the running build's version, read from the platform package
/// info rather than written in the source — a hardcoded string drifts from
/// pubspec.yaml on the next release bump and silently misreports what the user
/// is actually running.
///
/// Renders nothing until the lookup completes, and nothing at all if it fails
/// (no platform plugin under `flutter test`), so it never blocks or breaks the
/// screen it sits on.
class AppVersionLabel extends StatelessWidget {
  const AppVersionLabel({super.key});

  /// Resolved once per process — the value cannot change while the app runs,
  /// and every profile screen asks for it.
  static Future<String?>? _versionFuture;

  static Future<String?> _resolveVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (info.version.isEmpty) {
        return null;
      }
      return 'Version ${info.version}';
    } catch (_) {
      // No platform plugin (widget tests, or an unsupported host): the footer
      // is cosmetic, so drop it rather than surfacing an error.
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    _versionFuture ??= _resolveVersion();

    return FutureBuilder<String?>(
      future: _versionFuture,
      builder: (context, snapshot) {
        final label = snapshot.data;
        if (label == null) {
          return const SizedBox.shrink();
        }
        return Center(
          child: Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: AppColors.textTertiary),
          ),
        );
      },
    );
  }
}
