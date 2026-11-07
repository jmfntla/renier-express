import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/models/data_retention.dart';
import 'package:renier_express/providers/developer_mode_provider.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/screens/admin/admin_ai_insights_screen.dart';
import 'package:renier_express/screens/admin/admin_analytics_screen.dart';
import 'package:renier_express/screens/admin/admin_create_order_screen.dart';
import 'package:renier_express/screens/admin/admin_invite_codes_screen.dart';
import 'package:renier_express/screens/admin/admin_profile_screen.dart';
import 'package:renier_express/screens/admin/admin_rider_detail_screen.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';

import 'support/semantics_assertions.dart';

/// Runtime automation-id guard for the secondary admin screens: AI insights,
/// analytics, invite codes, settings (profile), rider detail and the staged
/// manual-order flow.
///
/// Each screen is rendered with list data of at least two rows, then walked
/// through the states a device driver would reach — dialogs, filters, stages —
/// asserting after every transition that each onstage TestKeys id reached the
/// real semantics tree exactly once.

class _Repository extends BackendRepository {
  _Repository({
    this.failAiStatus = false,
    this.failRetention = false,
    this.forecastAvailable = true,
    this.failDashboard = false,
    this.leaderboard = _defaultLeaderboard,
    List<InviteCodeSummary>? invites,
    this.failInvites = false,
    this.failRiderAnalytics = false,
    this.riderDays = _defaultRiderDays,
  }) : invites = invites ?? _invites(),
       super(ApiClient());

  final bool failAiStatus;
  final bool failRetention;
  final bool forecastAvailable;
  final bool failDashboard;
  final List<RiderLeaderboardEntry> leaderboard;
  final List<InviteCodeSummary> invites;
  final bool failInvites;
  final bool failRiderAnalytics;
  final List<RiderDailyDelivery> riderDays;

  final capacityUpdates = <int>[];
  final settingsUpdates = <Map<String, Object?>>[];
  final createdOrders = <AdminCreateOrderInput>[];

  /// Never completes, so the create-order flow can be held in its submitting
  /// state without reaching `context.pop`, which needs a GoRouter.
  final _pendingCreate = Completer<BookingSummary>();

  static const _defaultLeaderboard = [
    RiderLeaderboardEntry(
      riderProfileId: 'rider-1',
      riderName: 'Pedro Penduko',
      completedDeliveries: 42,
    ),
    RiderLeaderboardEntry(
      riderProfileId: 'rider-2',
      riderName: 'Juan Tamad',
      completedDeliveries: 30,
    ),
    RiderLeaderboardEntry(
      riderProfileId: 'rider-3',
      riderName: 'Maria Clara',
      completedDeliveries: 12,
    ),
  ];

  static const _defaultRiderDays = [
    RiderDailyDelivery(date: '2026-10-26', count: 7),
    RiderDailyDelivery(date: '2026-10-27', count: 11),
    RiderDailyDelivery(date: '2026-10-28', count: 4),
  ];

  @override
  Future<DataRetention> adminRetention(String accessToken) async {
    if (failRetention) throw Exception('Retention service unreachable');
    return const DataRetention(enabled: false, settings: {});
  }

  @override
  Future<AiStatusSummary> aiStatus(
    String accessToken, {
    bool forceRefresh = false,
  }) async {
    if (failAiStatus) throw Exception('AI service unreachable');
    return const AiStatusSummary(
      trainingDataCount: 6806,
      daysCollected: 90,
      forecastStatus: 'active',
      prophetEnabled: true,
      prophetPhase: 'active',
      prophetMae: 2.5,
      prophetMape: 0.12,
      xgboostEnabled: true,
      xgboostPhase: 'active',
      xgboostMae: 8.5,
      xgboostWithin30: 0.94,
    );
  }

  @override
  Future<ForecastSummary> forecast(
    String accessToken, {
    bool forceRefresh = false,
  }) async {
    if (!forecastAvailable) {
      return const ForecastSummary(available: false, days: []);
    }
    return ForecastSummary(
      available: true,
      days: List.generate(
        3,
        (i) => ForecastDay(
          date: '2026-11-0${i + 2}',
          predictedBookings: 20 + i.toDouble(),
          lower: 15 + i.toDouble(),
          upper: 30 + i.toDouble(),
        ),
      ),
    );
  }

  @override
  Future<Map<String, dynamic>> retrainModels(
    String accessToken, {
    String target = 'all',
  }) async => <String, dynamic>{};

