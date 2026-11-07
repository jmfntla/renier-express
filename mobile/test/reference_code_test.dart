import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/widgets/reference_code.dart';

void main() {
  testWidgets('copies the reference and shows success', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ReferenceCode(
            code: 'RE-20261107-0001',
            copyKey: TestKeys.bookingDetailReferenceCopy,
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(TestKeys.bookingDetailReferenceCopy));
    await tester.pumpAndSettle();
    expect(copied, 'RE-20261107-0001');
    expect(find.text('Reference copied'), findsOneWidget);
  });
  testWidgets('clipboard failure shows an error', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          throw PlatformException(code: 'clipboard_failed');
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: ReferenceCode(
            code: 'RE-20261107-0001',
            copyKey: TestKeys.bookingDetailReferenceCopy,
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(TestKeys.bookingDetailReferenceCopy));
    await tester.pumpAndSettle();
    expect(find.text('Could not copy the reference.'), findsOneWidget);
    expect(find.text('Reference copied'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('empty reference has no copy button', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ReferenceCode(code: '  ')));
    expect(find.byType(IconButton), findsNothing);
  });
}
