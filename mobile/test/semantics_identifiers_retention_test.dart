import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/models/data_retention.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/screens/admin/admin_data_retention_screen.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';

import 'support/semantics_assertions.dart';

class _Repository extends BackendRepository {
  _Repository() : super(ApiClient());

  int saves = 0;
  DataRetention data = const DataRetention(
    enabled: false,
    settings: {
      'retention_orders_anonymize_after_days': 1825,
      'retention_evidence_delete_after_days': 365,
      'retention_notifications_delete_after_days': 90,
      'retention_auth_codes_delete_after_hours': 24,
      'retention_device_tokens_delete_after_days': 90,
    },
  );

  @override
  Future<DataRetention> adminRetention(String accessToken) async => data;

  @override
  Future<DataRetention> updateAdminRetention(
    String accessToken, {
    bool? enabled,
    Map<String, int>? settings,
  }) async {
    saves++;
    data = DataRetention(
      enabled: enabled ?? data.enabled,
      settings: settings ?? data.settings,
    );
    return data;
  }

  @override
  Future<RetentionPreview> previewAdminRetention(String accessToken) async =>
      const RetentionPreview({
        'notifications': 12,
        'authCodes': 3,
        'deviceTokens': 4,
        'evidence': 5,
        'orders': 6,
      });
}

class _Session extends SessionNotifier {
  _Session(super.repo, super.ref) {
    state = const SessionUser(
      id: 'admin',
      fullName: 'Admin',
      email: 'admin@example.test',
      role: UserRole.admin,
      registrationStatus: RegistrationStatus.approved,
      isActive: true,
      accessToken: 'token',
    );
  }
}

