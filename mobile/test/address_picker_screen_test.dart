import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/screens/member/address_picker_screen.dart';
import 'package:renier_express/services/places_service.dart';

// Regression guards for the 2026-09-08 sweep:
//   F32 - the search field autofocused, so the map opened under the keyboard
//         with "Use GPS" / "Use Address" pushed off-screen.
//   F33 - the screen opened on the fallback pin with no reverse geocode, and
//         "Use Address" handed the caller a coordinate pair, which
//         create_booking_screen writes straight into the booking address.
//
// The Maps key is not configured under test, so the map renders its fallback
// and no network call is made; these cover focus and the confirm guard.

const _unnamedPinMessage =
    'Search for the address or move the pin so we can name this spot.';

Widget _wrap(Widget screen) {
  return ProviderScope(child: MaterialApp(home: screen));
}

AddressPickerScreen _picker({String initialAddress = ''}) {
  return AddressPickerScreen(
    title: 'Pickup Address',
    initialAddress: initialAddress,
    initialLatitude: 14.4081,
    initialLongitude: 121.0415,
  );
}

/// A tall viewport keeps the whole picker laid out in one pass; taps still go
/// through [WidgetTester.ensureVisible].
void _useTallViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(600, 2000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('F32: opening the picker does not raise the keyboard', (
    tester,
  ) async {
    _useTallViewport(tester);
    await tester.pumpWidget(_wrap(_picker()));
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(find.byKey(TestKeys.addressSearch));
    expect(field.autofocus, isFalse);

    final editable = tester.widget<EditableText>(
      find.descendant(
        of: find.byKey(TestKeys.addressSearch),
        matching: find.byType(EditableText),
      ),
    );
    expect(
      editable.focusNode.hasFocus,
      isFalse,
      reason: 'the keyboard must not open over the map',
    );
    expect(tester.testTextInput.isVisible, isFalse);
  });

  testWidgets('F33: "Use Address" refuses to return a coordinate pair', (
    tester,
  ) async {
    _useTallViewport(tester);
    await tester.pumpWidget(
      _wrap(_picker(initialAddress: '14.40810, 121.04150')),
    );
    await tester.pumpAndSettle();

    await _tap(tester, find.byKey(TestKeys.addressUseAddress));

    expect(find.text(_unnamedPinMessage), findsOneWidget);
    // Still on the picker: nothing was handed back to the booking form.
    expect(find.byKey(TestKeys.addressUseAddress), findsOneWidget);
  });

  testWidgets('F33: a named address still confirms', (tester) async {
    _useTallViewport(tester);
    await tester.pumpWidget(
      _wrap(_picker(initialAddress: '123 Valero St, Makati, Metro Manila')),
    );
    await tester.pumpAndSettle();

    await _tap(tester, find.byKey(TestKeys.addressUseAddress));

    expect(find.text('Address is required.'), findsNothing);
    expect(find.text(_unnamedPinMessage), findsNothing);
  });

  testWidgets('readout hides coordinates for a named or unnamed pin', (
    tester,
  ) async {
    _useTallViewport(tester);
    await tester.pumpWidget(_wrap(_picker()));
    await tester.pumpAndSettle();
    expect(find.text('Pinned location'), findsOneWidget);
    expect(find.text('14.40810, 121.04150'), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      _wrap(_picker(initialAddress: '14.40810, 121.04150')),
    );
    await tester.pumpAndSettle();
    expect(find.text('14.40810, 121.04150'), findsNothing);
    final search = tester.widget<TextField>(find.byKey(TestKeys.addressSearch));
    expect(search.controller!.text, isEmpty);
  });

  testWidgets('typing a nickname cannot confirm an unresolved pin', (
    tester,
  ) async {
    _useTallViewport(tester);
    await tester.pumpWidget(_wrap(_picker()));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(TestKeys.addressSearch),
      "JT's Apartment",
    );
    await tester.pumpAndSettle();
    await _tap(tester, find.byKey(TestKeys.addressUseAddress));
    expect(
      find.text('Choose a search result or pick the address on the map.'),
      findsOneWidget,
    );
    expect(find.text('Pinned location'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 400));
  });

  testWidgets('editing search text cannot rename an existing pin', (
    tester,
  ) async {
    _useTallViewport(tester);
    const original = '123 Valero Street, Makati';
    await tester.pumpWidget(_wrap(_picker(initialAddress: original)));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(TestKeys.addressSearch),
      'A different place',
    );
    await tester.pumpAndSettle();
    expect(find.text(original), findsOneWidget);
    await _tap(tester, find.byKey(TestKeys.addressUseAddress));
    expect(
      find.text('Choose a search result or pick the address on the map.'),
      findsOneWidget,
    );
    await tester.pump(const Duration(milliseconds: 400));
  });

  testWidgets(
    'named pin confirmation returns its actual address and coordinates',
    (tester) async {
      _useTallViewport(tester);
      AddressSelection? selection;
      await tester.pumpWidget(
        _wrap(
          Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                selection = await Navigator.of(context).push<AddressSelection>(
                  MaterialPageRoute(
                    builder: (_) =>
                        _picker(initialAddress: '123 Valero Street, Makati'),
                  ),
                );
              },
              child: const Text('Open picker'),
            ),
          ),
        ),
      );
      await _tap(tester, find.text('Open picker'));
      expect(find.text('14.40810, 121.04150'), findsNothing);
      await _tap(tester, find.byKey(TestKeys.addressUseAddress));
      expect(selection!.address, '123 Valero Street, Makati');
      expect(selection!.latitude, 14.4081);
      expect(selection!.longitude, 121.0415);
    },
  );

  testWidgets('zero coordinates cannot be confirmed', (tester) async {
    _useTallViewport(tester);
    await tester.pumpWidget(
      _wrap(
        const AddressPickerScreen(
          title: 'Pickup Address',
          initialAddress: '123 Valero Street, Makati',
          initialLatitude: 0,
          initialLongitude: 0,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _tap(tester, find.byKey(TestKeys.addressUseAddress));
    expect(
      find.text('Pick this address on the map before saving.'),
      findsOneWidget,
    );
    expect(find.byType(AddressPickerScreen), findsOneWidget);
  });
}
