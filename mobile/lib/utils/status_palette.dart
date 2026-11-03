import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../config/design_tokens.dart';

/// How one status is painted: text/icon colour, pill background, and an icon.
///
/// The icon is not decoration. Colour alone cannot carry the difference
/// between "delivered" and "returned to sender" for a colour-blind rider, and
/// a status pill is small enough that a green and an ochre read the same in
/// direct sunlight. Every call site that can spare the space should pass
/// [icon] through to its pill so the state survives without the colour.
class StatusStyle {
  const StatusStyle({
    required this.foreground,
    required this.background,
    required this.icon,
  });

  /// Text and icon colour. Meets WCAG AA on both white and [background].
  final Color foreground;

  /// Pill / tint background.
  final Color background;

  final IconData icon;
}

/// The one status -> colour mapping in the app.
///
/// Every screen that renders a status pill, dot or chip reads this, so a
/// status cannot be green in the history list and grey in the detail header --
/// the header pill and the booking timeline sharing one mapping is what F63
/// asked for, and this is that guarantee widened to the whole app. Before it
/// existed each screen carried its own `_statusColor` pair and they had
/// already drifted: `failed_attempt` was amber on the member detail screen and
/// brand red on the rider's, and `out_for_delivery` took two different colours
/// inside one list (F46).
///
/// An outcome that went wrong is never the success colour, and the two kinds
/// of "wrong" stay apart: a retryable failure is [AppStatusColors.warning], a
/// terminal one [AppStatusColors.error], and a cancellation -- which is nobody
/// failing at anything -- is neutral grey.
///
/// Accepts anything: the backend owns the status vocabulary and may add to it,
/// so an unrecognised value falls through to the in-progress style rather than
/// throwing. That matches `RiderStatusBucket.of` in `models/app_models.dart`,
/// which buckets an unknown status as in-progress too, so a future status gets
/// the same reading from the pill and from the history tally above it.
StatusStyle statusStyleFor(String status) {
  switch (status.trim().toLowerCase()) {
    // Terminal success.
    case 'delivered':
    case 'completed':
    case 'verified':
    case 'approved':
    case 'paid':
      return const StatusStyle(
        foreground: AppStatusColors.success,
        background: AppStatusColors.successTint,
        icon: LucideIcons.circleCheck,
      );

    // Accepted, waiting to be worked on.
    case 'confirmed':
      return const StatusStyle(
        foreground: AppStatusColors.confirmed,
        background: AppStatusColors.confirmedTint,
        icon: LucideIcons.calendarCheck,
      );
    case 'available':
      return const StatusStyle(
        foreground: AppStatusColors.confirmed,
        background: AppStatusColors.confirmedTint,
        icon: LucideIcons.userCheck,
      );

    // Awaiting someone else's move.
    case 'order_placed':
    case 'pending':
    case 'draft':
      return const StatusStyle(
        foreground: AppStatusColors.pending,
        background: AppStatusColors.pendingTint,
        icon: LucideIcons.clock,
      );

    // Under way. Same colour throughout the moving part of the run, so the
    // eye reads "still going" once instead of decoding six shades; the icon
    // says which leg it is on.
    case 'batched':
      return const StatusStyle(
        foreground: AppStatusColors.inProgress,
        background: AppStatusColors.inProgressTint,
        icon: LucideIcons.package,
      );
    case 'assigned':
      return const StatusStyle(
        foreground: AppStatusColors.inProgress,
        background: AppStatusColors.inProgressTint,
        icon: LucideIcons.contactRound,
      );
    case 'out_for_pickup':
      return const StatusStyle(
        foreground: AppStatusColors.inProgress,
        background: AppStatusColors.inProgressTint,
        icon: LucideIcons.inbox,
      );
    case 'picked_up':
      return const StatusStyle(
        foreground: AppStatusColors.inProgress,
        background: AppStatusColors.inProgressTint,
        icon: LucideIcons.inbox,
      );
    case 'arrived_at_hub':
      return const StatusStyle(
        foreground: AppStatusColors.inProgress,
        background: AppStatusColors.inProgressTint,
        icon: LucideIcons.warehouse,
      );
    case 'in_transit':
    case 'active':
    case 'on_route':
      return const StatusStyle(
        foreground: AppStatusColors.inProgress,
        background: AppStatusColors.inProgressTint,
        icon: LucideIcons.truck,
      );
    case 'out_for_delivery':
      return const StatusStyle(
        foreground: AppStatusColors.inProgress,
        background: AppStatusColors.inProgressTint,
        icon: LucideIcons.motorbike,
      );

    // Went wrong, still recoverable.
    case 'failed_attempt':
    case 'unpaid':
      return const StatusStyle(
        foreground: AppStatusColors.warning,
        background: AppStatusColors.warningTint,
        icon: LucideIcons.circleAlert,
      );
    case 'rescheduled':
      return const StatusStyle(
        foreground: AppStatusColors.warning,
        background: AppStatusColors.warningTint,
        icon: LucideIcons.calendarSync,
      );

    // Went wrong, and that is the end of it.
    case 'returned_to_sender':
      return const StatusStyle(
        foreground: AppStatusColors.error,
        background: AppStatusColors.errorTint,
        icon: LucideIcons.clipboardPaste,
      );
    case 'failed':
    case 'suspended':
      return const StatusStyle(
        foreground: AppStatusColors.error,
        background: AppStatusColors.errorTint,
        icon: LucideIcons.octagonAlert,
      );

    // Called off, or simply not doing anything.
    case 'cancelled':
      return const StatusStyle(
        foreground: AppStatusColors.neutral,
        background: AppStatusColors.neutralTint,
        icon: LucideIcons.circleX,
      );
    case 'offline':
      return const StatusStyle(
        foreground: AppStatusColors.neutral,
        background: AppStatusColors.neutralTint,
        icon: LucideIcons.cloudOff,
      );
  }

  return const StatusStyle(
    foreground: AppStatusColors.inProgress,
    background: AppStatusColors.inProgressTint,
    icon: LucideIcons.truck,
  );
}
