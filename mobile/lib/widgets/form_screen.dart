import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../config/design_tokens.dart';
import '../config/test_keys.dart';
import 'app_ui.dart';

/// Building blocks for a form that opens as its own screen rather than a
/// dialog or bottom sheet: section cards, a save bar that stays above the
/// keyboard, and the "discard unsaved input?" prompt.
///
/// The pattern, as in `AddressFormScreen`: the screen runs the save itself
/// while it is still open, shows a failure in [FormSaveBar] without losing the
/// input, and pops with the result only once the save succeeds.

/// A titled card grouping related fields.
class FormSection extends StatelessWidget {
  const FormSection({
    super.key,
    required this.icon,
    required this.title,
    required this.children,
  });

  final IconData icon;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: AppColors.primary),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          ...children,
        ],
      ),
    );
  }
}

/// Pinned under the form, inside the body rather than in
/// `bottomNavigationBar`, so the Scaffold's keyboard inset lifts it above the
/// keyboard instead of leaving it hidden behind it.
class FormSaveBar extends StatelessWidget {
  const FormSaveBar({
    super.key,
    required this.saving,
    required this.error,
    required this.label,
    required this.onPressed,
    this.buttonKey,
    this.destructive = false,
  });

  final bool saving;
  final String? error;
  final String label;

  /// Null disables the button (for example until a choice is made).
  final VoidCallback? onPressed;

  /// Test key for the button; it is also exposed as a semantics identifier.
  final ValueKey<String>? buttonKey;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final button = FilledButton(
      key: buttonKey,
      onPressed: saving ? null : onPressed,
      style: FilledButton.styleFrom(
        minimumSize: const Size(88, 52),
        backgroundColor: destructive ? AppStatusColors.error : null,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(AppRadii.sm),
        ),
      ),
      child: saving
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Text(label),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.sm,
      ),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (error != null) ...[
              FormErrorBanner(message: error!),
              const SizedBox(height: AppSpacing.sm),
            ],
            buttonKey == null ? button : TestKeys.semantics(buttonKey!, button),
          ],
        ),
      ),
    );
  }
}

/// The inline failure message a form screen shows instead of closing.
class FormErrorBanner extends StatelessWidget {
  const FormErrorBanner({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.sm),
        decoration: BoxDecoration(
          color: AppStatusColors.errorTint,
          borderRadius: const BorderRadius.all(AppRadii.sm),
          border: Border.all(
            color: AppStatusColors.error.withValues(alpha: 0.28),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(
              LucideIcons.circleAlert,
              size: 18,
              color: AppStatusColors.error,
            ),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: Text(
                message,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: AppStatusColors.error),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Asks before throwing away unsaved input. Returns true to discard.
Future<bool> confirmDiscardChanges(
  BuildContext context, {
  required String title,
  String message = 'What you entered will not be saved.',
}) async {
  final discard = await showDialog<bool>(
    context: context,
    builder: (_) => AppConfirmationDialog(
      title: title,
      message: message,
      confirmLabel: 'Discard',
      cancelLabel: 'Keep editing',
      destructive: true,
    ),
  );
  return discard == true;
}
