import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:renier_express/config/test_keys.dart';

/// Shared assertions for the runtime half of the automation-id guard.
///
/// The ids in `TestKeys` are read by three consumers: `find.byKey` in the
/// widget tests, `resource-id` on a device, and the `id:` selectors in
/// `flows/*.yaml`. Only the first is visible to a widget test unless it looks
/// at the semantics tree, which is what these helpers do. They read the real
/// [SemanticsNode] tree — not the `Semantics` widgets — so an identifier that
/// is swallowed by `ExcludeSemantics`, merged into an ancestor, or sitting in
/// an offstage route counts as missing, exactly as it would on a handset.
///
/// `testWidgets` builds the semantics tree by default (`semanticsEnabled:
/// true`), so no handle is needed. Do not pass `semanticsEnabled: false` to a
/// test that uses these helpers: every identifier would read as missing.

/// Every identifier currently published to the semantics tree, in tree order.
List<String> publishedIdentifiers(WidgetTester tester) {
  final ids = <String>[];
  void visit(SemanticsNode node) {
    if (node.identifier.isNotEmpty) ids.add(node.identifier);
    node.visitChildren((child) {
      visit(child);
      return true;
    });
  }

  for (final view in tester.binding.renderViews) {
    final root = view.owner?.semanticsOwner?.rootSemanticsNode;
    if (root != null) visit(root);
  }
  return ids;
}

/// A selector resolves to one node or it is useless, so the same identifier
/// must not appear twice on a screen.
///
/// [allowing] names duplicates that are already known and reproduced by a
/// skipped regression test, so the rest of the screen keeps its uniqueness
/// check instead of switching it off wholesale. Remove an id from it once
/// the skipped test is fixed and enabled.
void expectNoDuplicateIdentifiers(
  WidgetTester tester, {
  Set<String> allowing = const {},
}) {
  final seen = <String>{};
  final duplicates = publishedIdentifiers(
    tester,
  ).where((id) => !seen.add(id)).toSet().difference(allowing);
  expect(
    duplicates,
    isEmpty,
    reason:
        'a repeated identifier makes ui.find() ambiguous — list rows need a '
        'builder keyed by the row id rather than one shared constant',
  );
}

/// The id is carried by exactly one widget the existing tests can find, AND
/// it reached the semantics tree.
void expectPublished(WidgetTester tester, Key key) {
  final id = TestKeys.identifierFor(key);
  expect(
    find.byKey(key),
    findsOneWidget,
    reason: 'find.byKey is what the widget tests use',
  );
  expect(
    publishedIdentifiers(tester),
    contains(id),
    reason:
        '"$id" never reached the semantics tree, so no device can select it',
  );
}

/// Every onstage widget whose key belongs to the TestKeys vocabulary has its
/// identifier in the semantics tree.
///
/// This is the generic form of [expectPublished]: it does not need to be told
/// which keys a screen uses, so a key added to a screen later is covered the
/// moment the screen is rendered in some test, and a wrapper that is dropped
/// fails here even if nobody remembered to assert that particular id.
void expectEveryRenderedKeyPublished(WidgetTester tester) {
  final published = publishedIdentifiers(tester).toSet();
  final missing = <String>{};
  for (final element in find.byWidgetPredicate((w) => true).evaluate()) {
    final key = element.widget.key;
    if (key is! ValueKey<String>) continue;
    if (!isVocabularyId(key.value)) continue;
    if (_isFullyTransparent(element)) continue;
    if (!published.contains(key.value)) missing.add(key.value);
  }
  expect(
    missing,
    isEmpty,
    reason:
        'these widgets are on screen and carry a TestKeys key, but the id '
        'never reached the semantics tree — wrap them in TestKeys.semantics',
  );
}

/// Whether [element] sits under an ancestor faded fully out.
///
/// Flutter drops a subtree at opacity 0 from the semantics tree unless the
/// fade sets `alwaysIncludeSemantics` -- the onboarding Skip button on the
/// last page is the case in point. A handset cannot see such a widget
/// either, so it is hidden rather than unpublished, and the finder that still
/// reports it onstage is the one out of step.
bool _isFullyTransparent(Element element) {
  var transparent = false;
  element.visitAncestorElements((ancestor) {
    final w = ancestor.widget;
    if ((w is Opacity && w.opacity == 0 && !w.alwaysIncludeSemantics) ||
        (w is AnimatedOpacity && w.opacity == 0 && !w.alwaysIncludeSemantics) ||
        (w is FadeTransition &&
            w.opacity.value == 0 &&
            !w.alwaysIncludeSemantics)) {
      transparent = true;
      return false;
    }
    return true;
  });
  return transparent;
}

/// Pumps [screen] at a phone-sized view, the width the QA handset reports.
///
/// [wrap] lets provider-backed screens supply their ProviderScope; it
/// receives the MaterialApp and returns the widget to pump.
Future<void> pumpScreenForSemantics(
  WidgetTester tester,
  Widget screen, {
  double width = 390,
  double height = 850,
  Widget Function(Widget app)? wrap,
  bool settle = true,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, height);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  final app = MaterialApp(home: screen);
  await tester.pumpWidget(wrap == null ? app : wrap(app));
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

final ({Set<String> statics, Set<String> prefixes}) _vocabulary = () {
  final source = File('lib/config/test_keys.dart').readAsStringSync();
  final statics = RegExp(
    r"ValueKey\(\s*'([^'$]+)'\s*,?\s*\)",
  ).allMatches(source).map((m) => m.group(1)!).toSet();
  final prefixes = RegExp(r"ValueKey\(\s*'([^'$]*)\$")
      .allMatches(source)
      .map((m) => m.group(1)!)
      .where((p) => p.isNotEmpty)
      .toSet();
  return (statics: statics, prefixes: prefixes);
}();

/// Whether [value] is an id the TestKeys vocabulary can produce: one of its
/// literal ids, or something one of its builders yields.
bool isVocabularyId(String value) =>
    _vocabulary.statics.contains(value) ||
    _vocabulary.prefixes.any(value.startsWith);
