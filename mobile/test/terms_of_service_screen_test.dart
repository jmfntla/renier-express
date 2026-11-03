import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:renier_express/screens/common/support_screens.dart';
import 'package:renier_express/screens/common/terms_of_service_screen.dart';
import 'package:renier_express/widgets/app_ui.dart';

// Match the legal date regardless of punctuation or capitalization.
bool _showsLastUpdated(Widget widget) =>
    widget is Text &&
    RegExp('last updated', caseSensitive: false).hasMatch(widget.data ?? '');

// Inline lists cannot give wrapped items their own hanging indent.
bool _containsInlineBullets(Widget widget) =>
    widget is Text &&
    RegExp(r'\u2022[^\n]*\n\u2022').hasMatch(widget.data ?? '');

Future<void> _pumpLegalPage(WidgetTester tester, Widget screen) async {
  // Keep phone-width wrapping while building the entire scrolling document,
  // including the dates and cards that would otherwise sit below the fold.
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(360, 12000);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(MaterialApp(home: screen));
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

void main() {
  testWidgets('does not show a Last updated date', (tester) async {
    await _pumpLegalPage(tester, const TermsOfServiceScreen());

    expect(find.byWidgetPredicate(_showsLastUpdated), findsNothing);
    expect(find.text('9. Contact'), findsOneWidget);
  });

  testWidgets('renders every section as a numbered heading in order', (
    tester,
  ) async {
    await _pumpLegalPage(tester, const TermsOfServiceScreen());

    const headings = [
      '1. Acceptance of Terms',
      '2. Eligibility',
      '3. Booking Policy',
      '4. Payments & Fees',
      '5. Sender Responsibilities',
      '6. Limitation of Liability',
      '7. Account Suspension & Termination',
      '8. Changes to Terms',
      '9. Contact',
    ];
    var previousY = -1.0;
    for (final heading in headings) {
      final finder = find.text(heading);
      expect(finder, findsOneWidget);
      final y = tester.getTopLeft(finder).dy;
      expect(y, greaterThan(previousY));
      previousY = y;
    }
  });

  testWidgets('renders bullet items as separate widgets, not inline glyphs', (
    tester,
  ) async {
    await _pumpLegalPage(tester, const TermsOfServiceScreen());

    expect(find.byWidgetPredicate(_containsInlineBullets), findsNothing);
    const bookingItems = [
      'Bookings for next-day delivery must be placed before the daily cutoff time shown on the booking form (Philippine time).',
      'Same-day bookings are accepted subject to rider availability.',
      'Bookings outside our service area will not be accepted.',
      'Once a booking is assigned to a batch or picked up by a rider, cancellation is no longer possible.',
    ];
    final rows = <Element>{};
    for (final item in bookingItems) {
      final text = find.text(item);
      expect(text, findsOneWidget);
      final row = find.ancestor(of: text, matching: find.byType(Row)).first;
      expect(row, findsOneWidget);
      expect(
        find.descendant(of: row, matching: find.text('\u2022')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.descendant(of: row, matching: find.byType(Expanded)),
          matching: text,
        ),
        findsOneWidget,
      );
      rows.add(row.evaluate().single);
    }
    expect(rows, hasLength(4));
  });

  testWidgets('legal fees are shown on the booking form', (tester) async {
    await _pumpLegalPage(tester, const TermsOfServiceScreen());
    expect(
      find.text(
        'A flat delivery fee applies to each booking regardless of distance within the service area. The booking form shows the current fee before you confirm.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('PHP 100'), findsNothing);
  });

  testWidgets('FAQs explain current booking, acceptance, and reset flows', (
    tester,
  ) async {
    await _pumpLegalPage(tester, const HelpFaqsScreen());
    for (final text in [
      'Select Book a delivery on Home.',
      'before the daily cutoff shown on the booking form',
      'The rider has 10 minutes to accept.',
      'If the rider declines or does not answer, your pickup moves to the next day.',
      'Bookings can be cancelled before they are assigned to a batch. Once a rider has picked up your package, cancellation is no longer possible.',
      'We email a 6-digit code to your account email.',
      'Enter it with your new password within 10 minutes.',
    ]) {
      expect(find.textContaining(text), findsOneWidget);
    }
    expect(
      find.textContaining('current fee before you confirm'),
      findsOneWidget,
    );
    expect(find.textContaining('PHP 100'), findsNothing);
    expect(find.textContaining('30 minutes'), findsNothing);
    expect(find.textContaining('8:00 PM'), findsNothing);
  });

  testWidgets('does not wrap sections in per-section cards', (tester) async {
    await _pumpLegalPage(tester, const TermsOfServiceScreen());

    expect(find.byType(SurfaceCard).evaluate().length, lessThanOrEqualTo(1));
  });

  testWidgets('privacy policy does not show a Last updated date', (
    tester,
  ) async {
    await _pumpLegalPage(tester, const PrivacyPolicyScreen());

    expect(find.text('Policy updates'), findsOneWidget);
    expect(find.byWidgetPredicate(_showsLastUpdated), findsNothing);
    expect(
      find.text(
        'This Privacy Policy may be updated from time to time. Significant changes will be announced in a notification.',
      ),
      findsOneWidget,
    );
  });
}
