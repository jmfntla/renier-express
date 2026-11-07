import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/models/data_retention.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/screens/admin/admin_analytics_screen.dart';
import 'package:renier_express/screens/admin/admin_profile_screen.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';
import 'package:renier_express/services/file_share.dart';
import 'package:renier_express/utils/philippine_time.dart';

import 'support/form_test_fonts.dart';

class _Repository extends BackendRepository {
  _Repository(this.csv) : super(ApiClient());
  final String csv;
  String? from;
  String? to;

  @override
  Future<DataRetention> adminRetention(String accessToken) async => const DataRetention(enabled: false, settings: {});

  @override
  Future<String> exportOrdersCsv(
    String token, {
    String? from,
    String? to,
  }) async {
    this.from = from;
    this.to = to;
    return csv;
  }

  @override
  Future<BusinessSettings> businessSettings(
    String token, {
    bool forceRefresh = false,
  }) async => const BusinessSettings(
    deliveryFeePhp: 100,
    riderCommissionPhp: 50,
    cutoffTime: '20:00',
    dailyCapacity: 150,
  );

  @override
  Future<AdminDashboardSummary> adminDashboard(
    String token, {
    String? from,
    String? to,
    bool forceRefresh = false,
  }) async => const AdminDashboardSummary(
    totalDeliveriesToday: 0,
    activeBatches: 0,
    availableRiders: 0,
    pendingBookings: 0,
    totalOrders: 0,
    completedOrders: 0,
    inTransitOrders: 0,
    failedOrders: 0,
    ordersToday: 0,
    completedToday: 0,
    inTransitToday: 0,
    failedToday: 0,
    completionRatePercent: 0,
    trainingDataCount: 0,
  );
}

class _Session extends SessionNotifier {
  _Session(super.repo, super.ref) {
    state = const SessionUser(
      id: 'admin-1',
      email: 'admin@example.com',
      fullName: 'Admin',
      role: UserRole.admin,
      registrationStatus: RegistrationStatus.approved,
      isActive: true,
      accessToken: 'token',
      emailVerifiedAt: '2026-10-01T00:00:00Z',
    );
  }
}

class _FakeSharer extends FileSharer {
  _FakeSharer({
    this.outcome = FileShareOutcome.shared,
    this.fail = false,
    this.pending,
  });
  final FileShareOutcome outcome;
  final bool fail;
  final Completer<FileShareOutcome>? pending;
  String? name;
  String? data;
  String? mime;

  @override
  Future<FileShareOutcome> shareText({
    required String fileName,
    required String contents,
    required String mimeType,
    String? subject,
  }) async {
    name = fileName;
    data = contents;
    mime = mimeType;
    if (fail) throw StateError('share failed');
    return pending == null ? outcome : await pending!.future;
  }
}

String _dateLabel(String key) {
  final date = DateTime.parse(key);
  const months = [
    '',
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${months[date.month]} ${date.day}';
}

Future<void> _open(
  WidgetTester tester,
  bool analytics,
  _Repository repo,
  _FakeSharer sharer,
) async {
  tester.view.physicalSize = const Size(600, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        backendRepositoryProvider.overrideWithValue(repo),
        sessionProvider.overrideWith((ref) => _Session(repo, ref)),
        fileSharerProvider.overrideWithValue(sharer),
      ],
      child: MaterialApp(
        home: analytics
            ? const AdminAnalyticsScreen()
            : const Scaffold(body: AdminProfileScreen()),
      ),
    ),
  );
  await tester.pumpAndSettle();
  if (analytics) {
    expect(find.text('No bookings in this range.'), findsOneWidget);
  } else {
    expect(find.text('Export bookings'), findsOneWidget);
    expect(
      find.text('Every booking as a spreadsheet (CSV) file'),
      findsOneWidget,
    );
  }
  final button = find.byKey(
    analytics ? TestKeys.adminAnalyticsExport : TestKeys.adminProfileExport,
  );
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  expect(find.text('Export ready'), findsOneWidget);
  // A finished export must not keep showing as busy behind the dialog.
  expect(find.text('Exporting...'), findsNothing);
}

