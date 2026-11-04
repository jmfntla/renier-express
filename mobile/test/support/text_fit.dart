import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

/// Lets the theme's Geist finish loading. Until it does, text is laid out in the
/// square test font, which is far wider and makes every measurement wrong.
Future<void> settleWithFonts(WidgetTester tester) async {
  await tester.pump();
  await tester.runAsync(() => GoogleFonts.pendingFonts());
  await tester.pumpAndSettle();
}

/// Where a label's glyph boxes actually sit inside the control that holds it.
class TextFit {
  const TextFit({
    required this.left,
    required this.right,
    required this.top,
    required this.bottom,
    required this.lines,
  });

  final double left;
  final double right;
  final double top;
  final double bottom;
  final int lines;

  double get horizontal => left < right ? left : right;
  double get vertical => top < bottom ? top : bottom;

  @override
  String toString() =>
      'TextFit(left: $left, right: $right, top: $top, bottom: $bottom, '
      'lines: $lines)';
}

/// Measures [label] inside [control] from laid-out text, so a wrapped label
/// or a label pressed against an edge is seen the way it appears on a phone.
TextFit measureTextFit(WidgetTester tester, Finder control, String label) {
  final outer = tester.getRect(control);
  final text = find.descendant(of: control, matching: find.text(label));
  final paragraph = tester.renderObject<RenderParagraph>(text);
  final origin = paragraph.localToGlobal(Offset.zero);
  final boxes = paragraph.getBoxesForSelection(
    TextSelection(baseOffset: 0, extentOffset: label.length),
  );
  var left = double.infinity;
  var top = double.infinity;
  var right = double.negativeInfinity;
  var bottom = double.negativeInfinity;
  final lineTops = <int>{};
  for (final box in boxes) {
    if (box.left < left) left = box.left;
    if (box.top < top) top = box.top;
    if (box.right > right) right = box.right;
    if (box.bottom > bottom) bottom = box.bottom;
    lineTops.add(box.top.round());
  }
  return TextFit(
    left: origin.dx + left - outer.left,
    right: outer.right - origin.dx - right,
    top: origin.dy + top - outer.top,
    bottom: outer.bottom - origin.dy - bottom,
    lines: lineTops.length,
  );
}
