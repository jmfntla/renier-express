import 'package:flutter/material.dart';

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
        icon: Icons.check_circle_outline_outlined,
      );

    // Accepted, waiting to be worked on.
    case 'confirmed':
      return const StatusStyle(
        foreground: AppStatusColors.confirmed,
        background: AppStatusColors.confirmedTint,
        icon: Icons.event_available_outlined,
      );
    case 'available':
      return const StatusStyle(
        foreground: AppStatusColors.confirmed,
        background: AppStatusColors.confirmedTint,
        icon: Icons.how_to_reg_outlined,
      );

    // Awaiting someone else's move.
    case 'order_placed':
    case 'pending':
    case 'draft':
      return const StatusStyle(
        foreground: AppStatusColors.pending,
        background: AppStatusColors.pendingTint,
        icon: Icons.schedule_outlined,
      );

    // Under way. Same colour throughout the moving part of the run, so the
    // eye reads "still going" once instead of decoding six shades; the icon
    // says which leg it is on.
    case 'batched':
      return const StatusStyle(
        foreground: AppStatusColors.inProgress,
        background: AppStatusColors.inProgressTint,
        icon: Icons.inventory_2_outlined,
      );
    case 'assigned':
      return const StatusStyle(
        foreground: AppStatusColors.inProgress,
        background: AppStatusColors.inProgressTint,
        icon: Icons.badge_outlined,
      );
    case 'out_for_pickup':
      return const StatusStyle(
        foreground: AppStatusColors.inProgress,
        background: AppStatusColors.inProgressTint,
        icon: Icons.move_to_inbox_outlined,
      );
    case 'picked_up':
      return const StatusStyle(
        foreground: AppStatusColors.inProgress,
        background: AppStatusColors.inProgressTint,
        icon: Icons.move_to_inbox_outlined,
      );
    case 'arrived_at_hub':
      return const StatusStyle(
        foreground: AppStatusColors.inProgress,
        background: AppStatusColors.inProgressTint,
        icon: Icons.warehouse_outlined,
      );
    case 'in_transit':
    case 'active':
    case 'on_route':
      return const StatusStyle(
        foreground: AppStatusColors.inProgress,
        background: AppStatusColors.inProgressTint,
        icon: Icons.local_shipping_outlined,
      );
    case 'out_for_delivery':
      return const StatusStyle(
        foreground: AppStatusColors.inProgress,
        background: AppStatusColors.inProgressTint,
        icon: Icons.electric_moped_outlined,
      );

    // Went wrong, still recoverable.
    case 'failed_attempt':
    case 'unpaid':
      return const StatusStyle(
        foreground: AppStatusColors.warning,
        background: AppStatusColors.warningTint,
        icon: Icons.error_outline_outlined,
      );
    case 'rescheduled':
      return const StatusStyle(
        foreground: AppStatusColors.warning,
        background: AppStatusColors.warningTint,
        icon: Icons.event_repeat_outlined,
      );

    // Went wrong, and that is the end of it.
    case 'returned_to_sender':
      return const StatusStyle(
        foreground: AppStatusColors.error,
        background: AppStatusColors.errorTint,
        icon: Icons.assignment_return_outlined,
      );
    case 'failed':
    case 'suspended':
      return const StatusStyle(
        foreground: AppStatusColors.error,
        background: AppStatusColors.errorTint,
        icon: Icons.report_outlined,
      );

    // Called off, or simply not doing anything.
    case 'cancelled':
      return const StatusStyle(
        foreground: AppStatusColors.neutral,
        background: AppStatusColors.neutralTint,
        icon: Icons.cancel_outlined,
      );
    case 'offline':
      return const StatusStyle(
        foreground: AppStatusColors.neutral,
        background: AppStatusColors.neutralTint,
        icon: Icons.cloud_off_outlined,
      );
  }

  return const StatusStyle(
    foreground: AppStatusColors.inProgress,
    background: AppStatusColors.inProgressTint,
    icon: Icons.local_shipping_outlined,
  );
}
