import 'package:flutter/material.dart';

/// How long a foreground push stays on screen. Flutter's own default SnackBar
/// duration: long enough to read a one-line title, and the copy posted to the
/// notification tray keeps the message available after the SnackBar goes.
const Duration foregroundNotificationDuration = Duration(seconds: 4);

/// Whether the foreground SnackBar stays up until the user dismisses it.
///
/// Always false, set explicitly because the framework default is the
/// opposite: `SnackBar.persist` falls back to `action != null`, so any
/// SnackBar with an "Open" action ignores its duration and stays until
/// swiped. While it stays it covers the bottom buttons (Sign Out, View Invite
/// Codes, Review Application) and swallows their taps (SQA BUG-006).
const bool foregroundNotificationPersists = false;

/// The SnackBar shown when a push arrives while the app is in the foreground.
///
/// [onOpen] is null when the push has no route to open, in which case the
/// SnackBar carries no action.
SnackBar buildForegroundNotificationSnackBar({
  required String title,
  VoidCallback? onOpen,
}) {
  return SnackBar(
    content: Text(title),
    duration: foregroundNotificationDuration,
    persist: foregroundNotificationPersists,
    action: onOpen == null
        ? null
        : SnackBarAction(label: 'Open', onPressed: onOpen),
  );
}
