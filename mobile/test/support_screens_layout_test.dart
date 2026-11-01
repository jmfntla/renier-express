import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:renier_express/screens/common/support_screens.dart';

// Phone width is the narrowest layout the app ships on, so every support card
// has to fit inside it without a RenderFlex overflow.
Future<void> _pumpAtPhoneWidth(
  WidgetTester tester,
  Widget screen, {
  double textScale = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 850);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
        child: screen,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('contact support lays out at phone width without overflowing', (
    tester,
  ) async {
    await _pumpAtPhoneWidth(tester, const ContactSupportScreen());

    // The business hours card is the one that used to overflow; assert it was
    // actually laid out so the test cannot pass by scrolling it out of view.
    expect(find.text('Sunday & Holidays'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('contact support survives a larger accessibility text size', (
    tester,
  ) async {
    await _pumpAtPhoneWidth(
      tester,
      const ContactSupportScreen(),
      textScale: 1.3,
    );

    expect(find.text('Monday \u2013 Friday'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