  @override
  Future<AdminDashboardSummary> adminDashboard(
    String accessToken, {
    bool forceRefresh = false,
    String? from,
    String? to,
  }) async {
    if (failDashboard) throw Exception('Analytics unavailable');
    return AdminDashboardSummary(
      totalDeliveriesToday: 12,
      activeBatches: 2,
      availableRiders: 3,
      pendingBookings: 5,
      totalOrders: 120,
      completedOrders: 100,
      inTransitOrders: 8,
      failedOrders: 4,
      ordersToday: 12,
      completedToday: 9,
      inTransitToday: 2,
      failedToday: 1,
      completionRatePercent: 83,
      trainingDataCount: 6806,
      weeklyVolume: const [
        WeeklyVolumePoint(date: '2026-10-26', orderCount: 14),
        WeeklyVolumePoint(date: '2026-10-27', orderCount: 22),
        WeeklyVolumePoint(date: '2026-10-28', orderCount: 9),
      ],
      riderLeaderboard: leaderboard,
    );
  }

  @override
  Future<String> exportOrdersCsv(
    String accessToken, {
    String? from,
    String? to,
  }) async => 'reference,status\nRE-1,delivered\nRE-2,in_transit\n';

  @override
  Future<List<InviteCodeSummary>> inviteCodes(
    String accessToken, {
    bool forceRefresh = false,
  }) async {
    if (failInvites) throw Exception('Invite codes unavailable');
    return invites;
  }

  @override
  Future<RiderAnalyticsSummary> riderAnalytics(
    String accessToken,
    String riderId, {
    String? from,
    String? to,
    bool forceRefresh = false,
  }) async {
    if (failRiderAnalytics) throw Exception('Rider analytics unavailable');
    return RiderAnalyticsSummary(
      riderProfileId: riderId,
      riderName: 'Pedro Penduko',
      completedDeliveries: 42,
      failedAttempts: 2,
      completionRate: 95,
      batchesAssigned: 6,
      deliveriesByDate: riderDays,
      dateRangeFrom: '2026-10-26',
      dateRangeTo: '2026-11-01',
    );
  }

  @override
  Future<BusinessSettings> businessSettings(
    String accessToken, {
    bool forceRefresh = false,
  }) async => const BusinessSettings(
    deliveryFeePhp: 100,
    riderCommissionPhp: 40,
    cutoffTime: '20:00',
    dailyCapacity: 150,
  );

  @override
  Future<void> updateDailyCapacity(String accessToken, int limit) async {
    capacityUpdates.add(limit);
  }

  @override
  Future<BusinessSettings> updateBusinessSettings(
    String accessToken, {
    int? deliveryFeePhp,
    int? riderCommissionPhp,
    String? cutoffTime,
    int? dailyCapacity,
  }) async {
    settingsUpdates.add({
      'deliveryFeePhp': deliveryFeePhp,
      'cutoffTime': cutoffTime,
    });
    return BusinessSettings(
      deliveryFeePhp: (deliveryFeePhp ?? 100).toDouble(),
      riderCommissionPhp: 40,
      cutoffTime: cutoffTime ?? '20:00',
      dailyCapacity: 150,
    );
  }

  @override
  Future<AccountProfile> me(String token) async => const AccountProfile(
    id: 'admin-1',
    fullName: 'Renier Admin',
    email: 'admin@example.test',
    contactNumber: '09171234567',
  );

  @override
  Future<BookingSummary> adminCreateBooking(
    String accessToken,
    AdminCreateOrderInput input,
  ) {
    createdOrders.add(input);
    return _pendingCreate.future;
  }
}

String _isoFromNow(Duration offset) =>
    DateTime.now().toUtc().add(offset).toIso8601String();

/// Two of every status, so both the card builder and the duplicate check see
/// repeated rows.
List<InviteCodeSummary> _invites({int live = 2}) => [
  for (var i = 0; i < live; i++)
    InviteCodeSummary(
      id: 'live-$i',
      code: 'LIVE-00$i',
      status: 'active',
      createdAt: _isoFromNow(const Duration(minutes: -5)),
      expiresAt: _isoFromNow(Duration(minutes: 15 - i)),
      createdByName: 'Renier Admin',
    ),
  for (var i = 0; i < 2; i++)
    InviteCodeSummary(
      id: 'used-$i',
      code: 'USED-00$i',
      status: 'used',
      createdAt: _isoFromNow(const Duration(days: -2)),
      expiresAt: _isoFromNow(const Duration(days: -2, minutes: 20)),
      usedAt: _isoFromNow(const Duration(days: -2, minutes: 5)),
      createdByName: 'Renier Admin',
      usedByName: 'Member $i',
    ),
  for (var i = 0; i < 2; i++)
    InviteCodeSummary(
      id: 'expired-$i',
      code: 'EXPD-00$i',
      status: 'expired',
      createdAt: _isoFromNow(const Duration(days: -1)),
      expiresAt: _isoFromNow(const Duration(days: -1, minutes: 20)),
    ),
];

