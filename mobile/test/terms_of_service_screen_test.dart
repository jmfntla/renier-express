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
    expect(find.text('Version 11 November 2026'), findsOneWidget);
    expect(find.text('10. Contact'), findsOneWidget);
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
      '8. Your Account and Data',
      '9. Changes to Terms',
      '10. Contact',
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

  testWidgets('terms explain export, deletion and explicit re-acceptance', (
    tester,
  ) async {
    await _pumpLegalPage(tester, const TermsOfServiceScreen());
    for (final text in [
      'You can download a copy of your data from Download my data '
          'in your Profile.',
      'You can ask for your account to be deleted from Delete account '
          'in your Profile. An administrator reviews each request '
          'within 30 days.',
      'How we collect, use and keep personal data is explained in '
          'the Privacy Policy.',
      'We may update these Terms of Service. When the changes are '
          'significant, the app will ask you to read and accept the '
          'new version before you continue.',
    ]) {
      expect(find.text(text), findsOneWidget);
    }
  });

  testWidgets('privacy explains processors, retention and data rights', (
    tester,
  ) async {
    await _pumpLegalPage(tester, const PrivacyPolicyScreen());
    for (final heading in [
      'Photos and signatures', 'Recipient details', 'Service Providers',
      'How Long We Keep Data', 'A copy of your data',
      'Questions and complaints',
    ]) {
      expect(find.text(heading), findsOneWidget);
    }
    expect(find.textContaining('Cloudflare R2'), findsOneWidget);
    expect(find.textContaining('public OSRM routing service'), findsOneWidget);
    expect(find.textContaining('deleted after 48 hours'), findsNWidgets(2));
    expect(find.textContaining('Data Privacy Act requires.'), findsOneWidget);
    expect(
      find.text(
        'We keep personal data only as long as we need it to deliver your '
        'bookings and to meet legal, tax and accounting requirements. '
        'Booking and payment records are kept as Philippine tax rules '
        'require. When an older completed booking is cleaned up, the '
        "recipient's name, contact number, addresses, item description and "
        'notes are removed from it and kept in an encrypted archive with no '
        'end date, so we can handle disputes and legal requests. Only '
        'administrators can open the archive, one booking at a time, and '
        'every opening is recorded. Delivery photos and signatures are '
        'deleted, not archived. Rider location history is deleted after 48 '
        'hours.',
      ),
      findsOneWidget,
    );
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
    expect(find.text('Version 11 November 2026'), findsOneWidget);
    expect(
      find.text(
        'This Privacy Policy may be updated from time to time. '
        'Significant changes will be shown in the app for acceptance.',
      ),
      findsOneWidget,
    );
  });
}
