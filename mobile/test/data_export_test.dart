import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';
import 'package:renier_express/services/file_share.dart';
import 'package:renier_express/utils/api_exception.dart';
import 'package:renier_express/widgets/download_my_data.dart';

import 'support/semantics_assertions.dart';

class _Repository extends BackendRepository {
  _Repository() : super(ApiClient());
  Completer<Map<String, dynamic>>? pending;
  bool fail = false;
  @override
  Future<Map<String, dynamic>> exportMyData(String token) async {
    expect(token, 'token');
    if (fail) {
      throw const ApiException('Please try again later.');
    }
    return pending == null ? {'format': 'test'} : pending!.future;
  }
}

class _Session extends SessionNotifier {
  _Session(super.repo, super.ref) {
    state = const SessionUser(
      id: 'member', email: 'member@example.test', fullName: 'Member',
      role: UserRole.member, registrationStatus: RegistrationStatus.approved,
      isActive: true, accessToken: 'token',
    );
  }
}

class _Sharer extends FileSharer {
  FileShareOutcome outcome = FileShareOutcome.shared;
  bool fail = false;
  String? name;
  String? data;
  String? mime;
  @override
  Future<FileShareOutcome> shareText({
    required String fileName, required String contents,
    required String mimeType, String? subject,
  }) async {
    name = fileName;
    data = contents;
    mime = mimeType;
    if (fail) {
      throw StateError('failed');
    }
    return outcome;
  }
}

class _DownloadRow extends ConsumerStatefulWidget {
  const _DownloadRow();

  @override
  ConsumerState<_DownloadRow> createState() => _DownloadRowState();
}

class _DownloadRowState extends ConsumerState<_DownloadRow>
    with DownloadMyDataMixin<_DownloadRow> {
  @override
  Widget build(BuildContext context) {
    return TestKeys.semantics(
      TestKeys.downloadMyData,
      InkWell(
        key: TestKeys.downloadMyData,
        onTap: downloadingMyData ? null : downloadMyData,
        child: Row(children: [
          const Icon(Icons.download_outlined),
          const Text('Download my data'),
          if (downloadingMyData) const CircularProgressIndicator(),
        ]),
      ),
    );
  }
}

Future<void> _pump(
  WidgetTester tester, _Repository repo, _Sharer sharer,
) async {
  await tester.pumpWidget(ProviderScope(
    overrides: [
      backendRepositoryProvider.overrideWithValue(repo),
      sessionProvider.overrideWith((ref) => _Session(repo, ref)),
      fileSharerProvider.overrideWithValue(sharer),
    ],
    child: const MaterialApp(home: Scaffold(body: _DownloadRow())),
  ));
  await tester.pump();
}

void main() {
  setUp(() {
    dotenv.loadFromString(envString: 'API_BASE_URL=https://example.test');
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('row has semantics and loads before opening the dialog', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    try {
      final repo = _Repository();
      repo.pending = Completer<Map<String, dynamic>>();
      await _pump(tester, repo, _Sharer());
      expect(find.byKey(TestKeys.downloadMyData), findsOneWidget);
      expect(publishedIdentifiers(tester), contains(
        TestKeys.identifierFor(TestKeys.downloadMyData),
      ));
      await tester.tap(find.byKey(TestKeys.downloadMyData));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      repo.pending!.complete({'format': 'test'});
      await tester.pumpAndSettle();
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('Your data is ready'), findsOneWidget);
      for (final key in [
        TestKeys.dataExportShare,
        TestKeys.dataExportCopy,
        TestKeys.dataExportClose,
      ]) {
        expect(publishedIdentifiers(tester), contains(
          TestKeys.identifierFor(key),
        ));
      }
      expect(find.text(
        'This file contains your profile, addresses, bookings '
        'and notifications.',
      ), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Your data is ready'), findsNothing);
    } finally {
      handle.dispose();
    }
  });

  for (final outcome in FileShareOutcome.values) {
    testWidgets('sharing handles ${outcome.name}', (tester) async {
      final sharer = _Sharer()..outcome = outcome;
      await _pump(tester, _Repository(), sharer);
      await tester.tap(find.byKey(TestKeys.downloadMyData));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Share file'));
      await tester.pumpAndSettle();
      expect(sharer.mime, 'application/json');
      expect(sharer.name, matches(
        r'^renier-my-data-\d{4}-\d{2}-\d{2}\.json$',
      ));
      expect(jsonDecode(sharer.data!), {'format': 'test'});
      expect(find.text('File shared.'), outcome == FileShareOutcome.shared
          ? findsOneWidget : findsNothing);
      expect(find.text(
        "We couldn't open the share options. Try Copy data instead.",
      ), outcome == FileShareOutcome.unavailable
          ? findsOneWidget : findsNothing);
    });
  }

  testWidgets('share errors offer copy and copy closes the dialog', (
    tester,
  ) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    addTearDown(() => tester.binding.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null));
    await _pump(tester, _Repository(), _Sharer()..fail = true);
    await tester.tap(find.byKey(TestKeys.downloadMyData));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Share file'));
    await tester.pumpAndSettle();
    expect(find.text(
      "We couldn't open the share options. Try Copy data instead.",
    ), findsOneWidget);
    await tester.tap(find.text('Copy data'));
    await tester.pumpAndSettle();
    expect(jsonDecode(copied!), {'format': 'test'});
    expect(find.text('Your data is ready'), findsNothing);
  });

  testWidgets('fetch error uses the described message', (tester) async {
    await _pump(tester, _Repository()..fail = true, _Sharer());
    await tester.tap(find.byKey(TestKeys.downloadMyData));
    await tester.pumpAndSettle();
    expect(find.text('Please try again later.'), findsOneWidget);
    expect(find.text('Your data is ready'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });
}
