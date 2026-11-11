import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:renier_express/config/app_theme.dart';
import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/screens/admin/admin_batch_detail_screen.dart';
import 'package:renier_express/screens/admin/admin_coverage_screen.dart';
import 'package:renier_express/screens/admin/admin_generate_batches_flow_screen.dart';
import 'package:renier_express/screens/admin/admin_home_screen.dart';
import 'package:renier_express/screens/admin/admin_orders_screen.dart';
import 'package:renier_express/screens/admin/batch_add_orders_screen.dart';
import 'package:renier_express/screens/admin/batch_split_screen.dart';
import 'package:renier_express/screens/admin/member_review_screen.dart';
import 'package:renier_express/screens/admin/regenerate_batches_screen.dart';
import 'package:renier_express/screens/admin/rider_form_screen.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';
import 'package:renier_express/utils/api_exception.dart';
import 'package:renier_express/utils/philippine_time.dart';

import 'support/form_test_fonts.dart';
import 'support/semantics_assertions.dart';
import 'fixtures/coverage_fixture.dart';

/// Runtime half of the automation-id guard for the admin core screens: the
/// dashboard, Manage (batches / members / riders / orders), batch detail and
/// the generate-batches flow.
///
/// Every state below is rendered with at least two rows wherever the screen
/// lists something, so a list row that reuses one shared constant shows up as
/// a duplicate identifier instead of passing quietly.

// ---------------------------------------------------------------------------
// Fakes
// ---------------------------------------------------------------------------

class _FakeRepository extends BackendRepository {
  _FakeRepository() : super(ApiClient());

  // Dashboard
  List<PendingMember> pendingMembersList = const [];
  AdminDashboardSummary dashboard = _dashboard();
  Object? dashboardError;
  Map<String, dynamic> inviteCode = const {
    'code': 'INV-ABC123',
    'expiresInMinutes': 20,
  };

  // Manage
  List<BookingSummary> orders = const [];
  int? ordersTotal;
  bool ordersHasMore = false;
  Object? ordersError;
  List<AdminMemberSummary> members = const [];
  List<AdminRiderSummary> riders = const [];
  String? photoUrl;

  // Batches
  List<BatchSummary> batchList = const [];

  /// What `batches()` returns once generation has run. Defaults to
  /// [batchList] so a screen that never generates sees one consistent list.
  List<BatchSummary>? batchesAfterGeneration;
  Map<String, BatchDetail> details = const {};
  Object? detailError;
  List<BatchStopDetail> eligibleStops = const [];
  Object? eligibleError;
  Object? batchesError;

  // Generate flow
  BatchPreviewSummary? preview;
  Object? previewError;
  CapacitySummary? capacitySummary;
  List<BatchStopDetail> unassignedAfterGeneration = const [];
  Object? generateError;
  bool generationCalled = false;
  bool draftsGenerated = false;
  Completer<void>? generationGate;

  @override
  Future<List<PendingMember>> pendingMembers(
    String accessToken, {
    bool forceRefresh = false,
  }) async => pendingMembersList;

  @override
  Future<AdminDashboardSummary> adminDashboard(
    String accessToken, {
    bool forceRefresh = false,
    String? from,
    String? to,
  }) async {
    if (dashboardError != null) throw dashboardError!;
    return dashboard;
  }

  @override
  Future<List<NotificationItem>> notifications(
    String accessToken, {
    bool forceRefresh = false,
    int? limit,
    int? offset,
  }) async => const [];

  @override
  Future<Map<String, dynamic>> generateInviteCode(String accessToken) async =>
      inviteCode;

  @override
  Future<ResultPage<BookingSummary>> adminBookings(
    String accessToken, {
    bool forceRefresh = false,
    int? limit,
    int? offset,
    String? search,
  }) async {
    if (ordersError != null) throw ordersError!;
    return ResultPage(
      items: orders,
      total: ordersTotal ?? orders.length,
      limit: limit ?? orders.length,
      offset: offset ?? 0,
      hasMore: ordersHasMore,
    );
  }

  @override
  Future<List<AdminMemberSummary>> adminMembers(
    String accessToken, {
    bool forceRefresh = false,
  }) async => members;

  bool coverageFails = false;

  @override
  Future<CoverageReport> adminCoverage(
    String accessToken, {
    bool forceRefresh = false,
  }) async {
    if (coverageFails) throw StateError('coverage unavailable');
    return coverageFixture();
  }

  @override
  Future<List<AdminRiderSummary>> adminRiders(
    String accessToken, {
    bool forceRefresh = false,
  }) async => riders;

  @override
  Future<String?> getMemberDcphPhotoUrl(
    String accessToken,
    String memberId,
  ) async => photoUrl;

  @override
  Future<Map<String, dynamic>> createRider(
    String accessToken, {
    required String fullName,
    required String contactNumber,
    required String email,
    required List<String> coverageZone,
    String? vehiclePlate,
  }) async => {'id': 'new-rider', 'temporaryPassword': 'Temporary123!'};

  @override
  Future<List<BatchStopDetail>> unassignedStops(
    String accessToken, {
    required String date,
    bool forceRefresh = false,
  }) async => const [];

  @override
  Future<List<BatchSummary>> batches(
    String accessToken, {
    String? date,
    bool forceRefresh = false,
  }) async {
    if (batchesError != null) {
      // Model an asynchronous API failure after the sheet loader has mounted.
      await Future<void>.delayed(const Duration(milliseconds: 500));
      throw batchesError!;
    }
    if (draftsGenerated && batchesAfterGeneration != null) {
      return batchesAfterGeneration!;
    }
    return batchList;
  }

  @override
  Future<BatchDetail> batchDetail(
    String accessToken,
    String batchId, {
    bool forceRefresh = false,
  }) async {
    if (detailError != null) throw detailError!;
    return details[batchId]!;
  }

  @override
  Future<List<BatchStopDetail>> eligibleStopsForBatch(
    String accessToken,
    String batchId, {
    bool forceRefresh = false,
  }) async {
    if (eligibleError != null) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
      throw eligibleError!;
    }
    return eligibleStops;
  }

  @override
  Future<BatchPreviewSummary> batchPreviewSummary(
    String accessToken,
    DateTime date, {
    bool forceRefresh = false,
  }) async {
    if (previewError != null) throw previewError!;
    return preview!;
  }

  @override
  Future<CapacitySummary> capacity(
    String accessToken,
    DateTime date, {
    bool forceRefresh = false,
  }) async => capacitySummary!;

  @override
  Future<BatchGenerationResult> generateBatches(
    String accessToken, {
    List<String>? availableRiderIds,
    required DateTime date,
    List<({double lat, double lng, String stopId})>? excludedAssignments,
    int? maxStopsPerBatch,
    int? minStopsPerBatch,
  }) async {
    generationCalled = true;
    await generationGate?.future;
    if (generateError != null) throw generateError!;
    draftsGenerated = true;
    return BatchGenerationResult(
      date: _today,
      batches: batchesAfterGeneration ?? batchList,
      unassignedStops: unassignedAfterGeneration,
    );
  }

  @override
  Future<void> discardDraftBatches(
    String accessToken, {
    required DateTime date,
  }) async {
    draftsGenerated = false;
    batchList = const [];
  }

  @override
  Future<void> updateBatch(
    String accessToken,
    String batchId, {
    String? assignedRiderId,
    bool? isConfirmed,
  }) async {}

  @override
  Future<void> optimizeBatchRoute(String accessToken, String batchId) async {}
}