Future<_Repository> _mount(
  WidgetTester tester, {
  RetentionRun? lastRun,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(600, 2200);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  final repo = _Repository();
  repo.data = DataRetention(
    enabled: repo.data.enabled,
    settings: repo.data.settings,
    lastRun: lastRun,
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        backendRepositoryProvider.overrideWithValue(repo),
        sessionProvider.overrideWith((ref) => _Session(repo, ref)),
      ],
      child: const MaterialApp(home: AdminDataRetentionScreen()),
    ),
  );
  await tester.pumpAndSettle();
  return repo;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dotenv.loadFromString(envString: 'API_BASE_URL=https://example.test');
  });

  testWidgets('retention controls publish their identifiers', (tester) async {
    await _mount(tester);
    for (final key in [
      TestKeys.adminRetentionBack,
      TestKeys.adminRetentionEnabled,
      TestKeys.adminRetentionOrders,
      TestKeys.adminRetentionEvidence,
      TestKeys.adminRetentionNotifications,
      TestKeys.adminRetentionAuthCodes,
      TestKeys.adminRetentionDeviceTokens,
      TestKeys.adminRetentionSave,
      TestKeys.adminRetentionPreview,
    ]) {
      await tester.ensureVisible(find.byKey(key));
      expectPublished(tester, key);
    }
    expectNoDuplicateIdentifiers(tester);
    expectEveryRenderedKeyPublished(tester);
  });

  testWidgets('enabling asks; Cancel leaves it off', (tester) async {
    final repo = await _mount(tester);
    await tester.tap(find.byKey(TestKeys.adminRetentionEnabled));
    await tester.pumpAndSettle();
    expect(find.text('Turn on data retention?'), findsOneWidget);
    expect(
      find.text(
        'Old data will be deleted or anonymized on the schedule below. '
        'This cannot be undone.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(TestKeys.adminRetentionCancel));
    await tester.pumpAndSettle();
    final control = tester.widget<SwitchListTile>(
      find.byKey(TestKeys.adminRetentionEnabled),
    );
    expect(control.value, isFalse);
    expect(repo.saves, 0);
  });

  testWidgets('confirmed enable saves; disabling needs no dialog', (
    tester,
  ) async {
    final repo = await _mount(tester);
    await tester.tap(find.byKey(TestKeys.adminRetentionEnabled));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(TestKeys.adminRetentionConfirm));
    await tester.pumpAndSettle();
    expect(repo.data.enabled, isTrue);
    await tester.tap(find.byKey(TestKeys.adminRetentionEnabled));
    await tester.pumpAndSettle();
    expect(repo.data.enabled, isFalse);
    expect(repo.saves, 2);
    expect(find.text('Turn on data retention?'), findsNothing);
  });

  testWidgets('out of range shows an error without saving', (tester) async {
    final repo = await _mount(tester);
    await tester.enterText(find.byKey(TestKeys.adminRetentionOrders), '364');
    await tester.ensureVisible(find.byKey(TestKeys.adminRetentionSave));
    await tester.tap(find.byKey(TestKeys.adminRetentionSave));
    await tester.pumpAndSettle();
    expect(
      find.text('Enter a whole number from 365 to 3650.'),
      findsOneWidget,
    );
    expect(repo.saves, 0);
  });

  testWidgets('preview counts render and last run starts as Not run yet', (
    tester,
  ) async {
    await _mount(tester);
    await tester.ensureVisible(find.byKey(TestKeys.adminRetentionPreview));
    await tester.tap(find.byKey(TestKeys.adminRetentionPreview));
    await tester.pumpAndSettle();
    expect(find.text('Notifications: 12'), findsOneWidget);
    expect(find.text('Sign-in codes: 3'), findsOneWidget);
    expect(find.text('Devices: 4'), findsOneWidget);
    expect(find.text('Delivery photos and signatures: 5'), findsOneWidget);
    expect(find.text('Finished bookings: 6'), findsOneWidget);
    expect(find.text('Not run yet'), findsOneWidget);
  });

  for (final entry in {
    'disabled': 'Switched off',
    'config_read_failed': 'Paused: could not read the retention settings',
    'restore_point_open': 'Paused during a simulation test',
    'storage_not_configured': 'Photo storage is not set up',
    'restore_point_check_failed':
        'Paused: could not check for a simulation test',
    'archive_key_missing': 'Paused: the archive key is not set up.',
  }.entries) {
    final classLevel = const {
      'storage_not_configured',
      'archive_key_missing',
    }.contains(entry.key);
    testWidgets('renders skipped reason ${entry.key}', (tester) async {
      await _mount(
        tester,
        lastRun: RetentionRun(
          finishedAt: DateTime.utc(2030, 1, 2, 3),
          skippedReason: classLevel ? null : entry.key,
          classes: {
            'evidence': {
              'objectsDeleted': 0,
              'rowsCleared': 0,
              if (entry.key == 'storage_not_configured')
                'skippedReason': entry.key,
            },
            if (entry.key == 'archive_key_missing')
              'orders': {
                'anonymized': 0,
                'skippedReason': entry.key,
              },
          },
        ),
      );
      expect(find.text(entry.value), findsOneWidget);
      expect(find.text('Not run yet'), findsNothing);
    });
  }

  testWidgets('renders last run time, counts, and failure', (tester) async {
    final finished = DateTime.utc(2030, 1, 2, 3);
    await _mount(
      tester,
      lastRun: RetentionRun(
        finishedAt: finished,
        classes: const {
          'notifications': {'deleted': 12},
          'authCodes': {'deleted': 3},
          'deviceTokens': {'deleted': 4},
          'evidence': {'objectsDeleted': 7, 'rowsCleared': 5},
          'orders': {
            'anonymized': 6,
            'photosDeleted': 2,
            'failed': 1,
          },
        },
      ),
    );
    final context = tester.element(find.byType(AdminDataRetentionScreen));
    final date = MaterialLocalizations.of(context)
        .formatMediumDate(finished.toLocal());
    final time = TimeOfDay.fromDateTime(finished.toLocal()).format(context);
    expect(find.text(date), findsOneWidget);
    expect(find.text(time), findsOneWidget);
    expect(find.text('Notifications: 12'), findsOneWidget);
    expect(find.text('Sign-in codes: 3'), findsOneWidget);
    expect(find.text('Devices: 4'), findsOneWidget);
    expect(find.text('Delivery photos and signatures: 5'), findsOneWidget);
    expect(find.text('Objects deleted: 7'), findsOneWidget);
    expect(find.text('Finished bookings: 6'), findsOneWidget);
    expect(find.text('Item photos deleted: 2'), findsOneWidget);
    expect(
      find.text('Some data could not be processed. Try again later.'),
      findsOneWidget,
    );
  });
  testWidgets('successful orders do not show a failure for failed zero', (
    tester,
  ) async {
    await _mount(
      tester,
      lastRun: RetentionRun(
        finishedAt: DateTime.utc(2030),
        classes: const {
          'orders': {'anonymized': 2, 'photosDeleted': 1, 'failed': 0},
        },
      ),
    );
    expect(find.text('Finished bookings: 2'), findsOneWidget);
    expect(
      find.text('Some data could not be processed. Try again later.'),
      findsNothing,
    );
  });

  testWidgets('photo failures render with zero failed orders', (tester) async {
    await _mount(
      tester,
      lastRun: RetentionRun(
        finishedAt: DateTime.utc(2030),
        classes: const {
          'orders': {
            'anonymized': 2,
            'failed': 0,
            'photoFailure': 'Photo processing failed',
          },
        },
      ),
    );
    expect(
      find.text('Some data could not be processed. Try again later.'),
      findsOneWidget,
    );
  });

}
