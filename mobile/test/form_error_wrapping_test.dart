import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:renier_express/config/app_theme.dart';
import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/screens/member/create_booking_screen.dart';
import 'package:renier_express/widgets/booking_steps/booking_stage_scaffold.dart';

import 'support/form_test_fonts.dart';
import 'booking_test_support.dart';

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

  for (final (role, backKey, nextKey, submitKey, submitLabel) in [
    (
      'member',
      TestKeys.bookingBack,
      TestKeys.bookingNext,
      TestKeys.bookingSubmit,
      'Create Booking',
    ),
    (
      'admin',
      TestKeys.adminCreateOrderBack,
      TestKeys.adminCreateOrderNext,
      TestKeys.adminCreateOrderSubmit,
      'Create Order',
    ),
  ]) {
    for (final scale in [1.0, 1.5]) {
      for (final (label, actionKey) in [
        ('Next', nextKey),
        ('Save and review', nextKey),
        (submitLabel, submitKey),
      ]) {
        testWidgets(
          '$role footer with Back and $label fits 320px at text scale $scale',
          (tester) async {
            tester.view.physicalSize = const Size(320, 640);
            tester.view.devicePixelRatio = 1;
            addTearDown(tester.view.resetPhysicalSize);
            addTearDown(tester.view.resetDevicePixelRatio);
            var backTaps = 0;
            var nextTaps = 0;
            await tester.pumpWidget(
              MaterialApp(
                theme: buildAppTheme(),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
                home: Scaffold(
                  body: const SizedBox.expand(),
                  bottomNavigationBar: BookingStageNavigation(
                    nextKey: actionKey,
                    nextLabel: label,
                    onNext: () => nextTaps++,
                    backKey: backKey,
                    onBack: () => backTaps++,
                  ),
                ),
              ),
            );
            await tester.runAsync(() => GoogleFonts.pendingFonts());
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);

            final back = find.byKey(backKey);
            final next = find.byKey(actionKey);
            for (final (key, button, text) in [
              (backKey, back, 'Back'),
              (actionKey, next, label),
            ]) {
              expect(button.hitTestable(), findsOneWidget);
              final rect = tester.getRect(button);
              expect(rect.width.isFinite, isTrue);
              expect(rect.width, greaterThan(0));
              expect(rect.height, greaterThanOrEqualTo(48));
              expect(rect.left, greaterThanOrEqualTo(0));
              expect(rect.right, lessThanOrEqualTo(320));
              expect(rect.top, greaterThanOrEqualTo(0));
              expect(rect.bottom, lessThanOrEqualTo(640));
              final paragraph = tester.renderObject<RenderParagraph>(
                find.text(text),
              );
              expect(paragraph.didExceedMaxLines, isFalse);
              expect(
                find.ancestor(
                  of: button,
                  matching: find.byWidgetPredicate(
                    (widget) =>
                        widget is Semantics &&
                        widget.properties.identifier ==
                            TestKeys.identifierFor(key),
                  ),
                ),
                findsOneWidget,
              );
            }
            expect(
              tester.getRect(back).right,
              lessThan(tester.getRect(next).left),
            );
            await tester.tap(back);
            await tester.tap(next);
            await tester.pumpAndSettle();
            expect(backTaps, 1);
            expect(nextTaps, 1);
            expect(tester.takeException(), isNull);
          },
        );
      }
    }
  }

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
    await reachBookingParcel(tester);
    await fillBookingParcel(tester);
    await enterBooking(tester, TestKeys.bookingItemLength, '101');
    await tapBooking(tester, TestKeys.bookingNext);
    expect(find.text('Step 2 of 4: Parcel'), findsOneWidget);

    const message = 'Each side can be at most 100 cm.';
    final error = find.text(message);
    expect(error, findsOneWidget);
    final paragraph = tester.renderObject<RenderParagraph>(error);
    expect(paragraph.didExceedMaxLines, isFalse);
    _expectMultipleLines(tester, message);
    final length = find.byKey(TestKeys.bookingItemLength);
    final width = find.byKey(TestKeys.bookingItemWidth);
    // The new two-column row gives each field its own wrapped error. The
    // adjoining valid field must stay aligned and free of spurious errors.
    final lengthInput = find.descendant(
      of: length,
      matching: find.byType(TextField),
    );
    final widthInput = find.descendant(
      of: width,
      matching: find.byType(TextField),
    );
    expect(
      tester.widget<TextField>(lengthInput).decoration?.errorText,
      message,
    );
    expect(tester.widget<TextField>(widthInput).decoration?.errorText, isNull);
    expect(tester.getTopLeft(width).dy, tester.getTopLeft(length).dy);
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
