import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Android draws the app edge to edge from Android 15 on, so the bars are made
/// transparent and their icons dark to stay legible over the app's light
/// background. Set once at boot and repeated on [AppBarTheme] so pushing a
/// screen with an app bar cannot reset it to the platform default.
const SystemUiOverlayStyle appSystemUiOverlayStyle = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: Brightness.dark,
  statusBarBrightness: Brightness.light,
  systemNavigationBarColor: Colors.transparent,
  systemNavigationBarDividerColor: Colors.transparent,
  systemNavigationBarIconBrightness: Brightness.dark,
  systemNavigationBarContrastEnforced: false,
);

class AppColors {
  static const primary = Color(0xFFD33F49);
  static const primaryPressed = Color(0xFFB32D38);
  static const primaryTint = Color(0xFFFBECED);

  /// Deep navy for hero cards, numbered stop badges and the strong
  /// non-brand action (e.g. "Mark Delivered" beside a neutral button).
  static const ink = Color(0xFF172033);

  /// Secondary accent beside the brand red: pickups next to red deliveries,
  /// saved-address actions, quiet chrome. It was a teal; the refresh moves it
  /// to the same navy as [ink] so the app runs on red, navy and greys.
  static const accent = ink;
  static const accentTint = Color(0xFFE8EAEF);

  static const amber = Color(0xFFF59E0B);
  static const amberTint = Color(0xFFFEF3C7);

  // Cool neutrals: white cards on a pale grey canvas, with near-black ink.
  // The brand red is the only warm colour left in the chrome.
  static const background = Color(0xFFF7F8FA);
  static const surface = Color(0xFFFFFFFF);
  static const surfaceAlt = Color(0xFFF1F3F5);

  static const textPrimary = Color(0xFF17191E);
  static const textSecondary = Color(0xFF646872);
  static const textTertiary = Color(0xFF9B9EA5);

  static const border = Color(0xFFEEF0F3);
  static const borderStrong = Color(0xFFE0E3E6);
  static const shadow = Color(0x0F17191E);
}

/// The status vocabulary, kept deliberately apart from [AppColors].
///
/// Brand colours answer "whose app is this?" -- the red on a primary button,
/// the brand bar, a selected chip. Status colours answer "what state is this
/// row in?". The two vocabularies used to overlap: `confirmed` and every
/// in-progress status wore [AppColors.primary], the same red as the buttons
/// beside them, and some screens used that same red for a *failure*. A badge
/// was therefore indistinguishable from a control, and "confirmed" read as
/// chrome rather than as a state.
///
/// So: nothing here is a brand colour, and no brand colour is ever used to
/// mean a status. Each state carries a strong foreground meant for text and
/// icons (>= 4.5:1 on both white and its own tint, so it passes WCAG AA in a
/// pill or on the pale grey background) and a pale tint for the pill
/// behind it.
class AppStatusColors {
  /// Success / completed (`delivered`, `completed`, `verified`).
  ///
  /// A forest green rather than the brand [AppColors.accent], which is an accent
  /// used for pickup counts and quiet chrome. Reusing teal for "done" is what
  /// made a teal decoration read as a delivered badge.
  static const success = Color(0xFF0F7A42);
  static const successTint = Color(0xFFE4F4EA);

  /// Confirmed / accepted -- settled but not finished.
  ///
  /// The key fix: this was the brand red. Blue reads as an acknowledgement
  /// rather than as an alarm or a button, and shares no hue with the palette's
  /// red, green or amber.
  static const confirmed = Color(0xFF2154B0);
  static const confirmedTint = Color(0xFFE6EDFA);

  /// In progress / under way (`batched` through `out_for_delivery`).
  ///
  /// An ochre: the same family the app already used for "still moving", but
  /// muted and brown-leaning so it does not collide with the hotter orange of
  /// [warning] next to it in a list. The icon separates them as well.
  static const inProgress = Color(0xFF8A5A12);
  static const inProgressTint = Color(0xFFF8F0E1);

  /// Warning / retryable failure (`failed_attempt`, `rescheduled`).
  ///
  /// A burnt orange, brighter and redder than [inProgress]: something went
  /// wrong but the delivery is still alive.
  static const warning = Color(0xFFB23D09);
  static const warningTint = Color(0xFFFDECE0);

  /// Error / terminal failure (`returned_to_sender`, `suspended`).
  ///
  /// Deliberately not [AppColors.primary]. The brand red is a light, warm
  /// #D33F49 that sits under every primary button; an error painted in it
  /// looks tappable. This is darker and shifted toward magenta, so it reads as
  /// an outcome rather than as a control even at pill size.
  static const error = Color(0xFF9F1239);
  static const errorTint = Color(0xFFF8E2E8);

  /// Neutral / cancelled / inactive -- nothing is wrong, nothing is happening.
  static const neutral = Color(0xFF555B66);
  static const neutralTint = Color(0xFFEEF0F3);

  /// Pending / awaiting someone else (`order_placed`, pending approval).
  ///
  /// A muted slate: waiting is not a warning, and amber made every new booking
  /// look like a problem.
  static const pending = Color(0xFF475569);
  static const pendingTint = Color(0xFFE9EDF2);
}

class AppSpacing {
  static const xxs = 4.0;
  static const xs = 8.0;
  static const sm = 12.0;
  static const md = 16.0;
  static const lg = 24.0;
  static const xl = 32.0;
}

class AppRadii {
  static const sm = Radius.circular(12);
  static const md = Radius.circular(14);
  static const lg = Radius.circular(24);

  /// Status pills and small tags: a rounded rectangle, not a capsule.
  static const pill = Radius.circular(8);
}
