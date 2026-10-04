import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:renier_express/config/app_theme.dart';
import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/screens/member/create_booking_screen.dart';

import 'support/form_test_fonts.dart';

const _longError =
    'Sender name must start with a letter. Spaces, digits, '
    'apostrophes, hyphens and periods are allowed.';
const _longHelper =
    'Name the contents and the count so the rider can check the parcel.';

Future<void> _pumpField(WidgetTester tester, InputDecoration decoration) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      home: Scaffold(
        body: Center(
          child: SizedBox(width: 312, child: TextField(decoration: decoration)),
        ),
      ),
    ),
  );
  await tester.runAsync(() => GoogleFonts.pendingFonts());
  await tester.pumpAndSettle();
}

void _expectMultipleLines(WidgetTester tester, String message) {
  final finder = find.text(message);
  final text = tester.widget<Text>(finder);
  expect(text.maxLines, greaterThan(1));
  final paragraph = tester.renderObject<RenderParagraph>(finder);
  final singleLine = TextPainter(
    text: paragraph.text,
    textDirection: TextDirection.ltr,
    textScaler: paragraph.textScaler,
    maxLines: 1,
  )..layout();
  expect(paragraph.size.height, greaterThan(singleLine.height));
  singleLine.dispose();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(installFormTestFonts);

  testWidgets('a long validation error wraps instead of ellipsising', (
    tester,
  ) async {
    await _pumpField(tester, const InputDecoration(errorText: _longError));
    _expectMultipleLines(tester, _longError);
  });

  testWidgets('a long helper string wraps instead of ellipsising', (
    tester,
  ) async {
    await _pumpField(tester, const InputDecoration(helperText: _longHelper));
    _expectMultipleLines(tester, _longHelper);
  });

  testWidgets('one dimension error stays readable across the shared row', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const CreateBookingScreen(),
        ),
      ),
    );
    await tester.runAsync(() => GoogleFonts.pendingFonts());
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(TestKeys.bookingItemLength));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(TestKeys.bookingItemLength), '301');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(TestKeys.bookingSubmit));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(TestKeys.bookingSubmit));
    await tester.pumpAndSettle();

    final error = find.text('Length cannot exceed 300 cm');
    expect(error, findsOneWidget);
    expect(find.text('Enter all three, or clear them all'), findsNothing);
    final paragraph = tester.renderObject<RenderParagraph>(error);
    expect(paragraph.didExceedMaxLines, isFalse);
    final length = find.byKey(TestKeys.bookingItemLength);
    expect(paragraph.size.width, greaterThan(tester.getSize(length).width));
    for (final key in [
      TestKeys.bookingItemLength,
      TestKeys.bookingItemWidth,
      TestKeys.bookingItemHeight,
    ]) {
      final field = find.byKey(key);
      final input = find.descendant(
        of: field,
        matching: find.byType(TextField),
      );
      expect(tester.widget<TextField>(input).decoration?.errorText, isNull);
      expect(tester.getBottomLeft(field).dy, tester.getBottomLeft(length).dy);
    }
    await tester.ensureVisible(find.byKey(TestKeys.bookingItemLength));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(TestKeys.bookingUprightToggle));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('the theme, not the field, supplies the wrap allowance', (
    tester,
  ) async {
    const decoration = InputDecoration(
      helperText: _longHelper,
      errorText: _longError,
    );
    expect(decoration.errorMaxLines, isNull);
    expect(decoration.helperMaxLines, isNull);
    final theme = buildAppTheme();
    expect(theme.inputDecorationTheme.errorMaxLines, greaterThan(1));
    expect(theme.inputDecorationTheme.helperMaxLines, greaterThan(1));
    await _pumpField(tester, decoration);
    _expectMultipleLines(tester, _longError);
  });
}
