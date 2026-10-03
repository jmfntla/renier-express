import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/screens/member/create_booking_screen.dart';
import 'package:renier_express/services/places_service.dart';

Future<void> _submit(WidgetTester tester) async {
  final submit = find.byKey(TestKeys.bookingSubmit);
  await tester.ensureVisible(submit);
  await tester.pumpAndSettle();
  await tester.tap(submit);
  await tester.pumpAndSettle();
}

void _expectInsideViewport(WidgetTester tester, Finder field) {
  final rect = tester.getRect(field);
  final viewport = tester.getRect(find.byType(Viewport).first);
  expect(rect.top, greaterThanOrEqualTo(viewport.top));
  expect(rect.bottom, lessThanOrEqualTo(viewport.bottom));
}

void main() {
  testWidgets(
    'submitting an empty booking form scrolls the first invalid field into view',
    (tester) async {
      // Deliberately keep the default 800x600 viewport: a tall one hides the bug.
      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: CreateBookingScreen())),
      );
      await tester.pumpAndSettle();
      final first = find.byType(TextFormField).first;
      await _submit(tester);
      expect(tester.state<FormFieldState<String>>(first).hasError, isTrue);
      _expectInsideViewport(tester, first);
    },
  );

  testWidgets(
    'an error only in a lower section scrolls down to it, not to the top',
    (tester) async {
      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: CreateBookingScreen())),
      );
      await tester.pumpAndSettle();
      Future<void> enter(Finder field, String value) async {
        await tester.ensureVisible(field);
        await tester.pumpAndSettle();
        await tester.enterText(field, value);
        await tester.pumpAndSettle();
      }

      Future<void> selectAddress(Key key, AddressSelection selection) async {
        final field = find.byKey(key);
        await tester.ensureVisible(field);
        await tester.pumpAndSettle();
        await tester.tap(field);
        await tester.pumpAndSettle();
        // Return a deterministic picker result, avoiding a platform map or a
        // geocoding request while exercising the booking's actual validators.
        tester
            .state<NavigatorState>(find.byType(Navigator).first)
            .pop(selection);
        await tester.pumpAndSettle();
      }

      await enter(find.byType(TextFormField).first, 'Juan Dela Cruz');
      await enter(find.byType(TextFormField).at(1), '09171234567');
      await selectAddress(
        TestKeys.bookingPickupAddress,
        const AddressSelection(
          address: '123 Valero Street, Makati',
          latitude: 14.5547,
          longitude: 121.0244,
        ),
      );
      await enter(find.byKey(TestKeys.bookingRecipientName), 'Ana Santos');
      await enter(find.byKey(TestKeys.bookingRecipientContact), '09171234568');
      await selectAddress(
        TestKeys.bookingDropoffAddress,
        const AddressSelection(
          address: '456 Ayala Avenue, Makati',
          latitude: 14.56,
          longitude: 121.03,
        ),
      );
      await enter(find.byKey(TestKeys.bookingItemDescription), 'Toy cars x5');
      final lower = find.byKey(TestKeys.bookingItemWeight);
      await enter(lower, '150');
      final lowerState = tester.state<FormFieldState<String>>(lower);
      // An open keyboard reduces the viewport without changing its default
      // 800x600 size; the invalid field and its error must still be visible.
      tester.view.viewInsets = const FakeViewPadding(bottom: 200);
      addTearDown(tester.view.resetViewInsets);
      await tester.pumpAndSettle();
      await _submit(tester);
      expect(lowerState.hasError, isTrue);
      final invalidFields = find
          .byWidgetPredicate((widget) => widget is FormField)
          .evaluate()
          .where(
            (element) =>
                ((element as StatefulElement).state as FormFieldState).hasError,
          );
      expect(invalidFields, hasLength(1));
      expect(find.text('Sender name is required'), findsNothing);
      expect(find.text('Item description is required'), findsNothing);
      _expectInsideViewport(tester, lower);
      expect(
        tester.getRect(find.byType(TextFormField).first).bottom,
        lessThan(0),
      );
    },
  );
}
