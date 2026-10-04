import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'simulated_clock.dart';

const Duration _philippineOffset = Duration(hours: 8);

DateTime _toPhilippineWallClock(DateTime instant) {
  final utc = instant.isUtc ? instant : instant.toUtc();
  final shifted = utc.add(_philippineOffset);
  return DateTime(
    shifted.year,
    shifted.month,
    shifted.day,
    shifted.hour,
    shifted.minute,
    shifted.second,
    shifted.millisecond,
    shifted.microsecond,
  );
}

/// Philippine wall-clock "now", from [SimulatedClock] rather than the device.
///
/// Everything date-shaped in the app funnels through here or
/// [philippineToday], which is what makes the staging control panel's clock
/// visible in the UI at all. Against a backend with simulation off the offset
/// is zero and this is the device clock.
DateTime philippineNow() => _toPhilippineWallClock(SimulatedClock.now());

DateTime philippineToday() {
  final now = philippineNow();
  return DateTime(now.year, now.month, now.day);
}

/// Time-of-day greeting for a Philippine wall-clock time.
///
/// [wallClock] must already be Philippine wall-clock — pass nothing to greet
/// for [philippineNow], or pass a value from [philippineNow] / a picker.
///
/// Cut-offs, matching how the office reads the day:
///   00:00-11:59 -> Good morning
///   12:00-17:59 -> Good afternoon
///   18:00-23:59 -> Good evening
String philippineGreeting([DateTime? wallClock]) {
  final hour = (wallClock ?? philippineNow()).hour;
  if (hour < 12) {
    return 'Good morning';
  }
  if (hour < 18) {
    return 'Good afternoon';
  }
  return 'Good evening';
}

DateTime addPhilippineDays(DateTime date, int days) {
  return DateTime(date.year, date.month, date.day + days);
}

String philippineDateKey(DateTime date) {
  return DateFormat('yyyy-MM-dd').format(date);
}

DateTime? parsePhilippineDisplayDateTime(String? raw) {
  if (raw == null) {
    return null;
  }
  final normalized = raw.trim();
  if (normalized.isEmpty) {
    return null;
  }

  final parsed = DateTime.tryParse(normalized);
  if (parsed == null) {
    return null;
  }

  if (!normalized.contains('T')) {
    return DateTime(parsed.year, parsed.month, parsed.day);
  }
  return _toPhilippineWallClock(parsed);
}

String formatPhilippineRaw(String? raw, String pattern, {String? fallback}) {
  final parsed = parsePhilippineDisplayDateTime(raw);
  if (parsed == null) {
    return fallback ?? (raw ?? '');
  }
  return DateFormat(pattern).format(parsed);
}

String formatPhilippineDateTime(DateTime instant, String pattern) {
  return DateFormat(pattern).format(_toPhilippineWallClock(instant));
}

String formatPhilippineCalendarDate(DateTime date, String pattern) {
  return DateFormat(pattern).format(date);
}

bool isSamePhilippineDay(DateTime instant, DateTime otherInstant) {
  final left = _toPhilippineWallClock(instant);
  final right = _toPhilippineWallClock(otherInstant);
  return left.year == right.year &&
      left.month == right.month &&
      left.day == right.day;
}

DateTime philippineDateOnly(DateTime instant) {
  final value = _toPhilippineWallClock(instant);
  return DateUtils.dateOnly(value);
}