void main() {
  setUpAll(installFormTestFonts);
  setUp(() {
    dotenv.loadFromString(
      envString: 'API_BASE_URL=https://renier-api-staging.up.railway.app',
    );
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  for (final analytics in [false, true]) {
    final screen = analytics ? 'reports' : 'settings';
    testWidgets('$screen counts quoted multiline records and shares CSV', (
      tester,
    ) async {
      const csv =
          'reference,address\nRE-1,"First line\nSecond, line with ""quotes"""\nRE-2,Street';
      final repo = _Repository(csv);
      final pending = Completer<FileShareOutcome>();
      final sharer = _FakeSharer(pending: pending);
      await _open(tester, analytics, repo, sharer);
      final scope = analytics
          ? 'delivery dates ${_dateLabel(repo.from!)} to ${_dateLabel(repo.to!)}'
          : 'every date and status, including cancelled';
      expect(
        find.text(
          '2 bookings, $scope. CSV is a spreadsheet file that opens in Excel or Google Sheets.',
        ),
        findsOneWidget,
      );
      expect(find.text('Share file'), findsOneWidget);
      expect(find.text('Copy data'), findsOneWidget);
      expect(find.text('Close'), findsOneWidget);
      expect(
        find.text('Data copied. Paste it into a spreadsheet.'),
        findsNothing,
      );
      await tester.tap(find.text('Share file'));
      await tester.pump();
      expect(find.text('File shared.'), findsNothing);
      expect(sharer.data, csv);
      expect(sharer.mime, 'text/csv');
      expect(
        sharer.name,
        analytics
            ? 'renier-bookings-${repo.from}-to-${repo.to}.csv'
            : 'renier-bookings-all-${philippineDateKey(philippineToday())}.csv',
      );
      if (!analytics) {
        expect(repo.from, isNull);
        expect(repo.to, isNull);
      } else {
        final end = philippineToday();
        expect(repo.to, philippineDateKey(end));
        expect(
          repo.from,
          philippineDateKey(DateTime(end.year, end.month, end.day - 6)),
        );
      }
      pending.complete(FileShareOutcome.shared);
      await tester.pump();
      expect(find.text('File shared.'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
    });

    testWidgets('$screen copies only after Copy data completes', (
      tester,
    ) async {
      const csv = 'reference\nRE-1';
      final copied = Completer<Object?>();
      final calls = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            calls.add(call);
            return copied.future;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await _open(tester, analytics, _Repository(csv), _FakeSharer());
      expect(calls, isEmpty);
      await tester.tap(find.text('Copy data'));
      await tester.pump();
      expect(calls.single.arguments, {'text': csv});
      expect(
        find.text('Data copied. Paste it into a spreadsheet.'),
        findsNothing,
      );
      copied.complete(null);
      await tester.pump();
      await tester.pumpAndSettle();
      expect(
        find.text('Data copied. Paste it into a spreadsheet.'),
        findsOneWidget,
      );
      expect(find.byType(AlertDialog), findsNothing);
    });

    for (final outcome in [
      FileShareOutcome.dismissed,
      FileShareOutcome.unavailable,
    ]) {
      testWidgets('$screen $outcome does not claim success', (tester) async {
        await _open(
          tester,
          analytics,
          _Repository('reference\nRE-1'),
          _FakeSharer(outcome: outcome),
        );
        await tester.tap(find.text('Share file'));
        await tester.pump();
        expect(find.text('File shared.'), findsNothing);
        expect(find.byType(SnackBar), findsNothing);
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();
      });
    }

    testWidgets('$screen failed sharing offers copy', (tester) async {
      await _open(
        tester,
        analytics,
        _Repository('reference\nRE-1'),
        _FakeSharer(fail: true),
      );
      await tester.tap(find.text('Share file'));
      await tester.pump();
      expect(
        find.text("We couldn't open the share options. Try Copy data instead."),
        findsOneWidget,
      );
      expect(find.text('File shared.'), findsNothing);
      expect(find.text('Copy data'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
    });

    testWidgets('$screen empty CSV has only Close', (tester) async {
      final repo = _Repository('reference,address');
      await _open(tester, analytics, repo, _FakeSharer());
      final scope = analytics
          ? 'delivery dates ${_dateLabel(repo.from!)} to ${_dateLabel(repo.to!)}'
          : 'every date and status, including cancelled';
      expect(find.text('No bookings, $scope.'), findsOneWidget);
      expect(find.text('Share file'), findsNothing);
      expect(find.text('Copy data'), findsNothing);
      expect(find.text('Close'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    });
  }
}
