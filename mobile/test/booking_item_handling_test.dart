import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/screens/member/create_booking_screen.dart';

/// The booking form's item-handling section: the fields a member uses to
/// declare what the parcel actually is, rather than describing it in a
/// sentence nobody downstream can act on.
GoRouter _router(Widget screen) {
  return GoRouter(
    routes: [
      GoRoute(path: '/', builder: (ctx, _) => screen),
      GoRoute(path: '/member', builder: (ctx, _) => const SizedBox()),
    ],
  );
}

Widget _wrap(Widget screen) {
  return ProviderScope(
    child: MaterialApp.router(routerConfig: _router(screen)),
  );
}

void _useTallViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(600, 3200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

Future<void> _enter(WidgetTester tester, Key key, String text) async {
  final field = find.byKey(key);
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
  await tester.enterText(field, text);
  await tester.pumpAndSettle();
}

void main() {
  group('CreateBookingScreen — field helper copy', () {
    testWidgets('item description field carries no helper sentence', (
      tester,
    ) async {
      _useTallViewport(tester);
      await tester.pumpWidget(_wrap(const CreateBookingScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Item Description *'), findsOneWidget);
      final field = find.descendant(
        of: find.byKey(TestKeys.bookingItemDescription),
        matching: find.byType(TextField),
      );
      expect(field, findsOneWidget);
      expect(tester.widget<TextField>(field).decoration?.helperText, isNull);
    });

    testWidgets('validation errors still render under the fields', (
      tester,
    ) async {
      _useTallViewport(tester);
      await tester.pumpWidget(_wrap(const CreateBookingScreen()));
      await tester.pumpAndSettle();
      await _enter(tester, TestKeys.bookingItemWeight, '150');

      expect(find.text('Weight cannot exceed 100 kg'), findsOneWidget);
      expect(find.text('Parcel Size & Weight'), findsOneWidget);
      final itemField = find.descendant(
        of: find.byKey(TestKeys.bookingItemDescription),
        matching: find.byType(TextField),
      );
      // Exercise the error slot in the same form whose redundant helpers were cut.
      expect(
        tester.widget<TextField>(itemField).decoration?.helperText,
        isNull,
      );
    });

    testWidgets('cash on delivery keeps its switch without a subtitle', (
      tester,
    ) async {
      _useTallViewport(tester);
      await tester.pumpWidget(_wrap(const CreateBookingScreen()));
      await tester.pumpAndSettle();

      final toggleFinder = find.widgetWithText(
        SwitchListTile,
        'Cash on Delivery',
      );
      final toggle = tester.widget<SwitchListTile>(toggleFinder);
      expect(toggle.subtitle, isNull);
      expect(find.text('Cash on Delivery'), findsOneWidget);
      final switchFinder = find.descendant(
        of: toggleFinder,
        matching: find.byType(Switch),
      );
      expect(switchFinder, findsOneWidget);
      expect(tester.widget<Switch>(switchFinder).value, isFalse);
      await tester.ensureVisible(toggleFinder);
      await tester.pumpAndSettle();
      await tester.tap(toggleFinder);
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(toggleFinder).value, isTrue);
    });
  });

  group('CreateBookingScreen — item handling', () {
    testWidgets('offers size, weight and the handling flags', (tester) async {
      _useTallViewport(tester);
      await tester.pumpWidget(_wrap(const CreateBookingScreen()));
      await tester.pumpAndSettle();

      expect(find.text('Parcel Size & Weight'), findsOneWidget);
      expect(find.text('Special Handling (optional)'), findsOneWidget);
      expect(find.byKey(TestKeys.bookingItemLength), findsOneWidget);
      expect(find.byKey(TestKeys.bookingItemWeight), findsOneWidget);
      expect(find.byKey(TestKeys.bookingFragileToggle), findsOneWidget);
      expect(find.byKey(TestKeys.bookingUprightToggle), findsOneWidget);
    });

    testWidgets('Special Handling does not offer Perishable', (tester) async {
      _useTallViewport(tester);
      await tester.pumpWidget(_wrap(const CreateBookingScreen()));
      await tester.pumpAndSettle();
      expect(find.text('Perishable'), findsNothing);
      expect(find.byKey(TestKeys.bookingFragileToggle), findsOneWidget);
      expect(find.byKey(TestKeys.bookingUprightToggle), findsOneWidget);
    });

    testWidgets('a handling flag can be turned on and off', (tester) async {
      _useTallViewport(tester);
      await tester.pumpWidget(_wrap(const CreateBookingScreen()));
      await tester.pumpAndSettle();

      final chip = find.byKey(TestKeys.bookingFragileToggle);
      await tester.ensureVisible(chip);
      await tester.pumpAndSettle();

      FilterChip current() => tester.widget<FilterChip>(chip);
      expect(current().selected, isFalse);

      await tester.tap(chip);
      await tester.pumpAndSettle();
      expect(current().selected, isTrue);

      await tester.tap(chip);
      await tester.pumpAndSettle();
      expect(current().selected, isFalse);
    });

    testWidgets('partial dimensions show one shared error until corrected', (
      tester,
    ) async {
      _useTallViewport(tester);
      await tester.pumpWidget(_wrap(const CreateBookingScreen()));
      await tester.pumpAndSettle();

      // Two sides out of three measure nothing, so a partly-sized parcel is
      // not a parcel the form should let through.
      await _enter(tester, TestKeys.bookingItemLength, '30');

      expect(find.text('Enter all three, or clear them all'), findsOneWidget);

      await _enter(tester, TestKeys.bookingItemWidth, '20');
      expect(find.text('Enter all three, or clear them all'), findsOneWidget);
      await _enter(tester, TestKeys.bookingItemHeight, '15');

      expect(find.text('Enter all three, or clear them all'), findsNothing);
      for (final key in [
        TestKeys.bookingItemLength,
        TestKeys.bookingItemWidth,
        TestKeys.bookingItemHeight,
      ]) {
        await _enter(tester, key, '');
      }
      expect(find.text('Enter all three, or clear them all'), findsNothing);
      await _enter(tester, TestKeys.bookingItemHeight, '15');
      expect(find.text('Enter all three, or clear them all'), findsOneWidget);
      await _enter(tester, TestKeys.bookingItemHeight, '');
      await _enter(tester, TestKeys.bookingItemWidth, '20');
      expect(find.text('Enter all three, or clear them all'), findsOneWidget);
    });

    testWidgets('dimension group reports one numeric error at a time', (
      tester,
    ) async {
      _useTallViewport(tester);
      await tester.pumpWidget(_wrap(const CreateBookingScreen()));
      await tester.pumpAndSettle();
      await _enter(tester, TestKeys.bookingItemLength, '0');
      await _enter(tester, TestKeys.bookingItemWidth, '301');
      await _enter(tester, TestKeys.bookingItemHeight, '0');

      expect(find.text('Length must be more than zero'), findsOneWidget);
      expect(find.text('Width cannot exceed 300 cm'), findsNothing);
      expect(find.text('Height must be more than zero'), findsNothing);
      expect(find.text('Enter all three, or clear them all'), findsNothing);
      final group = find.ancestor(
        of: find.byKey(TestKeys.bookingItemLength),
        matching: find.byType(FormField<void>),
      );
      expect(group, findsOneWidget);
      final groupState = tester.state<FormFieldState<void>>(group);
      expect(groupState.hasError, isTrue);
      for (final key in [
        TestKeys.bookingItemLength,
        TestKeys.bookingItemWidth,
        TestKeys.bookingItemHeight,
      ]) {
        final input = find.descendant(
          of: find.byKey(key),
          matching: find.byType(TextField),
        );
        expect(tester.widget<TextField>(input).decoration?.errorText, isNull);
      }

      await _enter(tester, TestKeys.bookingItemLength, '30');
      expect(find.text('Length must be more than zero'), findsNothing);
      expect(find.text('Width cannot exceed 300 cm'), findsOneWidget);
      await _enter(tester, TestKeys.bookingItemWidth, '20');
      expect(find.text('Width cannot exceed 300 cm'), findsNothing);
      expect(find.text('Height must be more than zero'), findsOneWidget);
      await _enter(tester, TestKeys.bookingItemHeight, '15');
      expect(find.text('Height must be more than zero'), findsNothing);
      expect(groupState.hasError, isFalse);
      expect(groupState.validate(), isTrue);
    });

    testWidgets('all three sides blank is accepted as undeclared', (
      tester,
    ) async {
      _useTallViewport(tester);
      await tester.pumpWidget(_wrap(const CreateBookingScreen()));
      await tester.pumpAndSettle();

      // Declaring nothing is a valid answer: a member without a tape measure
      // still gets to book.
      expect(find.text('Enter all three, or clear them all'), findsNothing);
    });

    testWidgets('an impossible measurement is refused', (tester) async {
      _useTallViewport(tester);
      await tester.pumpWidget(_wrap(const CreateBookingScreen()));
      await tester.pumpAndSettle();

      await _enter(tester, TestKeys.bookingItemWeight, '150');

      expect(find.text('Weight cannot exceed 100 kg'), findsOneWidget);

      await _enter(tester, TestKeys.bookingItemWeight, '2.5');

      expect(find.text('Weight cannot exceed 100 kg'), findsNothing);
    });

    testWidgets('the decimal formatter rejects a second decimal point', (
      tester,
    ) async {
      _useTallViewport(tester);
      await tester.pumpWidget(_wrap(const CreateBookingScreen()));
      await tester.pumpAndSettle();

      // The old character-by-character formatter let "12.3.4" through, which
      // then parsed as null and was sent as no weight at all.
      await _enter(tester, TestKeys.bookingItemWeight, '12.3');
      await _enter(tester, TestKeys.bookingItemWeight, '12.3.4');

      final field = tester.widget<TextFormField>(
        find.byKey(TestKeys.bookingItemWeight),
      );
      expect(field.controller?.text, '12.3');
    });
  });
}
