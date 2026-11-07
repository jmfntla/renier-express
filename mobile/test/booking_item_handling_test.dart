import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/models/app_models.dart';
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
  test('weight labels show small parcels in grams', () {
    expect(const ItemHandling(weightKg: 0.85).weightLabel, '850 g');
    expect(const ItemHandling(weightKg: 0.015).weightLabel, '15 g');
    expect(const ItemHandling(weightKg: 1.5).weightLabel, '1.5 kg');
    expect(const ItemHandling(weightKg: 2).weightLabel, '2 kg');
  });
  test('weight conversion and unit validation', () {
    expect(weightKgFrom('850', WeightUnit.g), 0.85);
    expect(weightKgFrom('15', WeightUnit.g), 0.015);
    expect(weightKgFrom('1.255', WeightUnit.kg), 1.255);
    expect(weightKgFrom('junk', WeightUnit.g), isNull);
    for (final entry in {'2001': 'Weight can be at most 2000 g.', '9': 'Weight must be at least 10 g.', '15.5': 'Weight must be a whole number of grams.'}.entries) {
      expect(Validators.parcelMeasurement(entry.key, label: 'Weight', isWeight: true, weightUnit: WeightUnit.g), entry.value);
    }
    expect(Validators.parcelMeasurement('850', label: 'Weight', isWeight: true, weightUnit: WeightUnit.g), isNull);
    expect(Validators.parcelMeasurement('1.2555', label: 'Weight', isWeight: true), 'Weight must have at most 3 decimal places.');
  });
  testWidgets('weight unit change leaves empty dimensions unvalidated', (tester) async {
    await _pumpParcel(tester);
    for (final key in [TestKeys.bookingItemLength, TestKeys.bookingItemWidth, TestKeys.bookingItemHeight]) {
      expect(tester.widget<TextFormField>(find.byKey(key)).controller?.text, isEmpty);
    }
    await enterBooking(tester, TestKeys.bookingItemWeight, '0.85');
    tester.view.physicalSize = const Size(360, 640);
    await tester.pumpAndSettle();
    final toggle = find.byKey(TestKeys.bookingItemWeightUnit);
    await tester.ensureVisible(toggle);
    await tester.tap(find.descendant(of: toggle, matching: find.text('g')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextFormField>(find.byKey(TestKeys.bookingItemWeight)).controller?.text, '850');
    expect(
      tester.widget<TextField>(find.descendant(
        of: find.byKey(TestKeys.bookingItemWeight),
        matching: find.byType(TextField),
      )).keyboardType,
      TextInputType.number,
    );
    expect(find.text('Weight unit'), findsOneWidget);
    expect(find.byWidgetPredicate((widget) => widget is Semantics && widget.properties.label == 'Weight unit'), findsOneWidget);
    expect(tester.getTopLeft(toggle).dy, lessThan(tester.getTopLeft(find.byKey(TestKeys.bookingItemWeight)).dy));
    expect(tester.takeException(), isNull);
    expect(find.text('Length is required.'), findsNothing);
    expect(find.text('Width is required.'), findsNothing);
    expect(find.text('Height is required.'), findsNothing);
  });
  testWidgets('weight toggle converts and revalidates', (tester) async {
    await _pumpParcel(tester);
    await enterBooking(tester, TestKeys.bookingItemWeight, '1.5');
    final toggle = find.byKey(TestKeys.bookingItemWeightUnit);
    await tester.ensureVisible(toggle);
    await tester.tap(find.descendant(of: toggle, matching: find.text('g')));
    await tester.pumpAndSettle();
    expect(find.text('Weight (g) *'), findsOneWidget);
    expect(tester.widget<TextFormField>(find.byKey(TestKeys.bookingItemWeight)).controller?.text, '1500');
    await enterBooking(tester, TestKeys.bookingItemWeight, '2001');
    expect(find.text('Weight can be at most 2000 g.'), findsOneWidget);
    await enterBooking(tester, TestKeys.bookingItemWeight, '15');
    await tester.tap(find.descendant(of: toggle, matching: find.text('kg')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextFormField>(find.byKey(TestKeys.bookingItemWeight)).controller?.text, '0.015');
    final controller = tester.widget<TextFormField>(find.byKey(TestKeys.bookingItemWeight)).controller!;
    controller.text = 'junk';
    await tester.tap(find.descendant(of: toggle, matching: find.text('g')));
    await tester.pumpAndSettle();
    expect(controller.text, isEmpty);
    await tester.tap(find.descendant(of: toggle, matching: find.text('kg')));
    await tester.pumpAndSettle();
    expect(controller.text, isEmpty);
  });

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
      for (final value in ['0', '-1', '0.001', '2.01', 'Infinity', '1.2345']) {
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
      await enterBooking(tester, TestKeys.bookingItemWeight, '1.2555');
      expect(
        tester
            .widget<TextFormField>(find.byKey(TestKeys.bookingItemWeight))
            .controller
            ?.text,
        '1.25',
      );
      await enterBooking(tester, TestKeys.bookingItemWeight, '1.255');
      expect(tester.widget<TextFormField>(find.byKey(TestKeys.bookingItemWeight)).controller?.text, '1.255');
    },
  );
}
