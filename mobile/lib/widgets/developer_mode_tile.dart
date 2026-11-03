import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/design_tokens.dart';
import '../providers/developer_mode_provider.dart';
import 'app_ui.dart';

/// A settings tile that lets developers switch error messages between the
/// friendly user-facing text and the raw technical detail. It only renders when
/// the build has developer mode unlocked (see [developerModeAvailableProvider]),
/// so regular users never see it.
class DeveloperModeTile extends ConsumerWidget {
  const DeveloperModeTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final available = ref.watch(developerModeAvailableProvider);
    if (!available) {
      return const SizedBox.shrink();
    }

    final enabled = ref.watch(developerModeProvider);

    return SurfaceCard(
      padding: EdgeInsets.zero,
      child: SwitchListTile.adaptive(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.xs,
        ),
        value: enabled,
        onChanged: (value) =>
            ref.read(developerModeProvider.notifier).setEnabled(value),
        secondary: const IconTile.neutral(icon: LucideIcons.bug),
        title: const Text('Developer error details'),
        subtitle: const Text(
          'Show raw technical error messages instead of friendly ones.',
        ),
      ),
    );
  }
}