class _FakeSessionNotifier extends SessionNotifier {
  _FakeSessionNotifier(super.repo, super.ref) {
    state = const SessionUser(
      id: 'admin-1',
      email: 'admin@renierexpress.local',
      fullName: 'Renier Admin',
      role: UserRole.admin,
      registrationStatus: RegistrationStatus.approved,
      isActive: true,
      accessToken: 'fake-token',
    );
  }
}

Widget Function(Widget app) _scope(_FakeRepository repo) {
  return (app) => ProviderScope(
    overrides: [
      backendRepositoryProvider.overrideWithValue(repo),
      sessionProvider.overrideWith((ref) => _FakeSessionNotifier(repo, ref)),
    ],
    child: MaterialApp(theme: buildAppTheme(), home: (app as MaterialApp).home),
  );
}

// ---------------------------------------------------------------------------
// Fixtures
// ---------------------------------------------------------------------------

final String _today = DateTime.now().toIso8601String();

AdminDashboardSummary _dashboard() => const AdminDashboardSummary(
  totalDeliveriesToday: 4,
  activeBatches: 2,
  availableRiders: 2,
  pendingBookings: 7,
  totalOrders: 40,
  completedOrders: 12,
  inTransitOrders: 3,
  failedOrders: 1,
  ordersToday: 4,
  completedToday: 1,
  inTransitToday: 2,
  failedToday: 0,
  completionRatePercent: 30,
  trainingDataCount: 0,
);

AdminRiderSummary _rider(
  String id,
  String name, {
  String status = 'available',
  bool isActive = true,
  String zone = 'Bulacan',
}) {
  return AdminRiderSummary(
    id: id,
    profileId: 'profile-$id',
    fullName: name,
    email: '$id@renierexpress.local',
    contactNumber: '09180000001',
    coverageZone: [zone],
    isAvailable: status == 'available',
    status: status,
    currentBatchStopCount: status == 'on_route' ? 3 : 0,
    remainingStops: status == 'on_route' ? 2 : 0,
    completedToday: 1,
    currentBatchId: status == 'on_route' ? 'BATCH-002' : null,
    isActive: isActive,
  );
}

BatchSummary _batch(
  String id, {
  String hub = 'bulacan',
  String status = 'Draft',
  bool isConfirmed = false,
  String? riderId,
  String? riderName,
}) {
  return BatchSummary(
    id: id,
    hub: hub,
    stopCount: 4,
    status: status,
    batchDate: _today,
    isConfirmed: isConfirmed,
    isRouteOptimized: false,
    assignedRiderId: riderId,
    assignedRiderName: riderName,
    pickupCount: 2,
    deliveryCount: 2,
    orderCount: 2,
  );
}

BatchStopDetail _stop(
  String id,
  int index, {
  String type = 'delivery',
  bool sameDay = false,
}) {
  return BatchStopDetail(
    id: id,
    orderId: 'order-$id',
    type: type,
    scheduledDate: _today,
    address: 'Marilao, Bulacan',
    latitude: 14.75 + index / 100,
    longitude: 120.95 + index / 100,
    contactName: 'Recipient $index',
    contactNumber: '0917000000$index',
    assignedHub: 'bulacan',
    isCompleted: false,
    createdAt: _today,
    routeSequenceIndex: index,
    referenceCode: 'RE-2026-00$index',
    preferredPickupDate: sameDay ? _today : null,
    preferredDeliveryDate: sameDay ? _today : null,
    recipientName: 'Recipient $index',
    pickupAddress: 'Makati City',
    dropoffAddress: 'Marilao, Bulacan',
  );
}

BatchDetail _detail(String id, List<BatchStopDetail> stops) {
  return BatchDetail(
    id: id,
    hub: 'bulacan',
    stopCount: stops.length,
    batchDate: _today,
    isConfirmed: false,
    isRouteOptimized: false,
    canEdit: true,
    status: 'draft',
    stops: stops,
    assignedRiderId: 'rider-1',
    assignedRiderName: 'Carlos Rider',
    assignedRiderCoverageZone: const ['Bulacan'],
  );
}

BookingSummary _order(String id, String code, String status) {
  return BookingSummary(
    id: id,
    referenceCode: code,
    recipientName: 'Jordan Cruz',
    senderName: 'Alice Member',
    pickupDate: _today,
    deliveryDate: _today,
    status: status,
    pickupAddress: 'Salcedo Village, Makati',
    dropoffAddress: 'Marilao, Bulacan',
    batchId: 'BATCH-001',
    assignedHub: 'makati',
  );
}

final _riders = [
  _rider('rider-1', 'Carlos Rider'),
  _rider('rider-2', 'Olive On Route', status: 'on_route'),
];

// ---------------------------------------------------------------------------
// Assertions
// ---------------------------------------------------------------------------

/// The whole-screen guard: every onstage key is published, none twice.
void _expectClean(WidgetTester tester) {
  expectEveryRenderedKeyPublished(tester);
  expectNoDuplicateIdentifiers(tester);
}

