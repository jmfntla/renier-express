import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/screens/common/support_screens.dart';
import 'package:renier_express/screens/common/terms_of_service_screen.dart';

/// Runtime half of the automation-id guard.
///
/// The vocabulary test checks the ids are well formed; this one checks they
/// survive into a rendered tree, which is the thing a device driver, Maestro
/// or Appium actually reads. A key that is set but never published as a
/// `Semantics(identifier:)` is invisible to all three while `find.byKey`
/// keeps passing, so the two halves have to be asserted separately.

/// Every identifier the rendered tree publishes, in order.
List<String> _identifiers(WidgetTester tester) => tester
    .widgetList<Semantics>(find.byType(Semantics))
    .map((s) => s.properties.identifier)
    .whereType<String>()
    .toList();

/// A selector resolves to one node or it is useless, so the same identifier
/// must not appear twice on a screen.
void _expectNoDuplicateIdentifiers(WidgetTester tester) {
  final seen = <String>{};
  final duplicates = _identifiers(tester).where((id) => !seen.add(id)).toSet();
  expect(
    duplicates,
    isEmpty,
    reason:
        'a repeated identifier makes ui.find() ambiguous — list rows need a '
        'builder keyed by the row id rather than one shared constant',
  );
}

/// The id is published AND carried by a widget the existing tests can find.
void _expectPublished(WidgetTester tester, Key key) {
  final id = TestKeys.identifierFor(key);
  expect(
    find.byKey(key),
    findsOneWidget,
    reason: 'find.byKey is what the widget tests use',
  );
  expect(
    _identifiers(tester),
    contains(id),
    reason:
        '"$id" never reached the semantics tree, so no device can select it',
  );
}

Future<void> _mount(
  WidgetTester tester,
  Widget screen, {
  double width = 390,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 850);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(MaterialApp(home: screen));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('terms of service publishes its back control', (tester) async {
    await _mount(tester, const TermsOfServiceScreen());
    _expectPublished(tester, TestKeys.termsBack);
    _expectNoDuplicateIdentifiers(tester);
  });

  testWidgets('help and FAQs reuses the shared _InfoPage back control', (
    tester,
  ) async {
    await _mount(tester, const HelpFaqsScreen());
    _expectPublished(tester, TestKeys.supportBack);
    _expectNoDuplicateIdentifiers(tester);
  });

  testWidgets('contact support publishes its own back and contact rows', (
    tester,
  ) async {
    // Mounted wider than a phone on purpose: _HoursRow overflows by 132px at
    // 390 and has done since before this vocabulary existed (reproduced on
    // main). That is a layout bug to fix on its own, and letting it throw here
    // would turn this guard into a flaky proxy for an unrelated defect.
    await _mount(tester, const ContactSupportScreen(), width: 600);
    _expectPublished(tester, TestKeys.supportContactBack);
    _expectPublished(tester, TestKeys.supportContactRow('Email'));
    _expectPublished(tester, TestKeys.supportContactRow('Phone'));
    _expectNoDuplicateIdentifiers(tester);
  });

  testWidgets('delivery guidelines and privacy policy stay selectable', (
    tester,
  ) async {
    for (final screen in const [
      DeliveryGuidelinesScreen(),
      PrivacyPolicyScreen(),
    ]) {
      await _mount(tester, screen);
      _expectNoDuplicateIdentifiers(tester);
      expect(
        _identifiers(tester),
        isNotEmpty,
        reason: 'every screen should offer at least one selectable target',
      );
    }
  });

  testWidgets('an identifier survives being nested under other widgets', (
    tester,
  ) async {
    // Guards the container: true in TestKeys.semantics — without it the node
    // merges into an ancestor and the identifier is lost on device even
    // though the widget key still resolves in tests.
    const key = ValueKey('probe.nested');
    await _mount(
      tester,
      Scaffold(
        body: Center(
          child: Column(
            children: [
              const Text('sibling'),
              TestKeys.semantics(key, const Text('target', key: key)),
            ],
          ),
        ),
      ),
    );
    _expectPublished(tester, key);
  });
}