class _Session extends SessionNotifier {
  _Session(super.repo, super.ref) {
    state = const SessionUser(
      id: 'admin-1',
      fullName: 'Renier Admin',
      email: 'admin@example.test',
      contactNumber: '09171234567',
      role: UserRole.admin,
      registrationStatus: RegistrationStatus.approved,
      isActive: true,
      accessToken: 'admin-token',
      emailVerifiedAt: '2026-10-01T00:00:00Z',
    );
  }
}

Future<void> _mount(
  WidgetTester tester,
  Widget screen,
  _Repository repo, {
  double width = 390,
  double height = 850,
}) {
  return pumpScreenForSemantics(
    tester,
    screen,
    width: width,
    height: height,
    wrap: (app) => ProviderScope(
      overrides: [
        backendRepositoryProvider.overrideWithValue(repo),
        effectiveDeveloperModeProvider.overrideWithValue(false),
        sessionProvider.overrideWith((ref) => _Session(repo, ref)),
      ],
      child: app,
    ),
  );
}

/// The whole-screen guard, used whenever no modal route is open.
void _expectGuard(WidgetTester tester) {
  expectEveryRenderedKeyPublished(tester);
  expectNoDuplicateIdentifiers(tester);
}

/// The guard for a state with a dialog, date picker or bottom sheet open.
///
/// A modal barrier blocks the semantics of the route beneath it — on a handset
/// as in this tree — so the page's own ids are correctly absent while the
/// dialog is up, yet the page's widgets are still onstage for `find`. Checking
/// the page as well would fail on correct behaviour, so the check is scoped to
/// the topmost dialog's subtree.
void _expectModalGuard(WidgetTester tester, Finder modal) {
  expect(modal, findsWidgets, reason: 'the modal is expected to be open');
  final published = publishedIdentifiers(tester).toSet();
  final missing = <String>{};
  for (final element
      in find
          .descendant(
            of: modal.last,
            matching: find.byWidgetPredicate((_) => true),
          )
          .evaluate()) {
    final key = element.widget.key;
    if (key is! ValueKey<String>) continue;
    if (!isVocabularyId(key.value)) continue;
    if (!published.contains(key.value)) missing.add(key.value);
  }
  expect(
    missing,
    isEmpty,
    reason:
        'these dialog widgets carry a TestKeys key, but the id never reached '
        'the semantics tree — wrap them in TestKeys.semantics',
  );
  expectNoDuplicateIdentifiers(tester);
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _enter(WidgetTester tester, Key key, String text) async {
  final target = find.byKey(key);
  await tester.ensureVisible(target);
  await tester.enterText(target, text);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    dotenv.loadFromString(
      envString: 'API_BASE_URL=https://renier-api-staging.up.railway.app',
    );
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  group('AI insights', () {
    testWidgets('loaded model cards and forecast publish cleanly', (
      tester,
    ) async {
      await _mount(tester, const AdminAiInsightsScreen(), _Repository());
      expect(find.text('Booking predictions'), findsOneWidget);
      expect(find.byKey(TestKeys.adminAiForecastEmpty), findsNothing);
      expect(find.byKey(TestKeys.adminAiInsightsError), findsNothing);
      _expectGuard(tester);

      // The overflow menu carries no TestKeys id of its own (none exists in
      // the vocabulary); opening it must still not introduce a duplicate.
      await _tap(tester, find.byTooltip('More options'));
      expect(find.text('Update predictions'), findsOneWidget);
      expectNoDuplicateIdentifiers(tester);
      await tester.tap(find.text('Update predictions'));
      await tester.pumpAndSettle();
      _expectGuard(tester);
    });

    testWidgets('forecast empty state publishes its id', (tester) async {
      await _mount(
        tester,
        const AdminAiInsightsScreen(),
        _Repository(forecastAvailable: false),
      );
      expectPublished(tester, TestKeys.adminAiForecastEmpty);
      _expectGuard(tester);
    });

    testWidgets('load failure publishes the error card', (tester) async {
      await _mount(
        tester,
        const AdminAiInsightsScreen(),
        _Repository(failAiStatus: true),
      );
      expectPublished(tester, TestKeys.adminAiInsightsError);
      _expectGuard(tester);
    });
  });

  group('Analytics', () {
    Future<void> openExport(WidgetTester tester) async {
      await tester.tap(find.byKey(TestKeys.adminAnalyticsExport));
      await tester.pumpAndSettle();
      expect(find.byType(CircularProgressIndicator), findsNothing);
    }

    testWidgets('summary, leaderboard rows and export dialog publish', (
      tester,
    ) async {
      final repo = _Repository();
      // Tall enough that the whole leaderboard is laid out onstage.
      await _mount(tester, const AdminAnalyticsScreen(), repo, height: 1600);
      expect(find.text('Reports'), findsOneWidget);
      expectPublished(tester, TestKeys.adminAnalyticsExport);
      expectPublished(tester, TestKeys.adminAnalyticsDateRange);
      expect(
        find.text('Counts bookings by delivery date in the selected range.'),
        findsOneWidget,
      );
      expect(
        find.text(
          'Completion rate: delivered bookings out of all bookings in the range, including cancelled and unfinished ones.',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          'Failed attempts: bookings whose latest delivery attempt failed.',
        ),
        findsOneWidget,
      );
      expect(find.text('Last 7 days of the range.'), findsOneWidget);
      for (final entry in repo.leaderboard) {
        expectPublished(
          tester,
          TestKeys.adminAnalyticsRiderRow(entry.riderProfileId),
        );
      }
      _expectGuard(tester);

      await openExport(tester);
      _expectModalGuard(tester, find.byType(AlertDialog));
      expectPublished(tester, TestKeys.adminAnalyticsExportClose);
      expectPublished(tester, TestKeys.adminAnalyticsExportCopy);
      await tester.tap(find.byKey(TestKeys.adminAnalyticsExportClose));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      _expectGuard(tester);

      // Copy awaits the clipboard write; answer it as the platform would.
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async => null,
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await openExport(tester);
      await tester.tap(find.byKey(TestKeys.adminAnalyticsExportCopy));
      await tester.pumpAndSettle();
      expect(
        find.text('Data copied. Paste it into a spreadsheet.'),
        findsOneWidget,
      );
      _expectGuard(tester);
    });

    testWidgets('date range picker opens and closes without losing ids', (
      tester,
    ) async {
      // Tall enough that the whole leaderboard is laid out onstage; rows
      // built in the scroll cache below the fold have no semantics yet.
      await _mount(
        tester,
        const AdminAnalyticsScreen(),
        _Repository(),
        height: 1600,
      );
      await _tap(tester, find.byKey(TestKeys.adminAnalyticsDateRange));
      // The Material range picker has no TestKeys ids; the check is that
      // opening it publishes nothing twice.
      _expectModalGuard(tester, find.byType(DateRangePickerDialog));
      tester.state<NavigatorState>(find.byType(Navigator).last).pop();
      await tester.pumpAndSettle();
      expect(find.byType(DateRangePickerDialog), findsNothing);
      expectPublished(tester, TestKeys.adminAnalyticsDateRange);
      _expectGuard(tester);
    });

    // Tapping a leaderboard row pushes /admin/analytics/riders/:id through
    // GoRouter; the destination is covered directly by the rider detail
    // tests below, so the row is asserted published but not tapped.

    testWidgets('empty leaderboard publishes its empty state', (tester) async {
      await _mount(
        tester,
        const AdminAnalyticsScreen(),
        _Repository(leaderboard: const []),
        height: 1600,
      );
      expectPublished(tester, TestKeys.adminAnalyticsLeaderboardEmpty);
      _expectGuard(tester);
    });

    testWidgets('load failure publishes the error card', (tester) async {
      await _mount(
        tester,
        const AdminAnalyticsScreen(),
        _Repository(failDashboard: true),
      );
      expectPublished(tester, TestKeys.adminAnalyticsError);
      expect(
        find.text("We couldn't load the report. Pull down to try again."),
        findsOneWidget,
      );
      expect(find.text('Report unavailable'), findsOneWidget);
      expectPublished(tester, TestKeys.adminAnalyticsDateRange);
      _expectGuard(tester);
    });
  });

  group('Invite codes', () {
    testWidgets('stats, filters and one live code publish across filters', (
      tester,
    ) async {
      await _mount(
        tester,
        const AdminInviteCodesScreen(),
        _Repository(invites: _invites(live: 1)),
        height: 1600,
      );
      for (final key in [
        TestKeys.adminInviteStatPending,
        TestKeys.adminInviteStatUsed,
        TestKeys.adminInviteStatExpired,
        TestKeys.adminInviteCopy('live-0'),
        for (final label in ['All', 'Live', 'Used', 'Expired'])
          TestKeys.adminInviteFilter(label),
      ]) {
        expectPublished(tester, key);
      }
      _expectGuard(tester);

      for (final label in ['Live', 'Used', 'Expired', 'All']) {
        await _tap(tester, find.byKey(TestKeys.adminInviteFilter(label)));
        expect(find.byKey(TestKeys.adminInviteEmpty), findsNothing);
        _expectGuard(tester);
      }

      await _tap(tester, find.byKey(TestKeys.adminInviteCopy('live-0')));
      expect(find.text('Invite code copied to clipboard'), findsOneWidget);
      _expectGuard(tester);
    });

    // Each live invite publishes its own selectable copy action.
    testWidgets('two live codes publish distinct copy ids', (tester) async {
      await _mount(
        tester,
        const AdminInviteCodesScreen(),
        _Repository(),
        height: 1600,
      );
      _expectGuard(tester);
      expectPublished(tester, TestKeys.adminInviteCopy('live-0'));
      expectPublished(tester, TestKeys.adminInviteCopy('live-1'));
    });

    testWidgets('a filter with no matches publishes the empty state', (
      tester,
    ) async {
      await _mount(
        tester,
        const AdminInviteCodesScreen(),
        _Repository(invites: _invites(live: 0)),
      );
      await _tap(tester, find.byKey(TestKeys.adminInviteFilter('Live')));
      expect(find.text('Nothing in this filter'), findsOneWidget);
      expectPublished(tester, TestKeys.adminInviteEmpty);
      expect(
        find.text(
          'No invite codes match the selected status. Choose a different status.',
        ),
        findsOneWidget,
      );
      _expectGuard(tester);
    });

    testWidgets('no codes at all publishes the empty state', (tester) async {
      await _mount(
        tester,
        const AdminInviteCodesScreen(),
        _Repository(invites: const []),
      );
      expect(find.text('No invite codes yet'), findsOneWidget);
      expect(
        find.text(
          'Create a code from Home to invite a member without a Diecast Philippines (DCPH) ID.',
        ),
        findsOneWidget,
      );
      expectPublished(tester, TestKeys.adminInviteEmpty);
      _expectGuard(tester);
    });

    testWidgets('load failure publishes the error card', (tester) async {
      await _mount(
        tester,
        const AdminInviteCodesScreen(),
        _Repository(failInvites: true),
      );
      expectPublished(tester, TestKeys.adminInviteError);
      expect(
        find.text(
          "We couldn't load invite codes. Go back and open this screen again.",
        ),
        findsOneWidget,
      );
      _expectGuard(tester);
    });
  });

  group('Admin settings (profile)', () {
    testWidgets('retention subtitle shows Unavailable after failure', (
      tester,
    ) async {
      await _mount(
        tester,
        const Scaffold(body: AdminProfileScreen()),
        _Repository(failRetention: true),
        height: 2400,
      );
      expect(find.text('Unavailable'), findsOneWidget);
      expect(find.text('Loading...'), findsNothing);
      expectPublished(tester, TestKeys.adminProfileRetention);
    });

    // Tall enough to keep every settings row onstage at phone width; the
    // screen is a lazy ListView, so rows past the fold are not built.
    Future<_Repository> mountProfile(WidgetTester tester) async {
      final repo = _Repository();
      await _mount(
        tester,
        const Scaffold(body: AdminProfileScreen()),
        repo,
        height: 2400,
      );
      return repo;
    }

    testWidgets('every settings row and the sign-out button publish', (
      tester,
    ) async {
      await mountProfile(tester);
      expect(find.text('Open reports'), findsOneWidget);
      for (final key in [
        TestKeys.adminProfileHeader,
        TestKeys.adminProfileAnalytics,
        TestKeys.adminProfileCutoffTime,
        TestKeys.adminProfileRetention,
        TestKeys.adminProfileCapacity,
        TestKeys.adminProfileDeliveryFee,
        TestKeys.adminProfilePushPreferences,
        TestKeys.adminProfileExport,
        TestKeys.adminProfileEditProfile,
        TestKeys.adminProfileChangeEmail,
        TestKeys.adminProfileChangePassword,
        TestKeys.downloadMyData,
        TestKeys.adminProfileHelpFaqs,
        TestKeys.adminProfileDeliveryGuidelines,
        TestKeys.adminProfileContactSupport,
        TestKeys.adminProfileTermsOfService,
        TestKeys.adminProfilePrivacyPolicy,
        TestKeys.adminProfileLogout,
      ]) {
        expectPublished(tester, key);
      }
      _expectGuard(tester);

      // Export waits for a share or copy action.
      await tester.tap(find.byKey(TestKeys.adminProfileExport));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Export ready'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
      _expectGuard(tester);
    });

    // The navigation rows (Analytics, Push Preferences, account and support
    // pages) push GoRouter routes whose destinations are other screens'
    // tests; they are asserted published above but not followed here.

    testWidgets('cutoff dialog publishes field, cancel and save', (
      tester,
    ) async {
      final repo = await mountProfile(tester);
      await _tap(tester, find.byKey(TestKeys.adminProfileCutoffTime));
      _expectModalGuard(tester, find.byType(AlertDialog));
      expectPublished(tester, TestKeys.adminProfileCutoffField);
      expectPublished(tester, TestKeys.adminProfileCutoffCancel);
      expectPublished(tester, TestKeys.adminProfileCutoffSave);
      expect(
        find.text(
          "Bookings made at or after this time can't be picked up tomorrow; the earliest pickup becomes the day after. Same-day requests close at this time.",
        ),
        findsOneWidget,
      );

      await _tap(tester, find.byKey(TestKeys.adminProfileCutoffField));
      expect(find.byType(TimePickerDialog), findsOneWidget);
      final picker = tester.widget<TimePickerDialog>(
        find.byType(TimePickerDialog),
      );
      expect(picker.initialTime, const TimeOfDay(hour: 20, minute: 0));
      await _tap(tester, find.text('Cancel').last);
      expect(find.text('8:00 PM (Philippine time)'), findsNWidgets(2));
      _expectModalGuard(tester, find.byType(AlertDialog));

      await _tap(tester, find.byKey(TestKeys.adminProfileCutoffCancel));
      expect(find.byType(AlertDialog), findsNothing);
      _expectGuard(tester);

      await _tap(tester, find.byKey(TestKeys.adminProfileCutoffTime));
      await _tap(tester, find.byKey(TestKeys.adminProfileCutoffField));
      tester
          .state<NavigatorState>(find.byType(Navigator).last)
          .pop(const TimeOfDay(hour: 19, minute: 30));
      await tester.pumpAndSettle();
      expect(find.text('7:30 PM (Philippine time)'), findsOneWidget);
      await _tap(tester, find.byKey(TestKeys.adminProfileCutoffSave));
      expect(repo.settingsUpdates.single['cutoffTime'], '19:30');
      _expectGuard(tester);
    });

    testWidgets('capacity dialog publishes field, cancel and save', (
      tester,
    ) async {
      final repo = await mountProfile(tester);
      await _tap(tester, find.byKey(TestKeys.adminProfileCapacity));
      _expectModalGuard(tester, find.byType(AlertDialog));
      expectPublished(tester, TestKeys.adminProfileCapacityField);
      expectPublished(tester, TestKeys.adminProfileCapacityCancel);
      expectPublished(tester, TestKeys.adminProfileCapacitySave);

      await _tap(tester, find.byKey(TestKeys.adminProfileCapacityCancel));
      _expectGuard(tester);

      await _tap(tester, find.byKey(TestKeys.adminProfileCapacity));
      await _enter(tester, TestKeys.adminProfileCapacityField, '0');
      await _tap(tester, find.byKey(TestKeys.adminProfileCapacitySave));
      expect(find.text('Enter at least 1 booking.'), findsOneWidget);
      await _enter(tester, TestKeys.adminProfileCapacityField, '10000');
      await _tap(tester, find.byKey(TestKeys.adminProfileCapacitySave));
      expect(
        find.text('Enter at most 9999 bookings per delivery date.'),
        findsOneWidget,
      );
      await _enter(tester, TestKeys.adminProfileCapacityField, '200');
      await _tap(tester, find.byKey(TestKeys.adminProfileCapacitySave));
      expect(repo.capacityUpdates, [200]);
      expect(find.text('Daily booking limit set to 200.'), findsOneWidget);
      _expectGuard(tester);
    });

    testWidgets('delivery fee dialog publishes field, cancel and save', (
      tester,
    ) async {
      final repo = await mountProfile(tester);
      await _tap(tester, find.byKey(TestKeys.adminProfileDeliveryFee));
      _expectModalGuard(tester, find.byType(AlertDialog));
      expectPublished(tester, TestKeys.adminProfileFeeField);
      expectPublished(tester, TestKeys.adminProfileFeeCancel);
      expectPublished(tester, TestKeys.adminProfileFeeSave);
      expect(
        find.text(
          'Flat fee. Cash on delivery (COD) items are paid by the recipient. Applies to bookings made after you save. Existing bookings keep their fee.',
        ),
        findsOneWidget,
      );

      await _tap(tester, find.byKey(TestKeys.adminProfileFeeCancel));
      _expectGuard(tester);

      await _tap(tester, find.byKey(TestKeys.adminProfileDeliveryFee));
      await _enter(tester, TestKeys.adminProfileFeeField, '');
      await _tap(tester, find.byKey(TestKeys.adminProfileFeeSave));
      expect(find.text('Enter an amount in pesos, like 100.'), findsOneWidget);
      await _enter(tester, TestKeys.adminProfileFeeField, '100001');
      await _tap(tester, find.byKey(TestKeys.adminProfileFeeSave));
      expect(
        find.text('Enter a delivery fee of at most 100000 pesos.'),
        findsOneWidget,
      );
      await _enter(tester, TestKeys.adminProfileFeeField, '120');
      await _tap(tester, find.byKey(TestKeys.adminProfileFeeSave));
      expect(repo.settingsUpdates.single['deliveryFeePhp'], 120);
      _expectGuard(tester);
    });

    testWidgets('sign-out confirmation opens over published ids', (
      tester,
    ) async {
      await mountProfile(tester);
      await _tap(tester, find.byKey(TestKeys.adminProfileLogout));
      expect(
        find.text('Do you want to sign out of the admin app?'),
        findsOneWidget,
      );
      _expectModalGuard(tester, find.byType(AlertDialog));
      // Dismiss rather than confirm: confirming logs the fake session out,
      // which only clears state in this harness and has no screen to show.
      await _tap(tester, find.text('Cancel'));
      expect(find.byType(AlertDialog), findsNothing);
      _expectGuard(tester);
    });
  });

  group('Rider detail', () {
    testWidgets('loaded rider stats and daily rows publish cleanly', (
      tester,
    ) async {
      // This screen's loaded state carries no TestKeys ids; the guard proves
      // that nothing on it publishes twice and that the error id stays away.
      await _mount(
        tester,
        const AdminRiderDetailScreen(
          riderId: 'rider-1',
          riderName: 'Pedro Penduko',
          from: '2026-10-26',
          to: '2026-11-01',
        ),
        _Repository(),
      );
      expect(find.text('Deliveries per day'), findsOneWidget);
      expect(find.text('Completion rate'), findsOneWidget);
      expect(find.text('Batches assigned'), findsOneWidget);
      expect(
        find.text(
          "Share of this rider's finished deliveries in this period that were delivered.",
        ),
        findsOneWidget,
      );
      expect(
        find.text('Bookings whose latest attempt failed.'),
        findsOneWidget,
      );
      expect(
        find.text('Batches assigned are counted by batch date in this period.'),
        findsOneWidget,
      );
      expect(find.text('Oct 26 - Nov 1'), findsOneWidget);
      expect(find.byKey(TestKeys.adminRiderDetailError), findsNothing);
      _expectGuard(tester);
    });

    testWidgets('rider with no deliveries renders without the chart', (
      tester,
    ) async {
      await _mount(
        tester,
        const AdminRiderDetailScreen(riderId: 'rider-1'),
        _Repository(riderDays: const []),
      );
      expect(find.text('Deliveries per day'), findsNothing);
      _expectGuard(tester);
    });

    testWidgets('load failure publishes the error card', (tester) async {
      await _mount(
        tester,
        const AdminRiderDetailScreen(riderId: 'rider-1'),
        _Repository(failRiderAnalytics: true),
      );
      expectPublished(tester, TestKeys.adminRiderDetailError);
      expect(
        find.text(
          "We couldn't load rider data. Go back and open this screen again.",
        ),
        findsOneWidget,
      );
      _expectGuard(tester);
    });
  });

  group('Create order', () {
    Future<void> fillAddresses(WidgetTester tester) async {
      await _enter(
        tester,
        TestKeys.adminCreateOrderPickupAddress,
        '24 Rizal Street, Malolos, Bulacan',
      );
      await _enter(
        tester,
        TestKeys.adminCreateOrderDropoffAddress,
        '88 Katipunan Avenue, Quezon City',
      );
      await _enter(
        tester,
        TestKeys.adminCreateOrderRecipientName,
        'Maria Santos',
      );
      await _enter(
        tester,
        TestKeys.adminCreateOrderRecipientContact,
        '09181234567',
      );
    }

    Future<void> fillParcel(WidgetTester tester) async {
      await _enter(tester, TestKeys.adminCreateOrderItemLength, '30');
      await _enter(tester, TestKeys.adminCreateOrderItemWidth, '20');
      await _enter(tester, TestKeys.adminCreateOrderItemHeight, '15');
      await _enter(tester, TestKeys.adminCreateOrderItemWeight, '1.5');
    }

    Future<void> next(WidgetTester tester) =>
        _tap(tester, find.byKey(TestKeys.adminCreateOrderNext));

    testWidgets('every stage publishes its fields and navigation', (
      tester,
    ) async {
      final repo = _Repository();
      await _mount(tester, const AdminCreateOrderScreen(), repo);

      // Stage 1: Addresses. No Back button on the first stage.
      expect(find.text('Step 1 of 4: Addresses'), findsOneWidget);
      for (final key in [
        TestKeys.adminCreateOrderStepIndicator,
        TestKeys.adminCreateOrderHeaderBack,
        TestKeys.adminCreateOrderNext,
        TestKeys.adminCreateOrderSenderName,
        TestKeys.adminCreateOrderSenderContact,
        TestKeys.adminCreateOrderPickupAddress,
        TestKeys.adminCreateOrderDropoffAddress,
        TestKeys.adminCreateOrderRecipientName,
        TestKeys.adminCreateOrderRecipientContact,
      ]) {
        expectPublished(tester, key);
      }
      expect(find.byKey(TestKeys.adminCreateOrderBack), findsNothing);
      _expectGuard(tester);

      // Validation errors on an incomplete stage keep every id.
      await next(tester);
      expect(find.text('Step 1 of 4: Addresses'), findsOneWidget);
      _expectGuard(tester);

      await fillAddresses(tester);
      await next(tester);

      // Stage 2: Parcel, before and after Cash on Delivery reveals its field.
      expect(find.text('Step 2 of 4: Parcel'), findsOneWidget);
      for (final key in [
        TestKeys.adminCreateOrderBack,
        TestKeys.adminCreateOrderItemLength,
        TestKeys.adminCreateOrderItemWidth,
        TestKeys.adminCreateOrderItemHeight,
        TestKeys.adminCreateOrderItemWeight,
        TestKeys.adminCreateOrderItemDescription,
        TestKeys.adminCreateOrderPaymentOnDelivery,
      ]) {
        expectPublished(tester, key);
      }
      expect(find.byKey(TestKeys.adminCreateOrderCodAmount), findsNothing);
      _expectGuard(tester);

      await fillParcel(tester);
      await _tap(
        tester,
        find.byKey(TestKeys.adminCreateOrderPaymentOnDelivery),
      );
      expectPublished(tester, TestKeys.adminCreateOrderCodAmount);
      _expectGuard(tester);
      await _enter(tester, TestKeys.adminCreateOrderCodAmount, '2500');
      await next(tester);

      // Stage 3: Schedule.
      expect(find.text('Step 3 of 4: Schedule'), findsOneWidget);
      for (final key in [
        TestKeys.adminCreateOrderPickupDate,
        TestKeys.adminCreateOrderDeliveryDate,
        for (final window in TimeWindowPreference.values)
          TestKeys.adminCreateOrderTimeWindowOption(window.name),
      ]) {
        expectPublished(tester, key);
      }
      _expectGuard(tester);

      await _tap(
        tester,
        find.byKey(
          TestKeys.adminCreateOrderTimeWindowOption(
            TimeWindowPreference.afternoon.name,
          ),
        ),
      );
      _expectGuard(tester);

      for (final dateKey in [
        TestKeys.adminCreateOrderPickupDate,
        TestKeys.adminCreateOrderDeliveryDate,
      ]) {
        await _tap(tester, find.byKey(dateKey));
        // The Material date picker carries no TestKeys ids of its own.
        _expectModalGuard(tester, find.byType(DatePickerDialog));
        await _tap(tester, find.text('Cancel'));
        expect(find.byType(DatePickerDialog), findsNothing);
        _expectGuard(tester);
      }
      await next(tester);

      // Stage 4: Review, where Next becomes Submit.
      expect(find.text('Step 4 of 4: Review'), findsOneWidget);
      for (final key in [
        TestKeys.adminCreateOrderSubmit,
        TestKeys.adminCreateOrderBack,
        TestKeys.adminCreateOrderReviewEditAddresses,
        TestKeys.adminCreateOrderReviewEditParcel,
        TestKeys.adminCreateOrderReviewEditSchedule,
      ]) {
        expectPublished(tester, key);
      }
      expect(find.byKey(TestKeys.adminCreateOrderNext), findsNothing);
      _expectGuard(tester);

      // Back from Review returns to Schedule with Next restored.
      await _tap(tester, find.byKey(TestKeys.adminCreateOrderBack));
      expect(find.text('Step 3 of 4: Schedule'), findsOneWidget);
      expectPublished(tester, TestKeys.adminCreateOrderNext);
      _expectGuard(tester);
      await next(tester);

      // Each review Edit jumps to its stage, then "Save and review" returns.
      for (final (editKey, title) in [
        (TestKeys.adminCreateOrderReviewEditAddresses, 'Step 1 of 4'),
        (TestKeys.adminCreateOrderReviewEditParcel, 'Step 2 of 4'),
        (TestKeys.adminCreateOrderReviewEditSchedule, 'Step 3 of 4'),
      ]) {
        await _tap(tester, find.byKey(editKey));
        expect(find.textContaining(title), findsOneWidget);
        expect(find.text('Save and review'), findsOneWidget);
        expectPublished(tester, TestKeys.adminCreateOrderNext);
        _expectGuard(tester);
        await next(tester);
        expect(find.text('Step 4 of 4: Review'), findsOneWidget);
        _expectGuard(tester);
      }

      // Submitting holds the request open; ids must survive the busy state.
      await _tap(tester, find.byKey(TestKeys.adminCreateOrderSubmit));
      expect(repo.createdOrders, hasLength(1));
      expect(find.text('Creating...'), findsOneWidget);
      expectPublished(tester, TestKeys.adminCreateOrderSubmit);
      _expectGuard(tester);
      expect(tester.takeException(), isNull);
    });

    // Completing a submit calls context.pop through GoRouter, which this
    // MaterialApp-hosted harness does not provide; the success path and its
    // pop are covered by admin_create_order_stage_test.dart.
  });
}
