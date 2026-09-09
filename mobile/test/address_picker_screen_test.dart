import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/screens/member/address_picker_screen.dart';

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
}
