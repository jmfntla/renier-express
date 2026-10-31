import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renier_express/config/test_keys.dart';

/// Invariants over the automation-id vocabulary itself.
///
/// These ids are the contract between three consumers that cannot see each
/// other: `find.byKey` in these tests, `resource-id` on a device, and the
/// `id:` selectors in `flows/*.yaml`. A duplicate or a mismatched wrapper
/// breaks the device half silently — the widget tests keep passing because
/// they only ever look at the key.
///
/// Reading the source is deliberate: the wrapper/key pairing is a syntactic
/// property, so there is nothing to assert at runtime.

final _lib = Directory('lib');

List<File> _dartFiles(Directory dir) => dir
    .listSync(recursive: true)
    .whereType<File>()
    .where((f) => f.path.endsWith('.dart'))
    .toList();

/// `dart format` splits long member access across lines, so collapse
/// whitespace before matching `TestKeys.member`.
String _flat(String source) => source.replaceAll(RegExp(r'\s+'), '');

void main() {
  final keysSource = File('lib/config/test_keys.dart').readAsStringSync();

  test('every id string is unique', () {
    final ids = RegExp(
      r"ValueKey\(\s*'([^']+)'",
    ).allMatches(keysSource).map((m) => m.group(1)!).toList();
    final seen = <String>{};
    final duplicates = ids.where((id) => !seen.add(id)).toSet();
    expect(
      duplicates,
      isEmpty,
      reason:
          'Two keys sharing an id make the device selector ambiguous: '
          'ui.find() returns whichever node the tree happens to list first.',
    );
  });

  test('every member name is unique', () {
    final names = RegExp(
      r'static (?:const|ValueKey<String>) (\w+)',
    ).allMatches(keysSource).map((m) => m.group(1)!).toList();
    final seen = <String>{};
    expect(names.where((n) => !seen.add(n)).toSet(), isEmpty);
  });

  test('ids are lowercase dot-separated segments', () {
    // A builder's id is a template whose interpolation may itself contain
    // quotes (`${label.replaceAll(' ', '_')}`), which defeats any attempt to
    // capture the whole literal. The namespace lives in the part before the
    // first interpolation, so that is what gets checked.
    final shape = RegExp(r'^[a-z0-9_.\-]*$');
    final odd = <String>[];
    for (final m in RegExp("ValueKey\\(\\s*'").allMatches(keysSource)) {
      final rest = keysSource.substring(m.end);
      var stop = rest.indexOf("'");
      final interp = rest.indexOf(r'$');
      if (interp >= 0 && interp < stop) stop = interp;
      final prefix = rest.substring(0, stop);
      if (!shape.hasMatch(prefix)) odd.add(prefix);
    }
    expect(odd, isEmpty, reason: 'ids feed resource-id and Maestro selectors');
  });

  test('TestKeys.semantics wraps the widget that carries the same key', () {
    // TestKeys.semantics(TestKeys.a, Widget(key: TestKeys.b)) publishes `a`
    // while find.byKey looks for `b`, so the device and the tests disagree.
    final pattern = RegExp(
      r'TestKeys\.semantics\('
      r'(TestKeys\.\w+(?:\([^()]*\))?)'
      r',(?:const)?[\w<>.]+\(key:'
      r'(TestKeys\.\w+(?:\([^()]*\))?)',
    );
    final mismatches = <String>[];
    for (final file in _dartFiles(_lib)) {
      for (final m in pattern.allMatches(_flat(file.readAsStringSync()))) {
        final wrapper = m.group(1)!.replaceAll(',)', ')');
        final widget = m.group(2)!.replaceAll(',)', ')');
        if (wrapper != widget) {
          mismatches.add('${file.path}: semantics($wrapper) vs key: $widget');
        }
      }
    }
    expect(mismatches, isEmpty);
  });

  test('no key is defined but never referenced', () {
    final defined =
        RegExp(
            r'static (?:const|ValueKey<String>) (\w+)',
          ).allMatches(keysSource).map((m) => m.group(1)!).toSet()
          ..removeAll({'semantics', 'identifierFor'});

    final referenced = <String>{};
    for (final dir in [_lib, Directory('test')]) {
      for (final file in _dartFiles(dir)) {
        if (file.path.endsWith('config/test_keys.dart')) continue;
        referenced.addAll(
          RegExp(
            r'TestKeys\.(\w+)',
          ).allMatches(_flat(file.readAsStringSync())).map((m) => m.group(1)!),
        );
      }
    }
    // Known dead key that predates this vocabulary sweep.
    final unused = defined.difference(referenced)
      ..removeAll({'adminPendingReject'});
    expect(
      unused,
      isEmpty,
      reason: 'a key nothing applies cannot be selected on a device',
    );
  });

  test('every referenced key is defined', () {
    final defined =
        RegExp(
            r'static (?:const|ValueKey<String>) (\w+)',
          ).allMatches(keysSource).map((m) => m.group(1)!).toSet()
          ..addAll({'semantics', 'identifierFor'});
    final missing = <String>{};
    for (final file in _dartFiles(_lib)) {
      if (file.path.endsWith('config/test_keys.dart')) continue;
      for (final m in RegExp(
        r'TestKeys\.(\w+)',
      ).allMatches(_flat(file.readAsStringSync()))) {
        if (!defined.contains(m.group(1))) missing.add(m.group(1)!);
      }
    }
    expect(missing, isEmpty);
  });

  test('identifierFor round-trips a ValueKey and rejects anything else', () {
    expect(
      TestKeys.identifierFor(TestKeys.loginSubmit),
      TestKeys.loginSubmit.value,
    );
    // Key('plain') is itself a ValueKey<String> (see the Key factory), so the
    // rejected case has to be a key that genuinely carries no string.
    expect(
      () => TestKeys.identifierFor(const ValueKey<int>(1)),
      throwsArgumentError,
    );
    expect(() => TestKeys.identifierFor(UniqueKey()), throwsArgumentError);
  });

  testWidgets('semantics() publishes the identifier and keeps the child', (
    tester,
  ) async {
    const key = ValueKey('probe.widget');
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: TestKeys.semantics(key, const SizedBox(key: key, width: 10)),
      ),
    );
    final semantics = tester.widget<Semantics>(
      find
          .ancestor(of: find.byKey(key), matching: find.byType(Semantics))
          .first,
    );
    expect(semantics.properties.identifier, 'probe.widget');
    // container: true forces its own node, so the id is never merged away.
    expect(semantics.container, isTrue);
    expect(find.byKey(key), findsOneWidget);
  });
}
