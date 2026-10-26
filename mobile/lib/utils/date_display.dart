import 'package:intl/intl.dart';

import 'simulated_clock.dart';

/// Display dates in the device's local time, using the app's English formats.
String formatShortDate(DateTime value) =>
    DateFormat('MMM d', 'en_US').format(value.toLocal());

String formatWeekdayDate(DateTime value) =>
    DateFormat('EEE, MMM d', 'en_US').format(value.toLocal());

String formatTime(DateTime value) =>
    DateFormat('h:mm a', 'en_US').format(value.toLocal());

String formatDateTime(DateTime value) =>
    DateFormat('MMM d, h:mm a', 'en_US').format(value.toLocal());

String formatCardTimestamp(DateTime value, {DateTime? now}) {
  final local = value.toLocal();
  final current = (now ?? SimulatedClock.now()).toLocal();
  final today = DateTime(current.year, current.month, current.day);
  final date = DateTime(local.year, local.month, local.day);
  if (date == today) {
    return 'Today, ${formatTime(local)}';
  }
  // Calendar arithmetic also works across daylight-saving changes.
  if (date == DateTime(today.year, today.month, today.day - 1)) {
    return 'Yesterday, ${formatTime(local)}';
  }
  return formatDateTime(local);
}
