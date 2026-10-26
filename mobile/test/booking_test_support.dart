import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/screens/member/address_picker_screen.dart';
import 'package:renier_express/services/places_service.dart';

Future<void> tapBooking(WidgetTester tester, Key key) async {
  final finder = find.byKey(key);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> enterBooking(WidgetTester tester, Key key, String value) async {
  final finder = find.byKey(key);
  await tester.ensureVisible(finder);
  await tester.enterText(finder, value);
  await tester.pumpAndSettle();
}

/// Exercise the real map navigation contract without making geocoding requests.
Future<void> pickBookingAddress(
  WidgetTester tester, {
  required bool pickup,
}) async {
  await tapBooking(
    tester,
    pickup ? TestKeys.bookingPickupAddress : TestKeys.bookingDropoffAddress,
  );
  Navigator.of(tester.element(find.byType(AddressPickerScreen))).pop(
    AddressSelection(
      address: pickup
          ? '123 Valero Street, Makati'
          : '456 Ayala Avenue, Makati',
      latitude: pickup ? 14.55 : 14.56,
      longitude: pickup ? 121.02 : 121.03,
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> fillBookingAddresses(WidgetTester tester) async {
  await enterBooking(tester, TestKeys.bookingSenderName, 'Juan Dela Cruz');
  await enterBooking(tester, TestKeys.bookingSenderContact, '09171234567');
  await pickBookingAddress(tester, pickup: true);
  await enterBooking(tester, TestKeys.bookingRecipientName, 'Maria Santos');
  await enterBooking(tester, TestKeys.bookingRecipientContact, '09181234567');
  await pickBookingAddress(tester, pickup: false);
}

Future<void> reachBookingParcel(WidgetTester tester) async {
  await fillBookingAddresses(tester);
  await tapBooking(tester, TestKeys.bookingNext);
  expect(find.text('Step 2 of 4: Parcel'), findsOneWidget);
}

Future<void> fillBookingParcel(WidgetTester tester) async {
  await enterBooking(tester, TestKeys.bookingItemDescription, 'Boxed cars');
  await enterBooking(tester, TestKeys.bookingItemLength, '30');
  await enterBooking(tester, TestKeys.bookingItemWidth, '20');
  await enterBooking(tester, TestKeys.bookingItemHeight, '15');
  await enterBooking(tester, TestKeys.bookingItemWeight, '1.5');
}

Future<void> reachBookingReview(WidgetTester tester) async {
  await reachBookingParcel(tester);
  await fillBookingParcel(tester);
  await tapBooking(tester, TestKeys.bookingNext);
  expect(find.text('Step 3 of 4: Schedule'), findsOneWidget);
  await tapBooking(tester, TestKeys.bookingNext);
  expect(find.text('Step 4 of 4: Review'), findsOneWidget);
}
