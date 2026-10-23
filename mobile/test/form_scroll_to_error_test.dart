import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/screens/member/create_booking_screen.dart';
import 'booking_test_support.dart';

void _expectInsideViewport(WidgetTester tester, Finder field) {
  final rect = tester.getRect(field);
  final viewport = tester.getRect(
    find
        .ancestor(of: field, matching: find.byType(SingleChildScrollView))
        .first,
  );
  expect(rect.top, greaterThanOrEqualTo(viewport.top));
  expect(rect.bottom, lessThanOrEqualTo(viewport.bottom));
}

void main() {
  testWidgets(
    'Next on empty Addresses scrolls its first invalid field into view',
    (tester) async {
      // Deliberately keep the default 800x600 viewport: a tall one hides the bug.
      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: CreateBookingScreen())),
      );
      await tester.pumpAndSettle();
      final first = find.byKey(TestKeys.bookingSenderName);
      await tapBooking(tester, TestKeys.bookingNext);
      expect(tester.state<FormFieldState<String>>(first).hasError, isTrue);
      _expectInsideViewport(tester, first);
      expect(find.text('Step 1 of 4: Addresses'), findsOneWidget);
      expect(find.text('Length is required.'), findsNothing);
    },
  );

  testWidgets('Next on empty Parcel scrolls to its first invalid field', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(child: MaterialApp(home: CreateBookingScreen())),
    );
    await tester.pumpAndSettle();
    await reachBookingParcel(tester);
    // Start near the bottom so merely keeping the stage's initial position
    // cannot satisfy the visibility assertion.
    await tester.ensureVisible(find.byKey(TestKeys.bookingCodToggle));
    await tester.pumpAndSettle();
    await tapBooking(tester, TestKeys.bookingNext);
    final first = find.byKey(TestKeys.bookingItemDescription);
    expect(tester.state<FormFieldState<String>>(first).hasError, isTrue);
    _expectInsideViewport(tester, first);
    expect(find.text('Step 2 of 4: Parcel'), findsOneWidget);
    expect(find.text('Sender name is required'), findsNothing);
  });

  testWidgets(
    'Next on Parcel scrolls to its only lower error with the keyboard open',
    (tester) async {
      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: CreateBookingScreen())),
      );
      await tester.pumpAndSettle();
      await reachBookingParcel(tester);
      await fillBookingParcel(tester);
      final lower = find.byKey(TestKeys.bookingItemWeight);
      await enterBooking(tester, TestKeys.bookingItemWeight, '3');
      final lowerState = tester.state<FormFieldState<String>>(lower);
      // An open keyboard reduces the viewport without changing its default
      // 800x600 size; the invalid field and its error must still be visible.
      tester.view.viewInsets = const FakeViewPadding(bottom: 200);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      await tapBooking(tester, TestKeys.bookingNext);
      expect(lowerState.hasError, isTrue);
      final invalidFields = find
          .byWidgetPredicate((widget) => widget is FormField)
          .evaluate()
          .where(
            (element) =>
                ((element as StatefulElement).state as FormFieldState).hasError,
          );
      expect(invalidFields, hasLength(1));
      expect(find.text('Step 2 of 4: Parcel'), findsOneWidget);
      expect(find.text('Weight can be at most 2 kg.'), findsOneWidget);
      expect(find.text('Sender name is required'), findsNothing);
      expect(find.text('Item description is required'), findsNothing);
      _expectInsideViewport(tester, lower);
      expect(
        tester.getRect(find.byKey(TestKeys.bookingItemDescription)).bottom,
        lessThan(
          tester
              .getTopLeft(
                find
                    .ancestor(
                      of: lower,
                      matching: find.byType(SingleChildScrollView),
                    )
                    .first,
              )
              .dy,
        ),
      );
    },
  );
}