/// The guard scoped to the topmost route's subtree.
///
/// A modal route puts a BlockSemantics barrier over everything below it, so
/// the screen underneath drops out of the semantics tree while its widgets are
/// still onstage for a finder. That is correct (a device cannot select through
/// a sheet either), so with a sheet or dialog open only the sheet is checked.
void _expectCleanWithin(WidgetTester tester, Finder scope) {
  expect(scope, findsWidgets, reason: 'the overlay under test is not open');
  final published = publishedIdentifiers(tester).toSet();
  final missing = <String>{};
  for (final element
      in find
          .descendant(
            of: scope.last,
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
        'these overlay widgets carry a TestKeys key, but the id never '
        'reached the semantics tree — wrap them in TestKeys.semantics',
  );
  expectNoDuplicateIdentifiers(tester);
}

/// The search field's own key is per tab (`admin-manage-search-<tab>`, which
/// the existing widget tests use), while the wrapper publishes the shared
/// `admin.manage.search` id. `find.byKey(TestKeys.adminManageSearch)` therefore
/// finds nothing and [expectPublished] cannot be used; assert the id directly.
void _expectSearchPublished(WidgetTester tester) {
  expect(
    publishedIdentifiers(tester),
    contains(TestKeys.identifierFor(TestKeys.adminManageSearch)),
  );
}

final _sheet = find.byType(BottomSheet);
final _regenerateScreen = find.byType(RegenerateBatchesScreen);
final _dialog = find.byType(Dialog);
final _memberReview = find.byType(MemberReviewScreen);
final _riderForm = find.byType(RiderFormScreen);

Future<void> _tapKey(WidgetTester tester, Key key) async {
  final target = find.byKey(key);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(installFormTestFonts);

  // Router destinations are deliberately not tapped in this bare MaterialApp:
  // their controls are checked here; navigation requires the app's GoRouter.
  const double homeWidth = 390;

  group('AdminHomeScreen', () {
    _FakeRepository homeRepo() => _FakeRepository()
      ..pendingMembersList = const [
        PendingMember(
          id: 'member-1',
          fullName: 'Alice Member',
          email: 'alice@renierexpress.local',
          contactNumber: '09170000001',
        ),
        PendingMember(
          id: 'member-2',
          fullName: 'Ben Pending',
          email: 'ben@renierexpress.local',
          contactNumber: '09170000002',
        ),
        PendingMember(
          id: 'member-3',
          fullName: 'Cara Waiting',
          email: 'cara@renierexpress.local',
          contactNumber: '09170000003',
        ),
      ]
      ..batchList = [_batch('BATCH-001'), _batch('BATCH-002')];

    testWidgets('dashboard publishes stat tiles, actions and pending rows', (
      tester,
    ) async {
      // Tall enough that the whole ListView is built: rows past the cache
      // extent are never built, so they could not be checked at all.
      await pumpScreenForSemantics(
        tester,
        const Scaffold(body: AdminHomeScreen()),
        width: homeWidth,
        height: 1800,
        wrap: _scope(homeRepo()),
      );

      _expectClean(tester);
      for (final key in [
        TestKeys.adminHomeStatDeliveries,
        TestKeys.adminHomeStatBatches,
        TestKeys.adminHomeStatRiders,
        TestKeys.adminHomeStatPending,
        TestKeys.adminGenerateBatches,
        TestKeys.adminHomeViewAllOrders,
        TestKeys.adminHomeAiInsights,
        TestKeys.adminHomeNewManualDelivery,
        TestKeys.adminHomeGenerateInvite,
        TestKeys.adminHomeInviteCodes,
        TestKeys.adminHomePendingMember('member-1'),
        TestKeys.adminHomePendingMember('member-2'),
        TestKeys.adminHomePendingMember('member-3'),
      ]) {
        expectPublished(tester, key);
      }
    });

    testWidgets('dashboard error state publishes its error card', (
      tester,
    ) async {
      await pumpScreenForSemantics(
        tester,
        const Scaffold(body: AdminHomeScreen()),
        width: homeWidth,
        wrap: _scope(
          homeRepo()..dashboardError = ApiException('Dashboard unavailable'),
        ),
      );

      _expectClean(tester);
      expectPublished(tester, TestKeys.adminHomeError);
      expect(
        find.text("We couldn't load the dashboard. Pull down to try again."),
        findsOneWidget,
      );
    });

    testWidgets('invite code dialog publishes close and copy', (tester) async {
      await pumpScreenForSemantics(
        tester,
        const Scaffold(body: AdminHomeScreen()),
        width: homeWidth,
        height: 1800,
        wrap: _scope(homeRepo()),
      );

      // The dialog ticks a one-second countdown forever, so pumpAndSettle
      // would never return; pump past the open animation instead.
      await tester.tap(find.byKey(TestKeys.adminHomeGenerateInvite));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      _expectCleanWithin(tester, _dialog);
      expectPublished(tester, TestKeys.adminInviteDialogClose);
      expectPublished(tester, TestKeys.adminInviteDialogCopy);
      expect(find.text('Invite code created'), findsOneWidget);
      expect(find.text('Codes are used once and must match the uppercase and lowercase letters shown.'), findsOneWidget);

      await tester.tap(find.byKey(TestKeys.adminInviteDialogClose));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(_dialog, findsNothing);
    });

    testWidgets('an expired invite code keeps Close selectable', (
      tester,
    ) async {
      await pumpScreenForSemantics(
        tester,
        const Scaffold(body: AdminHomeScreen()),
        width: homeWidth,
        height: 1800,
        wrap: _scope(
          homeRepo()..inviteCode = const {'code': 'OLD', 'expiresInMinutes': 0},
        ),
      );

      await tester.tap(find.byKey(TestKeys.adminHomeGenerateInvite));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      _expectCleanWithin(tester, _dialog);
      expectPublished(tester, TestKeys.adminInviteDialogClose);
      expect(find.byKey(TestKeys.adminInviteDialogCopy), findsNothing);
      expect(find.text('Code expired - create a new one'), findsOneWidget);

      await tester.tap(find.byKey(TestKeys.adminInviteDialogClose));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    });
  });

  group('AdminCoverageScreen', () {
    testWidgets('publishes the verdict, every area and the way back', (
      tester,
    ) async {
      await pumpScreenForSemantics(
        tester,
        const AdminCoverageScreen(),
        width: 390,
        height: 1600,
        wrap: _scope(_FakeRepository()),
      );
      _expectClean(tester);
      for (final key in [
        TestKeys.adminCoverageBack,
        TestKeys.adminCoverageSummary,
        TestKeys.adminCoverageArea('Pampanga'),
        TestKeys.adminCoverageArea('Laguna'),
        TestKeys.adminCoverageArea('Cavite'),
      ]) {
        expectPublished(tester, key);
      }
    });

    testWidgets('a failed check says so and publishes retry', (tester) async {
      await pumpScreenForSemantics(
        tester,
        const AdminCoverageScreen(),
        width: 390,
        height: 1600,
        wrap: _scope(_FakeRepository()..coverageFails = true),
      );
      _expectClean(tester);
      expect(find.text('Could not check coverage'), findsOneWidget);
      expectPublished(tester, TestKeys.adminCoverageRetry);
    });
  });

  group('AdminOrdersScreen', () {
    _FakeRepository manageRepo() => _FakeRepository()
      ..orders = [
        _order('order-1', 'RE-2026-001', 'pending_pickup'),
        _order('order-2', 'RE-2026-002', 'delivered'),
      ]
      ..members = [
        AdminMemberSummary(
          id: 'member-1',
          fullName: 'Alice Member',
          email: 'alice@renierexpress.local',
          contactNumber: '09170000001',
          registrationStatus: 'approved',
          isActive: true,
          bookingCount: 3,
          createdAt: _today,
          lastBookingAt: _today,
        ),
        AdminMemberSummary(
          id: 'member-2',
          fullName: 'Pending Member',
          email: 'pending@renierexpress.local',
          contactNumber: '09170000002',
          registrationStatus: 'pending',
          isActive: true,
          bookingCount: 0,
          createdAt: _today,
          dcphIdPhotoPath: 'dcph/member-2.jpg',
        ),
        AdminMemberSummary(
          id: 'member-3',
          fullName: 'Suspended Member',
          email: 'suspended@renierexpress.local',
          contactNumber: '09170000003',
          registrationStatus: 'approved',
          isActive: false,
          bookingCount: 1,
          createdAt: _today,
        ),
      ]
      ..riders = _riders
      ..batchList = [
        _batch('BATCH-001'),
        _batch(
          'BATCH-002',
          status: 'Assigned',
          isConfirmed: true,
          riderId: 'rider-2',
          riderName: 'Olive On Route',
        ),
      ];

    Future<void> pumpManage(
      WidgetTester tester,
      _FakeRepository repo, {
      String tab = 'batches',
      double width = 390,
      double height = 1600,
    }) {
      return pumpScreenForSemantics(
        tester,
        AdminOrdersScreen(initialTab: tab),
        width: width,
        height: height,
        wrap: _scope(repo),
      );
    }

    testWidgets('batches tab publishes chrome, filters and batch rows', (
      tester,
    ) async {
      await pumpManage(tester, manageRepo());

      _expectClean(tester);
      for (final key in [
        TestKeys.adminGenerateBatches,
        TestKeys.adminManageRefresh,
        TestKeys.adminManageBatchesTab,
        TestKeys.adminManageMembersTab,
        TestKeys.adminManageDateFilter('batches'),
        TestKeys.adminManageDateClear,
        TestKeys.adminBatchCard('BATCH-001'),
        TestKeys.adminBatchCard('BATCH-002'),
        TestKeys.adminBatchAssign('BATCH-001'),
        TestKeys.adminBatchAssign('BATCH-002'),
      ]) {
        expectPublished(tester, key);
      }
      _expectSearchPublished(tester);
    });

    testWidgets(
      'switching tabs, clearing dates and searching keeps ids published',
      (tester) async {
        await pumpManage(tester, manageRepo());
        await _tapKey(tester, TestKeys.adminManageDateClear);
        _expectClean(tester);
        await _tapKey(tester, TestKeys.adminManageDateFilter('batches'));
        _expectCleanWithin(tester, find.byType(DatePickerDialog));
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
        _expectClean(tester);
        expectPublished(tester, TestKeys.adminManageDateClear);
        await _tapKey(tester, TestKeys.adminManageMembersTab);
        _expectClean(tester);
        _expectSearchPublished(tester);
        await _tapKey(tester, TestKeys.adminManageBatchesTab);
        _expectClean(tester);
        await tester.enterText(
          find.byKey(const ValueKey('admin-manage-search-batches')),
          'no matching batch',
        );
        await tester.pumpAndSettle();
        _expectClean(tester);
        expectPublished(tester, TestKeys.adminManageBatchesEmpty);
        expect(
          find.text('Try a different date, search, or status. Create batches from Home.'),
          findsOneWidget,
        );
      },
    );

    testWidgets('batches tab publishes Load More past twenty batches', (
      tester,
    ) async {
      final repo = manageRepo()
        ..batchList = [
          for (var i = 0; i < 22; i++)
            _batch('BATCH-${i.toString().padLeft(3, '0')}'),
        ];
      // Mounted tall rather than scrolled: rows scrolled past the viewport
      // stay built inside the cache extent but leave the semantics tree, so a
      // scrolled screen would report them as missing when they are fine.
      await pumpManage(tester, repo, height: 7000);

      _expectClean(tester);
      expectPublished(tester, TestKeys.adminManageBatchesLoadMore);
    });

    testWidgets('batches tab empty state is selectable', (tester) async {
      await pumpManage(tester, manageRepo()..batchList = const []);

      _expectClean(tester);
      expectPublished(tester, TestKeys.adminManageBatchesEmpty);
      expect(
        find.text('Try a different date, search, or status. Create batches from Home.'),
        findsOneWidget,
      );
    });

    testWidgets('assign-rider sheet publishes one option per rider', (
      tester,
    ) async {
      await pumpManage(tester, manageRepo());

      await _tapKey(tester, TestKeys.adminBatchAssign('BATCH-001'));

      _expectCleanWithin(tester, _sheet);
      expectPublished(tester, TestKeys.adminBatchAssignOption('rider-1'));
      expectPublished(tester, TestKeys.adminBatchAssignOption('rider-2'));
    });

    testWidgets('assign-rider sheet with no riders shows its empty card', (
      tester,
    ) async {
      await pumpManage(tester, manageRepo()..riders = const []);

      await _tapKey(tester, TestKeys.adminBatchAssign('BATCH-001'));

      _expectCleanWithin(tester, _sheet);
      expectPublished(tester, TestKeys.adminRidersUnavailable);
      expect(
        find.text('Close this panel and add a rider from the Riders tab.'),
        findsOneWidget,
      );
    });

    testWidgets('members tab publishes review, suspend and reactivate', (
      tester,
    ) async {
      await pumpManage(tester, manageRepo(), tab: 'members');

      _expectClean(tester);
      for (final key in [
        TestKeys.adminMemberReviewNow,
        TestKeys.adminPendingApprove('member-2'),
        TestKeys.adminMemberSuspend('member-1'),
        TestKeys.adminMemberReactivate('member-3'),
      ]) {
        expectPublished(tester, key);
      }

      // Review Now narrows the list to the pending row.
      await _tapKey(tester, TestKeys.adminMemberReviewNow);
      _expectClean(tester);
      expectPublished(tester, TestKeys.adminPendingApprove('member-2'));

      // A search nothing matches reaches the empty state.
      await tester.enterText(
        find.byKey(const ValueKey('admin-manage-search-members')),
        'nobody by this name',
      );
      await tester.pumpAndSettle();
      _expectClean(tester);
      expectPublished(tester, TestKeys.adminManageMembersEmpty);
      expect(
        find.text('Try a different search or status to find a member.'),
        findsOneWidget,
      );
    });

    testWidgets('members tab empty state is selectable', (tester) async {
      await pumpManage(
        tester,
        manageRepo()..members = const [],
        tab: 'members',
      );

      _expectClean(tester);
      expectPublished(tester, TestKeys.adminManageMembersEmpty);
      expect(
        find.text('Try a different search or status to find a member.'),
        findsOneWidget,
      );
    });

    testWidgets('member review screen and reason step publish their ids', (
      tester,
    ) async {
      await pumpManage(
        tester,
        manageRepo()..photoUrl = 'https://example.test/dcph/member-2.jpg',
        tab: 'members',
        width: 390,
      );

      await _tapKey(tester, TestKeys.adminPendingApprove('member-2'));

      _expectCleanWithin(tester, _memberReview);
      expectPublished(tester, TestKeys.adminMemberReviewPhoto);
      expect(
        find.text('Verification method: Diecast Philippines (DCPH) ID photo'),
        findsOneWidget,
      );
      expect(
        find.text('DCPH ID photo'),
        findsOneWidget,
      );
      expectPublished(tester, TestKeys.adminMemberApproveConfirm);
      expectPublished(tester, TestKeys.adminMemberRejectConfirm);
      expectPublished(tester, TestKeys.adminMemberReviewClose);

      await _tapKey(tester, TestKeys.adminMemberRejectConfirm);

      _expectCleanWithin(tester, _memberReview);
      for (final reason in const [
        'ID photo is blurry or unreadable',
        'ID photo does not match registration details',
        'ID document appears expired',
        'Suspected fraudulent or altered document',
        'Incomplete ID — photo cut off or partially covered',
      ]) {
        expectPublished(tester, TestKeys.adminRejectReason(reason));
      }
      expectPublished(tester, TestKeys.adminRejectReasonOther);
      expectPublished(tester, TestKeys.adminConfirmRejection);
      expectPublished(tester, TestKeys.adminRejectionBack);

      await _tapKey(tester, TestKeys.adminRejectReasonOther);

      _expectCleanWithin(tester, _memberReview);
      expectPublished(tester, TestKeys.adminRejectionReasonField);
      await tester.enterText(
        find.byKey(TestKeys.adminRejectionReasonField),
        'Please provide a complete photo of your current ID.',
      );
      await tester.pumpAndSettle();
      _expectCleanWithin(tester, _memberReview);
      expectPublished(tester, TestKeys.adminConfirmRejection);
    });

    testWidgets('riders tab publishes Add Rider, cards and menus', (
      tester,
    ) async {
      await pumpManage(tester, manageRepo(), tab: 'riders');

      _expectClean(tester);
      for (final key in [
        TestKeys.adminRidersAdd,
        TestKeys.adminRidersCoverageCheck,
        TestKeys.adminRiderCard('rider-1'),
        TestKeys.adminRiderCard('rider-2'),
        TestKeys.adminRiderMenu('rider-1'),
        TestKeys.adminRiderMenu('rider-2'),
      ]) {
        expectPublished(tester, key);
      }

      // The popup items themselves carry no TestKeys id; opening the menu must
      // not disturb the ids that are there.
      await _tapKey(tester, TestKeys.adminRiderMenu('rider-1'));
      expect(find.text('Reset password'), findsOneWidget);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      _expectClean(tester);
    });

    testWidgets('riders tab empty state is selectable', (tester) async {
      await pumpManage(tester, manageRepo()..riders = const [], tab: 'riders');

      _expectClean(tester);
      expectPublished(tester, TestKeys.adminManageRidersEmpty);
      expect(
        find.text('Add a rider or try a different search or status.'),
        findsOneWidget,
      );
    });

    testWidgets('rider form screen and password dialog publish actions', (
      tester,
    ) async {
      await pumpManage(tester, manageRepo(), tab: 'riders');

      await _tapKey(tester, TestKeys.adminRidersAdd);

      _expectCleanWithin(tester, _riderForm);
      expectPublished(tester, TestKeys.adminRiderFormCancel);
      expectPublished(tester, TestKeys.adminRiderFormSubmit);

      await tester.enterText(
        find.byKey(const ValueKey('rider-fullName')),
        'New Rider',
      );
      await tester.enterText(
        find.byKey(const ValueKey('rider-contactNumber')),
        '09171234567',
      );
      await tester.enterText(
        find.byKey(const ValueKey('rider-email')),
        'new.rider@example.test',
      );
      await tester.pumpAndSettle();
      final laguna = find.byKey(TestKeys.adminRiderCoverageArea('Laguna'));
      await tester.ensureVisible(laguna);
      await tester.pumpAndSettle();
      await tester.tap(laguna);
      await tester.pumpAndSettle();
      await _tapKey(tester, TestKeys.adminRiderFormSubmit);

      _expectCleanWithin(tester, _dialog);
      expectPublished(tester, TestKeys.adminRiderPasswordCopy);
      expectPublished(tester, TestKeys.adminRiderPasswordDone);
    });

    testWidgets('orders tab publishes order cards, filters and Load More', (
      tester,
    ) async {
      await pumpManage(
        tester,
        manageRepo()
          ..ordersTotal = 25
          ..ordersHasMore = true,
        tab: 'orders',
      );

      _expectClean(tester);
      for (final key in [
        TestKeys.adminManageDateFilter('orders'),
        TestKeys.adminManageDateClear,
        TestKeys.adminOrderCard('order-1'),
        TestKeys.adminOrderCard('order-2'),
        TestKeys.adminManageOrdersLoadMore,
      ]) {
        expectPublished(tester, key);
      }
      _expectSearchPublished(tester);
      // The FAB belongs to the batches tab only.
      expect(find.byKey(TestKeys.adminGenerateBatches), findsNothing);
    });

    testWidgets('orders tab empty state is selectable', (tester) async {
      await pumpManage(tester, manageRepo()..orders = const [], tab: 'orders');

      _expectClean(tester);
      expectPublished(tester, TestKeys.adminManageOrdersEmpty);
    });

    testWidgets('a failed load publishes the manage error card', (
      tester,
    ) async {
      await pumpManage(
        tester,
        manageRepo()..ordersError = ApiException('Server unavailable'),
      );

      _expectClean(tester);
      expectPublished(tester, TestKeys.adminManageError);
      expect(
        find.text("We couldn't load management data. Tap refresh to try again."),
        findsOneWidget,
      );
    });
  });
  group('AdminBatchDetailScreen', () {
    _FakeRepository detailRepo() => _FakeRepository()
      ..riders = _riders
      ..details = {
        'BATCH-001': _detail('BATCH-001', [
          _stop('stop-1', 1),
          _stop('stop-2', 2),
        ]),
      }
      ..eligibleStops = [_stop('eligible-1', 3), _stop('eligible-2', 4)]
      ..batchList = [_batch('BATCH-002'), _batch('BATCH-003')];

    Future<void> pumpDetail(WidgetTester tester, _FakeRepository repo) =>
        pumpScreenForSemantics(
          tester,
          const AdminBatchDetailScreen(batchId: 'BATCH-001'),
          height: 2400,
          wrap: _scope(repo),
        );

    Future<void> openMenu(WidgetTester tester, String label) async {
      // The overflow menu and its items have no TestKeys.
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    testWidgets('detail publishes primary actions and two stop rows', (
      tester,
    ) async {
      await pumpDetail(tester, detailRepo());
      expect(find.text('Arrange stops'), findsOneWidget);
      expect(find.text('Arrange stops automatically'), findsOneWidget);
      expect(
        find.text('The app tries to reduce travel distance by changing the stop order. You can still change it.'),
        findsOneWidget,
      );
      expect(find.byTooltip('Edit stop order'), findsOneWidget);
      expect(find.text('Edit'), findsNothing);
      expect(find.text('Save'), findsNothing);
      _expectClean(tester);
      for (final key in [
        TestKeys.adminBatchMenu,
        TestKeys.adminBatchEditRoute,
        TestKeys.adminBatchOptimizeInline,
        TestKeys.adminBatchChangeRider,
        TestKeys.adminBatchRunVrp,
        TestKeys.adminBatchStop('stop-1'),
        TestKeys.adminBatchStop('stop-2'),
      ]) {
        expectPublished(tester, key);
      }
      // Stop cards push GoRouter destinations; verify them without navigating.
    });

    testWidgets('remove and delete explain where the stops wait', (
      tester,
    ) async {
      await pumpDetail(tester, detailRepo());
      await openMenu(tester, 'Delete Batch');
      expect(
        find.text(
          'Deleting this batch keeps its bookings. Its 2 stops wait for another batch on ${formatPhilippineRaw(_today, 'MMM d, yyyy')}; use "Add stops" in another batch to assign them again. This cannot be undone.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Edit stop order'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove').first);
      await tester.pumpAndSettle();
      expect(
        find.text(
          'RE-2026-001 leaves this batch and waits for another batch on ${formatPhilippineRaw(_today, 'MMM d, yyyy')}. To assign it again, use "Add stops" in another batch.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('removing a same-day pickup explains its delivery moves too', (
      tester,
    ) async {
      final repo = detailRepo()
        ..details = {
          'BATCH-001': _detail('BATCH-001', [
            _stop('stop-1', 1, type: 'pickup', sameDay: true),
            _stop('stop-2', 2),
          ]),
        };
      await pumpDetail(tester, repo);
      await tester.tap(find.byTooltip('Edit stop order'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove').first);
      await tester.pumpAndSettle();
      expect(
        find.text(
          'RE-2026-001 leaves this batch and waits for another batch on ${formatPhilippineRaw(_today, 'MMM d, yyyy')}. If its delivery is in this batch, the delivery leaves too. To assign it again, use "Add stops" in another batch.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('detail failure and retry publish the recovered screen', (
      tester,
    ) async {
      final repo = detailRepo()
        ..detailError = ApiException('Detail unavailable');
      await pumpDetail(tester, repo);
      _expectClean(tester);
      expectPublished(tester, TestKeys.adminBatchError);
      expectPublished(tester, TestKeys.adminBatchRetry);
      repo.detailError = null;
      await _tapKey(tester, TestKeys.adminBatchRetry);
      _expectClean(tester);
      expectPublished(tester, TestKeys.adminBatchEditRoute);
    });

    testWidgets('change rider sheet publishes both options and confirmation', (
      tester,
    ) async {
      await pumpDetail(tester, detailRepo());
      await _tapKey(tester, TestKeys.adminBatchChangeRider);
      _expectCleanWithin(tester, _sheet);
      expectPublished(tester, TestKeys.adminBatchRiderOption('rider-1'));
      expectPublished(tester, TestKeys.adminBatchRiderOption('rider-2'));
      expectPublished(tester, TestKeys.adminBatchRiderConfirm);
      await _tapKey(tester, TestKeys.adminBatchRiderOption('rider-2'));
      _expectCleanWithin(tester, _sheet);
    });

    // Each editable stop publishes distinct move and remove actions.
    testWidgets('editing two stops publishes unique row actions', (
      tester,
    ) async {
      await pumpDetail(tester, detailRepo());
      await _tapKey(tester, TestKeys.adminBatchEditRoute);
      _expectClean(tester);
      expectPublished(tester, TestKeys.adminBatchRouteSave);
      expect(find.byTooltip('Done editing'), findsOneWidget);
      expect(find.byTooltip('Stop editing'), findsOneWidget);
      expect(find.text('Add stops'), findsOneWidget);
      expectPublished(tester, TestKeys.adminBatchAddOrders);
      for (final stopId in ['stop-1', 'stop-2']) {
        expectPublished(tester, TestKeys.adminBatchStopMove(stopId));
        expectPublished(tester, TestKeys.adminBatchStopRemove(stopId));
      }
      tester
          .widget<ReorderableListView>(find.byType(ReorderableListView))
          .onReorderItem!(0, 1);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Save changes'), findsOneWidget);
      await tester.longPress(find.byTooltip('Save changes'));
      await tester.pumpAndSettle();
      expect(find.text('Save changes'), findsOneWidget);
    });

    for (final state in ['populated', 'empty', 'error']) {
      // Add orders is a full-screen route, so the detail screen underneath is
      // offstage and the whole-screen guard applies.
      testWidgets('add orders screen publishes $state state', (tester) async {
        final repo = detailRepo();
        if (state == 'empty') repo.eligibleStops = const [];
        if (state == 'error') {
          repo.eligibleError = ApiException('Orders unavailable');
        }
        await pumpDetail(tester, repo);
        await _tapKey(tester, TestKeys.adminBatchEditRoute);
        _expectClean(tester);
        expectPublished(tester, TestKeys.adminBatchRouteSave);
        expectPublished(tester, TestKeys.adminBatchAddOrders);
        await _tapKey(tester, TestKeys.adminBatchAddOrders);
        _expectClean(tester);
        expectPublished(tester, TestKeys.adminBatchOrdersClose);
        if (state == 'populated') {
          for (final key in [
            TestKeys.adminBatchStopPick('eligible-1'),
            TestKeys.adminBatchStopPick('eligible-2'),
            TestKeys.adminBatchAddToBatch,
          ]) {
            expectPublished(tester, key);
          }
          await _tapKey(tester, TestKeys.adminBatchStopPick('eligible-1'));
          _expectClean(tester);
        } else if (state == 'empty') {
          expectPublished(tester, TestKeys.adminBatchOrdersEmpty);
        } else {
          expectPublished(tester, TestKeys.adminBatchOrdersError);
          expectPublished(tester, TestKeys.adminBatchOrdersRetry);
        }
      });

      testWidgets('move stop sheet publishes $state targets', (tester) async {
        final repo = detailRepo();
        if (state == 'empty') repo.batchList = const [];
        if (state == 'error') {
          repo.batchesError = ApiException('Targets unavailable');
        }
        await pumpDetail(tester, repo);
        await _tapKey(tester, TestKeys.adminBatchEditRoute);
        _expectClean(tester);
        await _tapKey(tester, TestKeys.adminBatchStopMove('stop-1'));
        _expectCleanWithin(tester, _sheet);
        if (state == 'populated') {
          for (final key in [
            TestKeys.adminBatchTarget('BATCH-002'),
            TestKeys.adminBatchTarget('BATCH-003'),
            TestKeys.adminBatchMoveStopSubmit,
          ]) {
            expectPublished(tester, key);
          }
          await _tapKey(tester, TestKeys.adminBatchTarget('BATCH-002'));
          _expectCleanWithin(tester, _sheet);
        } else {
          expectPublished(
            tester,
            state == 'empty'
                ? TestKeys.adminBatchListEmpty
                : TestKeys.adminBatchListError,
          );
        }
      });

      testWidgets('merge sheet publishes $state targets', (tester) async {
        final repo = detailRepo();
        if (state == 'empty') repo.batchList = const [];
        if (state == 'error') {
          repo.batchesError = ApiException('Targets unavailable');
        }
        await pumpDetail(tester, repo);
        await openMenu(tester, 'Merge with Another Batch');
        if (state == 'empty') {
          expect(find.text('No batches to merge with'), findsOneWidget);
        }
        _expectCleanWithin(tester, _sheet);
        if (state == 'populated') {
          for (final key in [
            TestKeys.adminBatchTarget('BATCH-002'),
            TestKeys.adminBatchTarget('BATCH-003'),
            TestKeys.adminBatchMergeSubmit,
          ]) {
            expectPublished(tester, key);
          }
          await _tapKey(tester, TestKeys.adminBatchTarget('BATCH-002'));
          _expectCleanWithin(tester, _sheet);
          expect(
            find.text(
              'The receiving batch becomes a draft. Arrange its stop order again.',
            ),
            findsOneWidget,
          );
          expect(
            find.text('Stops are added to BATCH-002 and BATCH-001 is deleted.'),
            findsOneWidget,
          );
          await tester.tap(find.text('Merge Batches'));
          await tester.pumpAndSettle();
          expect(
            find.text(
              'Stops are added to BATCH-002 and BATCH-001 is deleted. Arrange the stop order again in BATCH-002.',
            ),
            findsOneWidget,
          );
        } else {
          expectPublished(
            tester,
            state == 'empty'
                ? TestKeys.adminBatchMergeEmpty
                : TestKeys.adminBatchMergeError,
          );
        }
      });
    }

    testWidgets('split screen publishes selection shortcuts and stop rows', (
      tester,
    ) async {
      await pumpDetail(tester, detailRepo());
      await openMenu(tester, 'Split Batch');
      _expectClean(tester);
      for (final key in [
        TestKeys.adminBatchSplitClose,
        TestKeys.adminBatchSplitSelectAll,
        TestKeys.adminBatchSplitClear,
        TestKeys.adminBatchSplitSubmit,
        TestKeys.adminBatchStopPick('stop-1'),
        TestKeys.adminBatchStopPick('stop-2'),
      ]) {
        expectPublished(tester, key);
      }
      await _tapKey(tester, TestKeys.adminBatchSplitSelectAll);
      _expectClean(tester);
      await _tapKey(tester, TestKeys.adminBatchSplitClear);
      _expectClean(tester);
    });

    // The detail fixture has two eligible stops, below the search threshold,
    // so the long-list layout is rendered on its own.
    testWidgets('add orders screen with a long list publishes search', (
      tester,
    ) async {
      await pumpScreenForSemantics(
        tester,
        BatchAddOrdersScreen(
          batch: _detail('BATCH-001', [_stop('stop-1', 1)]),
          loadStops: () async => [
            for (var i = 1; i <= 6; i++) _stop('eligible-$i', i + 1),
          ],
          addStop: (_) async {},
        ),
        height: 2400,
        wrap: _scope(_FakeRepository()),
      );
      _expectClean(tester);
      expectPublished(tester, TestKeys.adminBatchOrdersSearch);
      expect(find.text('Search booking code, name or address'), findsOneWidget);
      await _tapKey(tester, TestKeys.adminBatchStopPick('eligible-6'));
      _expectClean(tester);
      expectPublished(tester, TestKeys.adminBatchAddToBatch);
    });

    testWidgets('split screen with every stop selected stays clean', (
      tester,
    ) async {
      await pumpScreenForSemantics(
        tester,
        BatchSplitScreen(
          batch: _detail('BATCH-001', [
            _stop('stop-1', 1),
            _stop('stop-2', 2),
            _stop('stop-3', 3, type: 'pickup'),
          ]),
          onSplit: (_) async {},
        ),
        height: 2400,
        wrap: _scope(_FakeRepository()),
      );
      await _tapKey(tester, TestKeys.adminBatchSplitSelectAll);
      _expectClean(tester);
      expectPublished(tester, TestKeys.adminBatchSplitSubmit);
      expectPublished(tester, TestKeys.adminBatchSplitClose);
    });
  });

  group('AdminGenerateBatchesFlowScreen', () {
    _FakeRepository flowRepo() => _FakeRepository()
      ..preview = BatchPreviewSummary(
        date: _today,
        stopCount: 4,
        pickupCount: 2,
        deliveryCount: 2,
        orderCount: 2,
      )
      ..capacitySummary = CapacitySummary(
        date: _today,
        remainingCapacity: 20,
        totalCapacity: 24,
        usedCapacity: 4,
      )
      ..riders = _riders
      ..batchesAfterGeneration = [_batch('BATCH-001'), _batch('BATCH-002')]
      ..details = {
        'BATCH-001': _detail('BATCH-001', [
          _stop('stop-1', 1),
          _stop('stop-2', 2),
        ]),
        'BATCH-002': _detail('BATCH-002', [
          _stop('stop-3', 3),
          _stop('stop-4', 4),
        ]),
      };

    Future<void> pumpFlow(WidgetTester tester, _FakeRepository repo) =>
        pumpScreenForSemantics(
          tester,
          const AdminGenerateBatchesFlowScreen(),
          height: 2400,
          wrap: _scope(repo),
        );

    Future<void> startGeneration(WidgetTester tester) async {
      await _tapKey(tester, TestKeys.adminFlowContinue);
      _expectCleanWithin(tester, _sheet);
      for (final key in [
        TestKeys.adminFlowRiderOption('rider-1'),
        TestKeys.adminFlowRiderOption('rider-2'),
        TestKeys.adminFlowRiderPickSubmit,
      ]) {
        expectPublished(tester, key);
      }
      await _tapKey(tester, TestKeys.adminFlowRiderOption('rider-2'));
      _expectCleanWithin(tester, _sheet);
      await tester.tap(find.byKey(TestKeys.adminFlowRiderPickSubmit));
      await tester.pump();
    }

    Future<void> resumeReview(WidgetTester tester, _FakeRepository repo) async {
      repo.batchList = repo.batchesAfterGeneration!;
      await pumpFlow(tester, repo);
    }

    testWidgets(
      'date step publishes controls, constraints, reset and date picker',
      (tester) async {
        await pumpFlow(tester, flowRepo());
        expect(
          find.text(
            'Choose a date and riders, create batches, review them, then confirm.',
          ),
          findsOneWidget,
        );
        expect(
          find.text(
            'A batch is a group of pickup and delivery stops for one rider. A hub is the base a batch runs from.',
          ),
          findsOneWidget,
        );
        expect(find.text('No maximum'), findsOneWidget);
        expect(find.text('Keep smaller batches'), findsOneWidget);
        _expectClean(tester);
        for (final key in [
          TestKeys.adminFlowBack,
          TestKeys.adminFlowPickDate,
          TestKeys.adminFlowContinue,
          TestKeys.adminFlowCancelStep,
          TestKeys.batchConstraintValue('batch_constraints.max'),
          TestKeys.batchConstraintValue('batch_constraints.min'),
        ]) {
          expectPublished(tester, key);
        }
        await _tapKey(
          tester,
          const ValueKey('batch_constraints.max.increment'),
        );
        _expectClean(tester);
        expectPublished(tester, TestKeys.adminFlowReset);
        await _tapKey(tester, TestKeys.adminFlowReset);
        _expectClean(tester);
        await _tapKey(tester, TestKeys.adminFlowPickDate);
        _expectCleanWithin(tester, find.byType(DatePickerDialog));
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
        _expectClean(tester);
      },
    );

    testWidgets('date preview failure publishes error and disabled continue', (
      tester,
    ) async {
      await pumpFlow(
        tester,
        flowRepo()..previewError = ApiException('Preview unavailable'),
      );
      _expectClean(tester);
      expectPublished(tester, TestKeys.adminFlowDateError);
      expectPublished(tester, TestKeys.adminFlowContinue);
    });

    testWidgets('availability sheet without riders publishes empty state', (
      tester,
    ) async {
      await pumpFlow(tester, flowRepo()..riders = const []);
      await _tapKey(tester, TestKeys.adminFlowContinue);
      _expectCleanWithin(tester, _sheet);
      expectPublished(tester, TestKeys.adminFlowRidersEmpty);
      expect(find.text('Only the riders you pick are suggested for batches.'), findsOneWidget);
      expect(find.text('Add rider accounts before creating batches.'), findsOneWidget);
      expectPublished(tester, TestKeys.adminFlowRiderPickSubmit);
    });

    testWidgets('walks processing, review, rider selection, confirmation and success', (
      tester,
    ) async {
      final repo = flowRepo()..generationGate = Completer<void>();
      await pumpFlow(tester, repo);
      await startGeneration(tester);
      // Processing repeats animation; pump bounded frames while the
      // fake request is held, rather than waiting for an impossible settle.
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Review Batches'), findsNothing);
      expect(find.text('Creating batches...'), findsOneWidget);
      expect(
        find.text(
          'Creating batches for ${formatPhilippineCalendarDate(philippineToday(), 'MMM d, yyyy')}. Please wait.',
        ),
        findsOneWidget,
      );
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value,
        isNull,
      );
      expect(repo.generationCalled, isTrue);
      _expectClean(tester);
      repo.generationGate!.complete();
      await tester.pumpAndSettle();
      _expectClean(tester);
      for (final key in [
        TestKeys.adminFlowBackReview,
        TestKeys.adminFlowBatchCard('BATCH-001'),
        TestKeys.adminFlowBatchCard('BATCH-002'),
        TestKeys.adminFlowBatchPickRider('BATCH-001'),
        TestKeys.adminFlowBatchEdit('BATCH-001'),
        TestKeys.adminFlowBatchRemove('BATCH-001'),
        TestKeys.adminFlowRegenerateOpen,
        TestKeys.adminFlowConfirmAssign,
        TestKeys.adminFlowToggle('Map View'),
        TestKeys.adminFlowToggle('List View'),
      ]) {
        expectPublished(tester, key);
      }
      expect(
        find.text(
          'Draft batches are not sent to riders until you confirm them.',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          "Match is a rough guide based on the rider's status, coverage area and current load.",
        ),
        findsOneWidget,
      );
      expect(find.text('Review assignments'), findsOneWidget);
      expect(
        find.text(
          'Confirming assigns each batch to its rider and notifies the riders and senders.',
        ),
        findsOneWidget,
      );
      expect(find.text(''), findsNothing);
      expect(find.text('Selected rider: Carlos Rider'), findsWidgets);
      expect(
        find.text('Suggested rider: Carlos Rider (92% match)'),
        findsWidgets,
      );
      expect(
        find.text('Created 2 batches - 8 stops grouped'),
        findsOneWidget,
      );
      expect(
        find.text(
          'Some batches have fewer than 6 stops. Using "Redo batches" may reduce the cost per delivery.',
        ),
        findsOneWidget,
      );
      expect(
        find.text('Please wait for the current action to finish.'),
        findsNothing,
      );
      await _tapKey(tester, TestKeys.adminFlowBatchCard('BATCH-002'));
      _expectClean(tester);
      await _tapKey(tester, TestKeys.adminFlowToggle('List View'));
      _expectClean(tester);
      await _tapKey(tester, TestKeys.adminFlowToggle('Map View'));
      _expectClean(tester);
      await _tapKey(tester, TestKeys.adminFlowBatchPickRider('BATCH-001'));
      _expectCleanWithin(tester, _sheet);
      expectPublished(tester, TestKeys.adminFlowRiderOption('rider-1'));
      expectPublished(tester, TestKeys.adminFlowRiderOption('rider-2'));
      expectPublished(tester, TestKeys.adminFlowUseRider);
      await _tapKey(tester, TestKeys.adminFlowRiderOption('rider-1'));
      _expectCleanWithin(tester, _sheet);
      await _tapKey(tester, TestKeys.adminFlowUseRider);
      _expectClean(tester);
      await _tapKey(tester, TestKeys.adminFlowConfirmAssign);
      _expectCleanWithin(tester, _sheet);
      expectPublished(tester, TestKeys.adminFlowDialogCancel);
      expectPublished(tester, TestKeys.adminFlowDialogConfirm);
      expect(find.text('Confirm batches and notify riders'), findsOneWidget);
      expect(
        find.text(
          'Each rider gets their batch and a notification. Senders are told their booking has been assigned.',
        ),
        findsOneWidget,
      );
      await _tapKey(tester, TestKeys.adminFlowDialogConfirm);
      _expectClean(tester);
      expectPublished(tester, TestKeys.adminFlowViewBatches);
      expectPublished(tester, TestKeys.adminFlowBackToDashboard);
      expect(find.text('Back to Home'), findsOneWidget);
      // Success actions require GoRouter; their publication is verified above.
    });

    testWidgets(
      'generation failure dialog publishes cancel and retry then returns to date',
      (tester) async {
        await pumpFlow(
          tester,
          flowRepo()..generateError = ApiException('Generation unavailable'),
        );
        await startGeneration(tester);
        // The processing animation remains behind this dialog until dismissal.
        await tester.pump(const Duration(milliseconds: 400));
        _expectCleanWithin(tester, _dialog);
        expectPublished(tester, TestKeys.adminFlowCancel);
        expect(find.text("We couldn't create the batches"), findsOneWidget);
        expectPublished(tester, TestKeys.adminFlowRetry);
        await tester.tap(find.byKey(TestKeys.adminFlowCancel));
        await tester.pumpAndSettle();
        _expectClean(tester);
        expectPublished(tester, TestKeys.adminFlowContinue);
      },
    );

    testWidgets('empty generation result publishes review empty state', (
      tester,
    ) async {
      await pumpFlow(tester, flowRepo()..batchesAfterGeneration = const []);
      await startGeneration(tester);
      await tester.pumpAndSettle();
      _expectClean(tester);
      expectPublished(tester, TestKeys.adminFlowReviewEmpty);
      expect(find.text('No batches were created, or all draft batches were already cleared.'), findsOneWidget);
      expectPublished(tester, TestKeys.adminFlowConfirmAssign);
      expect(
        find.text('Create batches for a date with stops to continue.'),
        findsOneWidget,
      );
    });

    testWidgets(
      'existing drafts resume review and regeneration screen publishes actions',
      (tester) async {
        await resumeReview(tester, flowRepo());
        _expectClean(tester);
        await _tapKey(tester, TestKeys.adminFlowRegenerateOpen);
        _expectCleanWithin(tester, _regenerateScreen);
        expectPublished(tester, TestKeys.adminFlowRegenCancel);
        expectPublished(tester, TestKeys.adminFlowRegenConfirm);
        await _tapKey(tester, TestKeys.adminFlowRegenCancel);
        _expectClean(tester);
      },
    );

    testWidgets(
      'unassigned stops publish regeneration and manual assignment actions',
      (tester) async {
        await pumpFlow(
          tester,
          flowRepo()
            ..unassignedAfterGeneration = [
              _stop('unassigned-1', 5),
              _stop('unassigned-2', 6),
            ],
        );
        await startGeneration(tester);
        await tester.pumpAndSettle();
        _expectClean(tester);
        expectPublished(tester, TestKeys.adminFlowRegenerate);
        expectPublished(tester, TestKeys.adminFlowAssignManually);
        expect(
          find.text('Assign all stops to a batch to continue.'),
          findsOneWidget,
        );
        expect(
          find.text(
            'Stops are waiting for a batch on ${formatPhilippineCalendarDate(philippineToday(), 'MMM d, yyyy')}. Use "Assign Manually" or "Redo batches" to assign them before confirming.',
          ),
          findsOneWidget,
        );
        await _tapKey(tester, TestKeys.adminFlowRegenerate);
        _expectCleanWithin(tester, _regenerateScreen);
        expectPublished(tester, TestKeys.adminFlowRegenConfirm);
      },
    );

    // Each unassigned stop publishes its own manual assignment action.
    testWidgets(
      'manual assignment sheet publishes unique actions for two stops',
      (tester) async {
        await pumpFlow(
          tester,
          flowRepo()
            ..unassignedAfterGeneration = [
              _stop('unassigned-1', 5),
              _stop('unassigned-2', 6),
            ],
        );
        await startGeneration(tester);
        await tester.pumpAndSettle();
        await _tapKey(tester, TestKeys.adminFlowAssignManually);
        _expectCleanWithin(tester, _sheet);
        expectPublished(tester, TestKeys.adminFlowDone);
        expect(
          find.text('Choose a batch for each stop, then tap "Assign".'),
          findsOneWidget,
        );
        expectPublished(
          tester,
          TestKeys.adminFlowAssignConfirm('unassigned-1'),
        );
        expectPublished(
          tester,
          TestKeys.adminFlowAssignConfirm('unassigned-2'),
        );
      },
    );

    testWidgets('one draft batch uses a singular summary', (tester) async {
      final repo = flowRepo();
      repo.batchesAfterGeneration = repo.batchesAfterGeneration!
          .take(1)
          .toList();
      await resumeReview(tester, repo);
      expect(find.text('Created 1 batch - 4 stops grouped'), findsOneWidget);
    });

    testWidgets('draft review explains missing riders and discarding work', (
      tester,
    ) async {
      await resumeReview(tester, flowRepo()..riders = const []);
      expect(
        find.text('Choose a rider for every batch to continue.'),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Remove batch').first);
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Deleting this batch keeps its bookings. Its 4 stops wait for another batch on ${formatPhilippineCalendarDate(philippineToday(), 'MMM d, yyyy')}; use "Assign Manually" or "Redo batches" to assign them again.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Leaving discards the draft batches; their stops wait for another batch on ${formatPhilippineCalendarDate(philippineToday(), 'MMM d, yyyy')}.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('leaving during generation explains the running request', (
      tester,
    ) async {
      final repo = flowRepo()..generationGate = Completer<void>();
      await pumpFlow(tester, repo);
      await startGeneration(tester);
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        find.text(
          'The request keeps running. When it finishes, all draft batches for ${formatPhilippineCalendarDate(philippineToday(), 'MMM d, yyyy')} are discarded and this screen closes.',
        ),
        findsOneWidget,
      );
      expect(find.text('Discard after batches are created?'), findsOneWidget);
      await tester.tap(find.text('Discard When Ready'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        find.text(
          'The request keeps running. When it finishes, the draft batches for this date are discarded and this screen closes.',
        ),
        findsOneWidget,
      );
      expect(find.text('The batches are still being created. The drafts will be discarded when that finishes.'), findsOneWidget);
      expect(repo.generationGate!.isCompleted, isFalse);
    });

    // adminFlowSelectBatchHint requires a null batch in _ReviewMapPreview,
    // while the live builder always passes a selected batch. adminFlowAssignSubmit
    // belongs to unused _UnassignedStopRow. Neither has a live UI path.
  });
}
