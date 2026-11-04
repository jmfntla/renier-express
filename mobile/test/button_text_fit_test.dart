// Labels must keep clear space inside their control at every system text
// size. Material's button default has no vertical padding, so a label that
// wrapped ran into the top and bottom edges of the button.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:renier_express/config/app_theme.dart';
import 'package:renier_express/screens/admin/regenerate_batches_screen.dart';

import 'support/form_test_fonts.dart';
import 'support/text_fit.dart';

const _longLabel = 'Confirm batches and notify riders';
const _buttonKey = ValueKey('fit.button');
const _textScales = [1.0, 1.3, 2.0];

Widget _frame({
  required double width,
  required double textScale,
  required Widget child,
}) {
  return MaterialApp(
    theme: buildAppTheme(),
    builder: (context, app) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(textScale)),
      child: app!,
    ),
    home: Scaffold(
      body: Center(
        child: SizedBox(width: width, child: child),
      ),
    ),
  );
}

Future<void> _setUp(WidgetTester tester) async {
  await tester.runAsync(installFormTestFonts);
  tester.view.physicalSize = const Size(500, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

Map<String, Widget Function(String label)> _buttons() => {
  'ElevatedButton': (label) =>
      ElevatedButton(key: _buttonKey, onPressed: () {}, child: Text(label)),
  'FilledButton': (label) =>
      FilledButton(key: _buttonKey, onPressed: () {}, child: Text(label)),
  'OutlinedButton': (label) =>
      OutlinedButton(key: _buttonKey, onPressed: () {}, child: Text(label)),
  'ElevatedButton.icon': (label) => ElevatedButton.icon(
    key: _buttonKey,
    onPressed: () {},
    icon: const Icon(Icons.check_rounded, size: 18),
    label: Text(label),
  ),
  'OutlinedButton.icon': (label) => OutlinedButton.icon(
    key: _buttonKey,
    onPressed: () {},
    icon: const Icon(Icons.check_rounded, size: 18),
    label: Text(label),
  ),
};

void main() {
  group('theme buttons', () {
    for (final entry in _buttons().entries) {
      for (final scale in _textScales) {
        testWidgets('${entry.key} keeps a wrapped label clear at $scale', (
          tester,
        ) async {
          await _setUp(tester);
          await tester.pumpWidget(
            _frame(
              width: 170,
              textScale: scale,
              child: entry.value(_longLabel),
            ),
          );
          await settleWithFonts(tester);

          final fit = measureTextFit(
            tester,
            find.byKey(_buttonKey),
            _longLabel,
          );
          expect(fit.lines, greaterThan(1), reason: '$fit');
          expect(fit.vertical, greaterThanOrEqualTo(10), reason: '$fit');
          // At double size one word nearly fills a narrow button beside an icon.
          final minimum = scale >= 2 && entry.key.endsWith('.icon')
              ? 8.0
              : 12.0;
          expect(fit.horizontal, greaterThanOrEqualTo(minimum), reason: '$fit');
          expect(tester.takeException(), isNull);
        });
      }
    }

    final expectedHeights = {
      'ElevatedButton': 52.0,
      'FilledButton': 52.0,
      'OutlinedButton': 48.0,
    };
    for (final entry in expectedHeights.entries) {
      testWidgets('${entry.key} keeps its single-line height', (tester) async {
        await _setUp(tester);
        await tester.pumpWidget(
          _frame(
            width: 300,
            textScale: 1,
            child: _buttons()[entry.key]!('Save'),
          ),
        );
        await settleWithFonts(tester);

        expect(tester.getSize(find.byKey(_buttonKey)).height, entry.value);
      });
    }
  });

  group('BatchConstraintStepper', () {
    const value = ValueKey('fit.value');
    Widget stepper({
      required int current,
      required String zeroLabel,
      ValueChanged<int>? onChanged,
    }) => BatchConstraintStepper(
      keyPrefix: 'fit',
      label: 'Minimum stops per batch',
      subtitle: 'Merge smaller batches',
      value: current,
      onChanged: onChanged ?? (_) {},
      min: 0,
      max: 39,
      zeroLabel: zeroLabel,
    );

    // Card content widths on 320, 360 and 393dp phones.
    for (final width in [256.0, 296.0, 329.0]) {
      for (final scale in [1.0, 1.3]) {
        for (final label in ['No maximum', 'Keep smaller batches']) {
          testWidgets('"$label" fits its pill at $width x $scale', (
            tester,
          ) async {
            await _setUp(tester);
            await tester.pumpWidget(
              _frame(
                width: width,
                textScale: scale,
                child: stepper(current: 0, zeroLabel: label),
              ),
            );
            await settleWithFonts(tester);

            final fit = measureTextFit(tester, find.byKey(value), label);
            // The longest label may take two lines on a 320dp phone with
            // larger text; it still has to keep its padding.
            if (width > 256 || scale == 1 || label == 'No maximum') {
              expect(fit.lines, 1, reason: '$fit');
            }
            expect(fit.horizontal, greaterThanOrEqualTo(8), reason: '$fit');
            expect(fit.vertical, greaterThanOrEqualTo(6), reason: '$fit');
            expect(tester.takeException(), isNull);
          });
        }
      }
    }

    testWidgets('a wrapped label keeps its padding at the largest text size', (
      tester,
    ) async {
      await _setUp(tester);
      await tester.pumpWidget(
        _frame(
          width: 256,
          textScale: 2,
          child: stepper(current: 0, zeroLabel: 'Keep smaller batches'),
        ),
      );
      await settleWithFonts(tester);

      final fit = measureTextFit(
        tester,
        find.byKey(value),
        'Keep smaller batches',
      );
      expect(fit.horizontal, greaterThanOrEqualTo(8), reason: '$fit');
      expect(fit.vertical, greaterThanOrEqualTo(6), reason: '$fit');
      expect(tester.takeException(), isNull);
    });

    testWidgets('the value pill does not change height with its value', (
      tester,
    ) async {
      await _setUp(tester);
      Future<double> heightFor(int current) async {
        await tester.pumpWidget(
          _frame(
            width: 296,
            textScale: 1,
            child: stepper(current: current, zeroLabel: 'Keep smaller batches'),
          ),
        );
        await settleWithFonts(tester);
        return tester.getSize(find.byKey(value)).height;
      }

      expect(await heightFor(0), await heightFor(12));
    });

    testWidgets('the buttons still change the value', (tester) async {
      await _setUp(tester);
      final changes = <int>[];
      await tester.pumpWidget(
        _frame(
          width: 296,
          textScale: 1,
          child: stepper(
            current: 5,
            zeroLabel: 'No maximum',
            onChanged: changes.add,
          ),
        ),
      );
      await settleWithFonts(tester);

      await tester.tap(find.byKey(const ValueKey('fit.increment')));
      await tester.tap(find.byKey(const ValueKey('fit.decrement')));
      expect(changes, [6, 4]);
    });
  });
}
