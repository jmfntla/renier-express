import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:renier_express/utils/date_display.dart';
import 'package:renier_express/utils/simulated_clock.dart';

void main() {
  final date = DateTime(2025, 10, 2, 10, 25);
  final now = DateTime(2025, 10, 3, 12);

  test('uses the four exact English date and time forms', () {
    expect(formatShortDate(date), 'Oct 2');
    expect(formatWeekdayDate(date), 'Thu, Oct 2');
    expect(formatTime(date), '10:25 AM');
    expect(formatDateTime(date), 'Oct 2, 10:25 AM');
  });

  test('uses local time when passed a UTC instant', () {
    expect(formatShortDate(date.toUtc()), 'Oct 2');
    expect(formatWeekdayDate(date.toUtc()), 'Thu, Oct 2');
    expect(formatTime(date.toUtc()), '10:25 AM');
    expect(formatDateTime(date.toUtc()), 'Oct 2, 10:25 AM');
    expect(
      formatCardTimestamp(date.toUtc(), now: now.toUtc()),
      'Yesterday, 10:25 AM',
    );
  });

  test('keeps the English forms when the default locale differs', () {
    final previous = Intl.defaultLocale;
    addTearDown(() => Intl.defaultLocale = previous);
    Intl.defaultLocale = 'fr';
    expect(formatShortDate(date), 'Oct 2');
    expect(formatWeekdayDate(date), 'Thu, Oct 2');
    expect(formatTime(date), '10:25 AM');
    expect(formatDateTime(date), 'Oct 2, 10:25 AM');
  });

  test('formats today, yesterday and older card timestamps', () {
    expect(
      formatCardTimestamp(DateTime(2025, 10, 3, 10, 12), now: now),
      'Today, 10:12 AM',
    );
    expect(
      formatCardTimestamp(DateTime(2025, 10, 2, 11, 5), now: now),
      'Yesterday, 11:05 AM',
    );
    expect(
      formatCardTimestamp(DateTime(2025, 10, 1, 16, 10), now: now),
      'Oct 1, 4:10 PM',
    );
  });

  test('uses calendar days across midnight and year boundaries', () {
    expect(
      formatCardTimestamp(
        DateTime(2025, 12, 31, 23, 59),
        now: DateTime(2026, 1, 1, 0, 1),
      ),
      'Yesterday, 11:59 PM',
    );
    expect(
      formatCardTimestamp(
        DateTime(2025, 10, 1, 0, 1),
        now: DateTime(2025, 10, 2, 23, 59),
      ),
      'Yesterday, 12:01 AM',
    );
  });

  test('formats noon, midnight and future dates without relative labels', () {
    expect(formatTime(DateTime(2025, 10, 2)), '12:00 AM');
    expect(formatTime(DateTime(2025, 10, 2, 12)), '12:00 PM');
    expect(
      formatCardTimestamp(DateTime(2025, 10, 4, 9), now: now),
      'Oct 4, 9:00 AM',
    );
  });

  test('defaults to the simulated app clock', () {
    addTearDown(SimulatedClock.reset);
    SimulatedClock.adopt(const Duration(days: 20));
    final current = SimulatedClock.now().toLocal();
    final timestamp = DateTime(
      current.year,
      current.month,
      current.day,
      10,
      12,
    );
    expect(formatCardTimestamp(timestamp), 'Today, 10:12 AM');
  });
}
