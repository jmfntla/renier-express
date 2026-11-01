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

/// Walks back from `index` to the identifier that opens the enclosing call,
/// so `_Field(controller:x,key:TestKeys.y` yields `_Field`. Operates on
/// whitespace-flattened source, where a constructor name always abuts its
/// opening paren.
String? _enclosingConstructor(String flat, int index) {
  var depth = 0;
  for (var i = index; i >= 0; i--) {
    final c = flat[i];
    if (c == ')') {
      depth++;
    } else if (c == '(') {
      if (depth == 0) {
        final name = RegExp(r'[\w<>.]+$').firstMatch(flat.substring(0, i));
        return name?.group(0)?.split('.').last;
      }
      depth--;
    }
  }
  return null;
}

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

  test('every keyed widget publishes its id to the semantics tree', () {
    // The inverse of the test above, and the one that actually matters on a
    // device: a widget can carry `key: TestKeys.x` and still have no
    // Semantics wrapper, in which case `x` is reachable from find.byKey but
    // never becomes a resource-id. Widget tests cannot notice.
    //
    // Publication is not always at the `key:` call site. A widget that takes
    // its key through `super.key` can wrap itself from `build` --
    // `TestKeys.semantics(key!, ...)` -- which publishes whatever key any
    // call site hands it. Those publishers are discovered rather than listed,
    // so a new one is honoured automatically and dropping one is caught.
    final selfPublishing = <String>{};
    final keyedFiles = <String, String>{};
    for (final file in _dartFiles(_lib)) {
      final flat = _flat(file.readAsStringSync());
      keyedFiles[file.path] = flat;
      // `TestKeys.semantics(` applied to anything that is not a literal
      // TestKeys member is forwarding a key it was given.
      for (final m in RegExp(
        r'class(\w+)extends(?:Stateless|Stateful)Widget',
      ).allMatches(flat)) {
        final name = m.group(1)!;
        final body = flat.substring(m.end);
        final next = RegExp(r'class\w+extends').firstMatch(body);
        final scope = next == null ? body : body.substring(0, next.start);
        if (RegExp(r'TestKeys\.semantics\((?!TestKeys\.)').hasMatch(scope)) {
          selfPublishing.add(name);
        }
      }
    }
    expect(
      selfPublishing,
      isNotEmpty,
      reason:
          'the discovery regex found no self-publishing widget at all, '
          'which would make the rest of this test vacuous',
    );

    final unpublished = <String>[];
    keyedFiles.forEach((path, flat) {
      final wrapped = RegExp(
        r'TestKeys\.semantics\(TestKeys\.(\w+)',
      ).allMatches(flat).map((m) => m.group(1)!).toSet();
      // `key:` and every forwarding parameter (`fieldKey:`, `testKey:`,
      // `editKey:` ...). A forwarded key is published either by the widget
      // that receives it (the self-publishing check) or by whatever code in
      // the same file wraps that parameter -- `TestKeys.semantics(editKey,`
      // or `TestKeys.semantics(item.testKey,` when the key rides on a plain
      // data class such as `_SettingsItem`.
      for (final m in RegExp(
        r'(?<![\w])(key|\w+Key):TestKeys\.(\w+)',
      ).allMatches(flat)) {
        final param = m.group(1)!;
        if (param != 'key' &&
            RegExp(
              'TestKeys\\.semantics\\((?:[\\w.]*\\.)?$param[!,)]',
            ).hasMatch(flat)) {
          continue;
        }
        final name = m.group(2)!;
        if (wrapped.contains(name)) continue;
        final owner = _enclosingConstructor(flat, m.start);
        if (owner != null && selfPublishing.contains(owner)) continue;
        unpublished.add('$path: $name (passed to ${owner ?? 'unknown'})');
      }
    });
    expect(
      unpublished,
      isEmpty,
      reason:
          'These widgets carry a TestKeys key but nothing publishes it, so '
          'the id never reaches the Android accessibility tree and no device '
          'driver or Maestro flow can target them.',
    );
  });

  test('every screen that uses TestKeys is rendered by a runtime guard', () {
    // The checks above are syntactic; they cannot see a wrapper swallowed by
    // ExcludeSemantics, a modal barrier, or a key reaching the tree twice
    // through a list builder. Only rendering the screen catches those, and the
    // runtime suites (test/semantics_identifiers*_test.dart) do. This keeps a
    // new screen from shipping keys that nothing has ever rendered.
    final guards = Directory('test').listSync().whereType<File>().where(
      (f) => RegExp(r'semantics_identifiers\w*_test\.dart$').hasMatch(f.path),
    );
    final rendered = <String>{
      for (final f in guards)
        for (final m in RegExp(
          r"package:renier_express/(screens/[^']+)'",
        ).allMatches(f.readAsStringSync()))
          'lib/${m.group(1)!}',
    };
    final keyedScreens = _dartFiles(Directory('lib/screens'))
        .where((f) => f.readAsStringSync().contains('TestKeys.'))
        .map((f) => f.path)
        .toSet();
    expect(
      keyedScreens.difference(rendered).toList()..sort(),
      isEmpty,
      reason:
          'these screens carry TestKeys ids but no semantics_identifiers*_test '
          'imports them, so no test has ever checked their ids reach a device',
    );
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
