import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Material's minimum touch target, and the floor for a button's visible
/// height in this app.
const double kMinButtonHeight = 48;

/// The size of the surface a Material button actually paints.
///
/// `tester.getSize(button)` is not that. With the default
/// `MaterialTapTargetSize.padded`, a button whose `minimumSize` is 44 is wrapped
/// in an invisible 48dp hit box, so the widget measures 48 while the user sees
/// a 44dp button. The button's own `Material` is the painted surface, so
/// measure that.
Size visibleButtonSize(WidgetTester tester, Finder button) {
  final surface = find
      .descendant(of: button, matching: find.byType(Material))
      .first;
  return tester.getSize(surface);
}

/// Asserts both the painted button and its hit area are at least
/// [kMinButtonHeight] tall.
void expectTouchSizedButton(WidgetTester tester, Finder button, String name) {
  expect(button, findsOneWidget, reason: '$name is not on screen');
  final visible = visibleButtonSize(tester, button);
  final hitArea = tester.getSize(button);
  expect(
    visible.height,
    greaterThanOrEqualTo(kMinButtonHeight),
    reason: '$name paints ${visible.height}dp tall',
  );
  expect(
    hitArea.height,
    greaterThanOrEqualTo(kMinButtonHeight),
    reason: '$name has a ${hitArea.height}dp hit area',
  );
}
