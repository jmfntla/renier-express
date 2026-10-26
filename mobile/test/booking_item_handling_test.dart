import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/screens/member/create_booking_screen.dart';
import 'package:renier_express/utils/validators.dart';

import 'booking_test_support.dart';

Future<void> _pumpParcel(WidgetTester tester) async {
  tester.view.physicalSize = const Size(600, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    const ProviderScope(child: MaterialApp(home: CreateBookingScreen())),
  );
  await tester.pumpAndSettle();
  await reachBookingParcel(tester);
}

void main() {
  group('required parcel measurements', () {
    test('requires each field, including whitespace-only input', () {
      for (final label in ['Length', 'Width', 'Height', 'Weight']) {
        for (final value in [null, '', '  ']) {
          expect(
            Validators.parcelMeasurement(
              value,
              label: label,
              isWeight: label == 'Weight',
            ),
            '$label is required.',
          );
        }
      }
    });

    test('enforces limits, minimums and two decimal places', () {
      for (final value in ['0', '-1', '0.09', '101', 'NaN', '1.234']) {
        expect(Validators.parcelMeasurement(value, label: 'Length'), isNotNull);
      }
      for (final value in ['0.1', '.5', '30.25', '100', '100.']) {
        expect(Validators.parcelMeasurement(value, label: 'Length'), isNull);
      }
      for (final value in ['0', '-1', '0.001', '2.01', 'Infinity', '1.234']) {
        expect(
          Validators.parcelMeasurement(value, label: 'Weight', isWeight: true),
          isNotNull,
        );
      }
      for (final value in ['0.01', '1.5', '2']) {
        expect(
          Validators.parcelMeasurement(value, label: 'Weight', isWeight: true),
          isNull,
        );
      }
    });
  });

  testWidgets('parcel labels, limits and handling controls remain accessible', (
    tester,
  ) async {
    await _pumpParcel(tester);
    expect(find.text('Max 100 x 100 x 100 cm, up to 2 kg'), findsOneWidget);
    for (final label in [
      'Length (cm) *',
      'Width (cm) *',
      'Height (cm) *',
      'Weight (kg) *',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('Special Handling (optional)'), findsOneWidget);
    expect(find.text('Perishable'), findsNothing);
    final description = find.descendant(
      of: find.byKey(TestKeys.bookingItemDescription),
      matching: find.byType(TextField),
    );
    expect(
      tester.widget<TextField>(description).decoration?.helperText,
      isNull,
    );
    final chip = find.byKey(TestKeys.bookingFragileToggle);
    expect(tester.widget<FilterChip>(chip).selected, isFalse);
    await tapBooking(tester, TestKeys.bookingFragileToggle);
    expect(tester.widget<FilterChip>(chip).selected, isTrue);
    await tapBooking(tester, TestKeys.bookingFragileToggle);
    expect(tester.widget<FilterChip>(chip).selected, isFalse);
    expect(
      tester
          .widget<SwitchListTile>(find.byKey(TestKeys.bookingCodToggle))
          .subtitle,
      isNull,
    );
  });

  testWidgets(
    'Next rejects missing and oversized measurements; boundary values pass',
    (tester) async {
      await _pumpParcel(tester);
      await tapBooking(tester, TestKeys.bookingNext);
      for (final label in ['Length', 'Width', 'Height', 'Weight']) {
        expect(find.text('$label is required.'), findsOneWidget);
      }
      await fillBookingParcel(tester);
      await enterBooking(tester, TestKeys.bookingItemLength, '101');
      await enterBooking(tester, TestKeys.bookingItemWeight, '2.01');
      await tapBooking(tester, TestKeys.bookingNext);
      expect(find.text('Each side can be at most 100 cm.'), findsOneWidget);
      expect(find.text('Weight can be at most 2 kg.'), findsOneWidget);
      expect(find.text('Step 2 of 4: Parcel'), findsOneWidget);
      for (final key in [
        TestKeys.bookingItemLength,
        TestKeys.bookingItemWidth,
        TestKeys.bookingItemHeight,
      ]) {
        await enterBooking(tester, key, '100');
      }
      await enterBooking(tester, TestKeys.bookingItemWeight, '2');
      expect(find.text('Weight can be at most 2 kg.'), findsNothing);
      await tapBooking(tester, TestKeys.bookingNext);
      expect(find.text('Step 3 of 4: Schedule'), findsOneWidget);
    },
  );

  testWidgets(
    'the decimal formatter rejects extra dots and a third decimal place',
    (tester) async {
      await _pumpParcel(tester);
      await enterBooking(tester, TestKeys.bookingItemWeight, '1.25');
      await enterBooking(tester, TestKeys.bookingItemWeight, '1.2.5');
      expect(
        tester
            .widget<TextFormField>(find.byKey(TestKeys.bookingItemWeight))
            .controller
            ?.text,
        '1.25',
      );
      await enterBooking(tester, TestKeys.bookingItemWeight, '1.255');
      expect(
        tester
            .widget<TextFormField>(find.byKey(TestKeys.bookingItemWeight))
            .controller
            ?.text,
        '1.25',
      );
    },
  );
}
