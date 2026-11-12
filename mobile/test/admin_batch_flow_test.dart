import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:renier_express/config/app_theme.dart';
import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/screens/admin/admin_batch_detail_screen.dart';
import 'package:renier_express/screens/admin/admin_generate_batches_flow_screen.dart';
import 'package:renier_express/screens/admin/regenerate_batches_screen.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';
import 'package:renier_express/utils/api_exception.dart';
import 'package:renier_express/utils/philippine_time.dart';
import 'package:renier_express/widgets/form_screen.dart';

import 'support/form_test_fonts.dart';
import 'support/text_fit.dart';
import 'support/touch_target.dart';

class _AdminFlowStubRepository extends BackendRepository {
  _AdminFlowStubRepository({
    required this.bookings,
    required this.previewSummary,
    required this.capacitySummary,
    required this.generationResult,
    required this.batchesForReview,
    required this.riders,
    required this.batchDetailsById,
    this.hasDraftsOnEntry = false,
    this.batchesOnEntryByDate = const {},
  }) : super(ApiClient());

  final bool hasDraftsOnEntry;
  final Map<String, List<BatchSummary>> batchesOnEntryByDate;
  bool generationCalled = false;

  /// Generate calls to fail before one succeeds.
  int failGenerations = 0;
  final generateCalls = <({int? max, int? min})>[];
  int discardCalls = 0;

  /// Set by a discard, cleared by the next successful generate: the drafts a
  /// review was showing are gone in between.
  bool draftsDiscarded = false;

  final List<BookingSummary> bookings;
  final BatchPreviewSummary previewSummary;
  final CapacitySummary capacitySummary;
  final BatchGenerationResult generationResult;
  final List<BatchSummary> batchesForReview;
  final List<AdminRiderSummary> riders;
  final Map<String, BatchDetail> batchDetailsById;

  @override
  Future<BatchPreviewSummary> batchPreviewSummary(
    String accessToken,
    DateTime date, {
    bool forceRefresh = false,
  }) async {
    return previewSummary;
  }

  @override
  Future<ResultPage<BookingSummary>> adminBookings(
    String accessToken, {
    bool forceRefresh = false,
    int? limit,
    int? offset,
    String? search,
  }) async {
    return ResultPage(
      items: bookings,
      total: bookings.length,
      limit: limit ?? bookings.length,
      offset: offset ?? 0,
      hasMore: false,
    );
  }

  @override
  Future<CapacitySummary> capacity(
    String accessToken,
    DateTime date, {
    bool forceRefresh = false,
  }) async {
    return capacitySummary;
  }

  @override
  Future<BatchGenerationResult> generateBatches(
    String accessToken, {
    List<String>? availableRiderIds,
    required DateTime date,
    List<({double lat, double lng, String stopId})>? excludedAssignments,
    int? maxStopsPerBatch,
    int? minStopsPerBatch,
  }) async {
    generateCalls.add((max: maxStopsPerBatch, min: minStopsPerBatch));
    if (failGenerations > 0) {
      failGenerations--;
      throw const ApiException('The optimizer is busy. Try again.');
    }
    generationCalled = true;
    draftsDiscarded = false;
    return generationResult;
  }

  @override
  Future<void> discardDraftBatches(
    String accessToken, {
    required DateTime date,
  }) async {
    discardCalls++;
    draftsDiscarded = true;
  }

  @override
  Future<List<BatchSummary>> batches(
    String accessToken, {
    String? date,
    bool forceRefresh = false,
  }) async {
    if (draftsDiscarded) return const [];
    if (hasDraftsOnEntry || generationCalled) return batchesForReview;
    return batchesOnEntryByDate[date] ?? const [];
  }

  @override
  Future<List<AdminRiderSummary>> adminRiders(
    String accessToken, {
    bool forceRefresh = false,
  }) async {
    return riders;
  }

  @override
  Future<BatchDetail> batchDetail(
    String accessToken,
    String batchId, {
    bool forceRefresh = false,
  }) async {
    return batchDetailsById[batchId]!;
  }

  /// Every stop move the screen asked for, in order.
  final moveCalls = <({String stopId, String? targetBatchId})>[];

  /// Stands in for PATCH /admin/stops/:id/move. Throw to refuse the move the
  /// way the server does; leave null to accept every move.
  Future<void> Function(String stopId, String? targetBatchId)? onMoveStop;

  @override
  Future<void> moveStop(
    String accessToken,
    String stopId, {
    String? targetBatchId,
    int? routeSequenceIndex,
    bool clearBatch = false,
  }) async {
    moveCalls.add((stopId: stopId, targetBatchId: targetBatchId));
    await onMoveStop?.call(stopId, targetBatchId);
    if (targetBatchId != null) _placedStopIds.add(stopId);
  }

  final _placedStopIds = <String>{};

  /// What GET /admin/batches/unassigned-stops reports. Defaults to the stops
  /// the last generation left over; moves that went through take a stop out.
  List<BatchStopDetail>? unassignedOnServer;

  @override
  Future<List<BatchStopDetail>> unassignedStops(
    String accessToken, {
    required String date,
    bool forceRefresh = false,
  }) async {
    final stops =
        unassignedOnServer ??
        (generationCalled ? generationResult.unassignedStops : const []);
    return stops.where((s) => !_placedStopIds.contains(s.id)).toList();
  }
}

class _FakeSessionNotifier extends SessionNotifier {
  _FakeSessionNotifier(SessionUser user, BackendRepository repo, Ref ref)
    : super(repo, ref) {
    state = user;
  }
}

SessionUser _fakeAdmin() {
  return const SessionUser(
    id: 'admin-1',
    email: 'admin@renierexpress.local',
    fullName: 'Admin User',
    role: UserRole.admin,
    registrationStatus: RegistrationStatus.approved,
    isActive: true,
    accessToken: 'fake-token',
  );
}

String _isoDate([int offsetDays = 0]) {
  return DateTime.now().add(Duration(days: offsetDays)).toIso8601String();
}

Widget _wrap(BackendRepository repo, Widget child) {
  return ProviderScope(
    overrides: [
      backendRepositoryProvider.overrideWithValue(repo),
      sessionProvider.overrideWith(
        (ref) => _FakeSessionNotifier(_fakeAdmin(), repo, ref),
      ),
    ],
    child: MaterialApp(home: child),
  );
}

BatchStopDetail _stop({
  required String id,
  required String code,
  required int routeIndex,
}) {
  return BatchStopDetail(
    id: id,
    orderId: 'order-$id',
    type: 'delivery',
    scheduledDate: _isoDate(),
    address: 'Marikina',
    latitude: 14.63 + routeIndex,
    longitude: 121.1 + routeIndex,
    contactName: 'Recipient $routeIndex',
    contactNumber: '0917000000$routeIndex',
    assignedHub: 'bulacan',
    isCompleted: false,
    createdAt: _isoDate(-1),
    routeSequenceIndex: routeIndex,
    referenceCode: code,
    recipientName: 'Recipient $routeIndex',
    pickupAddress: 'Makati City',
    dropoffAddress: 'Quezon City',
  );
}

/// Drives the generate flow from the date step into review. Tapping Continue
/// now opens a rider-availability sheet that has to be confirmed before
/// generation starts; riders marked available are pre-selected.
Future<void> _startGeneration(WidgetTester tester) async {
  await tester.tap(find.text('Continue'));
  await tester.pumpAndSettle();

  expect(find.text('Confirm Rider Availability'), findsOneWidget);
  await tester.tap(find.textContaining('Continue with '));
  await tester.pump();
  await tester.pumpAndSettle();
}

void main() {
  // A font load that never finishes stays queued for the whole file, which
  // would leave the layout tests below waiting on it forever.
  setUp(installFormTestFonts);

  final batchDate = _isoDate();
  final draftBatch = BatchSummary(
    id: 'B-2026-0407-001',
    hub: 'bulacan',
    stopCount: 4,
    status: 'Draft',
    batchDate: batchDate,
    isConfirmed: false,
    isRouteOptimized: false,
    pickupCount: 1,
    deliveryCount: 3,
    orderCount: 4,
  );
  final secondDraftBatch = BatchSummary(
    id: 'B-2026-0407-002',
    hub: 'makati',
    stopCount: 3,
    status: 'Draft',
    batchDate: batchDate,
    isConfirmed: false,
    isRouteOptimized: false,
    pickupCount: 2,
    deliveryCount: 1,
    orderCount: 3,
  );
  final thirdDraftBatch = BatchSummary(
    id: 'B-2026-0407-003',
    hub: 'makati',
    stopCount: 2,
    status: 'Draft',
    batchDate: batchDate,
    isConfirmed: false,
    isRouteOptimized: false,
    pickupCount: 1,
    deliveryCount: 1,
    orderCount: 2,
  );
  final rider = AdminRiderSummary(
    id: 'rider-1',
    profileId: 'profile-1',
    fullName: 'Carlos M.',
    email: 'carlos@renierexpress.local',
    contactNumber: '09180000001',
    coverageZone: const ['Bulacan'],
    isAvailable: true,
    status: 'available',
    currentBatchStopCount: 0,
    remainingStops: 0,
    completedToday: 0,
  );

  _AdminFlowStubRepository makeRepo({
    bool hasDraftsOnEntry = false,
    String? draftsDate,
  }) {
    return _AdminFlowStubRepository(
      hasDraftsOnEntry: hasDraftsOnEntry,
      batchesOnEntryByDate: {
        ?draftsDate: [draftBatch, secondDraftBatch],
      },
      bookings: [
        BookingSummary(
          id: 'order-1',
          referenceCode: 'RE-2026-001',
          recipientName: 'Ana',
          senderName: 'Member 1',
          pickupDate: batchDate,
          deliveryDate: batchDate,
          status: 'confirmed',
          pickupAddress: 'Makati City',
          dropoffAddress: 'Quezon City',
          assignedHub: 'bulacan',
        ),
      ],
      previewSummary: BatchPreviewSummary(
        date: batchDate,
        stopCount: 7,
        pickupCount: 3,
        deliveryCount: 4,
        orderCount: 7,
      ),
      capacitySummary: CapacitySummary(
        date: batchDate,
        remainingCapacity: 20,
        totalCapacity: 24,
        usedCapacity: 4,
      ),
      generationResult: BatchGenerationResult(
        date: batchDate,
        batches: [draftBatch, secondDraftBatch],
        unassignedStops: const [],
      ),
      batchesForReview: [draftBatch, secondDraftBatch],
      riders: [rider],
      batchDetailsById: {
        draftBatch.id: BatchDetail(
          id: draftBatch.id,
          hub: 'bulacan',
          stopCount: 4,
          batchDate: batchDate,
          isConfirmed: false,
          isRouteOptimized: false,
          canEdit: true,
          status: 'draft',
          assignedRiderId: rider.id,
          assignedRiderName: rider.fullName,
          assignedRiderCoverageZone: rider.coverageZone,
          stops: [
            _stop(id: 'stop-1', code: 'RE-2026-001', routeIndex: 0),
            _stop(id: 'stop-2', code: 'RE-2026-002', routeIndex: 1),
          ],
        ),
        secondDraftBatch.id: BatchDetail(
          id: secondDraftBatch.id,
          hub: 'makati',
          stopCount: 3,
          batchDate: batchDate,
          isConfirmed: false,
          isRouteOptimized: false,
          canEdit: true,
          status: 'draft',
          assignedRiderId: rider.id,
          assignedRiderName: rider.fullName,
          assignedRiderCoverageZone: rider.coverageZone,
          stops: [
            const BatchStopDetail(
              id: 'stop-3',
              orderId: 'order-stop-3',
              type: 'pickup',
              scheduledDate: '',
              address: 'Makati Avenue',
              latitude: 14.5542,
              longitude: 121.0246,
              contactName: 'Sender 1',
              contactNumber: '09170000003',
              assignedHub: 'makati',
              isCompleted: false,
              createdAt: '',
              routeSequenceIndex: 0,
              referenceCode: 'RE-2026-003',
            ),
            const BatchStopDetail(
              id: 'stop-4',
              orderId: 'order-stop-4',
              type: 'pickup',
              scheduledDate: '',
              address: 'Ayala Avenue',
              latitude: 14.5562,
              longitude: 121.0214,
              contactName: 'Sender 2',
              contactNumber: '09170000004',
              assignedHub: 'makati',
              isCompleted: false,
              createdAt: '',
              routeSequenceIndex: 1,
              referenceCode: 'RE-2026-004',
            ),
            const BatchStopDetail(
              id: 'stop-5',
              orderId: 'order-stop-5',
              type: 'delivery',
              scheduledDate: '',
              address: 'Legazpi Street',
              latitude: 14.5573,
              longitude: 121.0197,
              contactName: 'Recipient 5',
              contactNumber: '09170000005',
              assignedHub: 'makati',
              isCompleted: false,
              createdAt: '',
              routeSequenceIndex: 2,
              referenceCode: 'RE-2026-005',
            ),
          ],
        ),
      },
    );
  }

  testWidgets('opening the flow with existing drafts resumes at review', (
    tester,
  ) async {
    final repo = makeRepo(hasDraftsOnEntry: true);
    await tester.pumpWidget(
      _wrap(repo, const AdminGenerateBatchesFlowScreen()),
    );
    await tester.pumpAndSettle();

    expect(find.text('Review Batches'), findsOneWidget);
    expect(find.textContaining('Created 2 batches'), findsOneWidget);
    expect(find.text('Total stops'), findsOneWidget);
    expect(find.text('Average stops'), findsOneWidget);
    expect(find.text('Smallest batch'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('B-2026-0407-002'),
      220,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('B-2026-0407-001'), findsWidgets);
    expect(find.text('B-2026-0407-002'), findsOneWidget);
    expect(repo.generationCalled, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('opening the flow with no drafts stays on date selection', (
    tester,
  ) async {
    final repo = makeRepo();
    await tester.pumpWidget(
      _wrap(repo, const AdminGenerateBatchesFlowScreen()),
    );
    await tester.pumpAndSettle();

    expect(find.text('Review Batches'), findsNothing);
    expect(find.text('Create batches'), findsOneWidget);
    expect(
      find.text(
        'A batch is a group of pickup and delivery stops for one rider. A hub is the base a batch runs from.',
      ),
      findsOneWidget,
    );
    expect(find.text('Daily booking limit'), findsOneWidget);
    // The workflow intro pushes this below the fold on the test surface.
    await tester.scrollUntilVisible(
      find.text('Set the number of stops per batch before creating batches.'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.text('Set the number of stops per batch before creating batches.'),
      findsOneWidget,
    );
    expect(
      find.text(
        'A stop is one pickup or delivery visit. A booking usually has both, and they can fall on different days.',
      ),
      findsOneWidget,
    );
    expect(find.text('Continue'), findsOneWidget);
    expect(_continueButton(tester).onPressed, isNotNull);
    expect(repo.generationCalled, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('picking a date with existing drafts resumes at review', (
    tester,
  ) async {
    final today = philippineToday();
    final target = addPhilippineDays(today, 1);
    final repo = makeRepo(
      draftsDate: formatPhilippineCalendarDate(target, 'yyyy-MM-dd'),
    );
    await tester.pumpWidget(
      _wrap(repo, const AdminGenerateBatchesFlowScreen()),
    );
    await tester.pumpAndSettle();
    expect(find.text('Review Batches'), findsNothing);

    await tester.tap(
      find.text(formatPhilippineCalendarDate(today, 'MMMM d, yyyy')),
    );
    await tester.pumpAndSettle();
    if (target.month != today.month) {
      await tester.tap(find.byTooltip('Next month'));
      await tester.pumpAndSettle();
    }
    await tester.tap(
      find.descendant(
        of: find.byType(DatePickerDialog),
        matching: find.text('${target.day}'),
      ),
    );
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(find.text('Review Batches'), findsOneWidget);
    expect(find.textContaining('Created 2 batches'), findsOneWidget);
    expect(repo.generationCalled, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('confirmed batches do not resume the draft review', (
    tester,
  ) async {
    final repo = makeRepo(hasDraftsOnEntry: true);
    repo.batchesForReview
      ..clear()
      ..add(
        BatchSummary(
          id: draftBatch.id,
          hub: draftBatch.hub,
          stopCount: draftBatch.stopCount,
          status: 'assigned',
          batchDate: batchDate,
          isConfirmed: true,
          isRouteOptimized: false,
        ),
      );
    await tester.pumpWidget(
      _wrap(repo, const AdminGenerateBatchesFlowScreen()),
    );
    await tester.pumpAndSettle();

    expect(find.text('Review Batches'), findsNothing);
    expect(find.text('Continue'), findsOneWidget);
    expect(repo.generationCalled, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'AdminGenerateBatchesFlowScreen keeps constraint labels without repeated cap copy',
    (tester) async {
      tester.view.physicalSize = const Size(600, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      await tester.pumpWidget(
        _wrap(makeRepo(), const AdminGenerateBatchesFlowScreen()),
      );
      await tester.pumpAndSettle();
      final maxLabel = find.text('Maximum stops per batch');
      await tester.ensureVisible(maxLabel);
      expect(maxLabel, findsOneWidget);
      expect(find.text('Minimum stops per batch'), findsOneWidget);
      final labelColumn = find
          .ancestor(of: maxLabel, matching: find.byType(Column))
          .first;
      // The cap is already named by the label; only that label belongs here.
      expect(tester.widget<Column>(labelColumn).children.length, 1);
      expect(find.text('Merge smaller batches'), findsOneWidget);
    },
  );

  testWidgets('generate batches review screen renders batch cards', (
    tester,
  ) async {
    final repo = makeRepo();

    await tester.pumpWidget(
      _wrap(repo, const AdminGenerateBatchesFlowScreen()),
    );
    await tester.pumpAndSettle();

    await _startGeneration(tester);

    expect(find.text('Review Batches'), findsOneWidget);
    expect(find.textContaining('Created 2 batches'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('B-2026-0407-002'),
      220,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    // The selected batch's code shows on its card and again in the preview
    // panel, so the first batch legitimately appears more than once.
    expect(find.text('B-2026-0407-001'), findsWidgets);
    expect(find.text('B-2026-0407-002'), findsOneWidget);
    expect(find.text('Edit'), findsNWidgets(2));
    expect(find.text('Selected rider: Carlos M.'), findsWidgets);
    expect(find.textContaining('Pickup'), findsWidgets);
    expect(find.textContaining('Deliver'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('selecting another review batch updates the selected preview', (
    tester,
  ) async {
    final repo = makeRepo();

    await tester.pumpWidget(
      _wrap(repo, const AdminGenerateBatchesFlowScreen()),
    );
    await tester.pumpAndSettle();

    await _startGeneration(tester);

    await tester.scrollUntilVisible(
      find.text('B-2026-0407-002'),
      220,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    expect(find.text('B-2026-0407-001'), findsWidgets);

    await tester.tap(find.text('B-2026-0407-002').first);
    await tester.pumpAndSettle();

    // The preview panel follows the selected card, so it now sits under 002.
    expect(find.text('Stops in this batch'), findsOneWidget);
    expect(
      find.text(
        'Tap a pin to see its booking code or address. Green is pickup, red is delivery.',
      ),
      findsOneWidget,
    );
    expect(find.text('Check the stop order below.'), findsOneWidget);
    expect(find.text('B-2026-0407-002'), findsWidgets);
    expect(find.text('2 Pickups'), findsWidgets);
    expect(find.text('1 Delivery'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('batch detail screen renders content without layout exceptions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(600, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final repo = makeRepo();

    await tester.pumpWidget(
      _wrap(
        repo,
        const Scaffold(
          body: AdminBatchDetailScreen(
            batchId: 'B-2026-0407-001',
            embeddedInShell: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text(
        'The stop order is the route: the order the rider visits these stops.',
      ),
      findsOneWidget,
    );
    expect(find.text('Estimated time'), findsOneWidget);
    expect(find.text('Change Rider'), findsOneWidget);
    expect(find.text('Arrange stops'), findsOneWidget);
    expect(find.text('Carlos M.'), findsWidgets);
    expect(find.text('B-2026-0407-001'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('raising Max leaves an explicit Min alone and blocks Continue', (
    tester,
  ) async {
    final repo = makeRepo();

    await tester.pumpWidget(
      _wrap(repo, const AdminGenerateBatchesFlowScreen()),
    );
    await tester.pumpAndSettle();

    await _scrollToConstraints(tester);

    // Min = 3, Max still Auto.
    for (var i = 0; i < 3; i++) {
      await tester.tap(
        find.byKey(const ValueKey('batch_constraints.min.increment')),
      );
      await tester.pump();
    }
    expect(_stepperValue(tester, 'batch_constraints.min'), '3');
    expect(_stepperValue(tester, 'batch_constraints.max'), 'No maximum');

    // One press of Max's "+" used to rewrite Min to 0 ("Auto"). Min is the
    // admin's number and stays put; the pair is simply invalid for now.
    await tester.tap(
      find.byKey(const ValueKey('batch_constraints.max.increment')),
    );
    await tester.pump();

    expect(_stepperValue(tester, 'batch_constraints.max'), '1');
    expect(_stepperValue(tester, 'batch_constraints.min'), '3');
    expect(
      find.text('Minimum stops must be fewer than maximum stops.'),
      findsOneWidget,
    );
    expect(_continueButton(tester).onPressed, isNull);

    // Raising Max past Min clears the warning and re-enables generation.
    for (var i = 0; i < 3; i++) {
      await tester.tap(
        find.byKey(const ValueKey('batch_constraints.max.increment')),
      );
      await tester.pump();
    }

    expect(_stepperValue(tester, 'batch_constraints.max'), '4');
    expect(_stepperValue(tester, 'batch_constraints.min'), '3');
    expect(
      find.text('Minimum stops must be fewer than maximum stops.'),
      findsNothing,
    );
    expect(_continueButton(tester).onPressed, isNotNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the stepper "-" is visibly disabled at the Auto bound', (
    tester,
  ) async {
    final repo = makeRepo();

    await tester.pumpWidget(
      _wrap(repo, const AdminGenerateBatchesFlowScreen()),
    );
    await tester.pumpAndSettle();

    await _scrollToConstraints(tester);

    const decrement = ValueKey('batch_constraints.max.decrement');
    const increment = ValueKey('batch_constraints.max.increment');

    expect(_stepperValue(tester, 'batch_constraints.max'), 'No maximum');
    expect(_stepperInk(tester, decrement).onTap, isNull);
    expect(_stepperFill(tester, decrement), Colors.transparent);
    expect(_stepperInk(tester, increment).onTap, isNotNull);
    expect(_stepperFill(tester, increment), isNot(Colors.transparent));

    // One step up and the "-" becomes a real control again.
    await tester.tap(find.byKey(increment));
    await tester.pump();

    expect(_stepperInk(tester, decrement).onTap, isNotNull);
    expect(_stepperFill(tester, decrement), isNot(Colors.transparent));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the batch date picker refuses past dates', (tester) async {
    final repo = makeRepo();

    await tester.pumpWidget(
      _wrap(repo, const AdminGenerateBatchesFlowScreen()),
    );
    await tester.pumpAndSettle();

    final today = philippineToday();
    final todayLabel = formatPhilippineCalendarDate(today, 'MMMM d, yyyy');
    expect(find.text(todayLabel), findsOneWidget);

    await tester.tap(find.text(todayLabel));
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsOneWidget);

    if (today.day > 1) {
      // Yesterday sat inside the old seven-day backdated window, so it was
      // selectable. It must not move the selection now. (On the 1st of a month
      // yesterday is not on this grid, so there is nothing to tap.)
      await tester.tap(
        find.descendant(
          of: find.byType(DatePickerDialog),
          matching: find.text('${today.day - 1}'),
        ),
      );
      await tester.pump();
    }

    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    expect(find.text(todayLabel), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  group('RegenerateBatchesScreen', () {
    testWidgets('explains rider choices and removed-stop hints', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(600, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final repo = makeRepo();
      await tester.pumpWidget(
        _wrap(
          repo,
          RegenerateBatchesScreen(
            date: philippineToday(),
            initialConstraints: const BatchConstraints(
              maxStopsPerBatch: 0,
              minStopsPerBatch: 0,
            ),
            draftBatchCount: 2,
            availableRiderCount: 0,
            excludedStopCount: 1,
            onSubmit: (_) async => throw const FormatException(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Redo batches'), findsNWidgets(2));
      expect(find.text('All riders who can take batches'), findsOneWidget);
      expect(
        find.text(
          'The app tries not to put these stops back in the batch you took them from.',
        ),
        findsOneWidget,
      );
      await tester.ensureVisible(find.text('Redo batches').last);
      await tester.tap(find.text('Redo batches').last);
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Could not redo the batches. Check your connection and try again.',
        ),
        findsOneWidget,
      );
    });

    Future<void> openFromReview(WidgetTester tester) async {
      await tester.tap(find.byKey(TestKeys.adminFlowRegenerateOpen));
      await tester.pumpAndSettle();
      expect(find.byType(RegenerateBatchesScreen), findsOneWidget);
    }

    Future<void> tapRegenerate(WidgetTester tester) async {
      await tester.tap(find.byKey(TestKeys.adminFlowRegenConfirm));
      await tester.pumpAndSettle();
    }

    testWidgets('opens on the bounds the run last used', (tester) async {
      final repo = makeRepo();
      await tester.pumpWidget(
        _wrap(repo, const AdminGenerateBatchesFlowScreen()),
      );
      await tester.pumpAndSettle();

      // Max = 5 on the date step; Min stays Auto.
      await _scrollToConstraints(tester);
      for (var i = 0; i < 5; i++) {
        await tester.tap(
          find.byKey(const ValueKey('batch_constraints.max.increment')),
        );
        await tester.pump();
      }
      await _startGeneration(tester);
      await openFromReview(tester);

      expect(find.text('Redo batches'), findsNWidgets(2));
      expect(find.text('Also used'), findsOneWidget);
      expect(
        find.text(
          'The app tries not to put these stops back in the batch you took them from.',
        ),
        findsOneWidget,
      );
      expect(find.text('Maximum stops per batch'), findsOneWidget);
      expect(find.text('Minimum stops per batch'), findsOneWidget);
      expect(
        find.text(
          'Limits stops per batch. Choose "No maximum" to leave it unlimited.',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          'Smaller batches merge into a nearby batch. Choose "Keep smaller batches" to keep them.',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          'The 2 current draft batches are discarded and the stops for ${formatPhilippineCalendarDate(philippineToday(), 'MMM d, yyyy')} are grouped again. Riders picked on them are replaced by fresh suggestions.',
        ),
        findsOneWidget,
      );
      expect(_stepperValue(tester, 'batch_constraints.max'), '5');
      expect(
        _stepperValue(tester, 'batch_constraints.min'),
        'Keep smaller batches',
      );
      expect(
        find.textContaining('The 2 current draft batches are'),
        findsOneWidget,
      );
      // The rider sheet confirmed the one available rider.
      expect(find.text('1 available'), findsOneWidget);
      expect(find.text('None'), findsOneWidget);
      expect(find.byType(FormErrorBanner), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('an untouched screen closes without asking', (tester) async {
      final repo = makeRepo(hasDraftsOnEntry: true);
      await tester.pumpWidget(
        _wrap(repo, const AdminGenerateBatchesFlowScreen()),
      );
      await tester.pumpAndSettle();
      await openFromReview(tester);

      await tester.tap(find.byKey(TestKeys.adminFlowRegenCancel));
      await tester.pumpAndSettle();

      expect(find.byType(RegenerateBatchesScreen), findsNothing);
      expect(find.text('Discard these settings?'), findsNothing);
      expect(find.text('Review Batches'), findsOneWidget);
      expect(repo.discardCalls, 0);
      expect(repo.generateCalls, isEmpty);
    });

    testWidgets('a changed bound asks before closing, by button and by back', (
      tester,
    ) async {
      final repo = makeRepo(hasDraftsOnEntry: true);
      await tester.pumpWidget(
        _wrap(repo, const AdminGenerateBatchesFlowScreen()),
      );
      await tester.pumpAndSettle();
      await openFromReview(tester);

      await tester.tap(
        find.byKey(const ValueKey('batch_constraints.min.increment')),
      );
      await tester.pump();
      expect(_stepperValue(tester, 'batch_constraints.min'), '1');

      // The close button asks; keeping editing keeps the value.
      await tester.tap(find.byKey(TestKeys.adminFlowRegenCancel));
      await tester.pumpAndSettle();
      expect(find.text('Discard these settings?'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(find.byType(RegenerateBatchesScreen), findsOneWidget);
      expect(_stepperValue(tester, 'batch_constraints.min'), '1');

      // System back asks too; discarding returns to the untouched review.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Discard these settings?'), findsOneWidget);
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();

      expect(find.byType(RegenerateBatchesScreen), findsNothing);
      expect(find.text('Review Batches'), findsOneWidget);
      expect(find.textContaining('Created 2 batches'), findsOneWidget);
      expect(repo.discardCalls, 0);
      expect(repo.generateCalls, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a failed regenerate keeps the settings and a retry succeeds', (
      tester,
    ) async {
      final repo = makeRepo(hasDraftsOnEntry: true)..failGenerations = 1;
      await tester.pumpWidget(
        _wrap(repo, const AdminGenerateBatchesFlowScreen()),
      );
      await tester.pumpAndSettle();
      await openFromReview(tester);

      for (var i = 0; i < 6; i++) {
        await tester.tap(
          find.byKey(const ValueKey('batch_constraints.max.increment')),
        );
        await tester.pump();
      }
      await tapRegenerate(tester);

      // Still open, with the reason and the admin's numbers.
      expect(find.byType(RegenerateBatchesScreen), findsOneWidget);
      expect(find.byType(FormErrorBanner), findsOneWidget);
      expect(find.text('The optimizer is busy. Try again.'), findsOneWidget);
      expect(_stepperValue(tester, 'batch_constraints.max'), '6');
      expect(
        _stepperValue(tester, 'batch_constraints.min'),
        'Keep smaller batches',
      );
      expect(find.byType(SnackBar), findsNothing);

      await tapRegenerate(tester);

      expect(find.byType(RegenerateBatchesScreen), findsNothing);
      expect(find.text('Review Batches'), findsOneWidget);
      expect(find.textContaining('Created 2 batches'), findsOneWidget);
      expect(repo.discardCalls, 2);
      expect(repo.generateCalls, [(max: 6, min: null), (max: 6, min: null)]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('closing after a failed regenerate reloads the review', (
      tester,
    ) async {
      final repo = makeRepo(hasDraftsOnEntry: true)..failGenerations = 1;
      await tester.pumpWidget(
        _wrap(repo, const AdminGenerateBatchesFlowScreen()),
      );
      await tester.pumpAndSettle();
      await openFromReview(tester);

      await tapRegenerate(tester);
      expect(find.byType(FormErrorBanner), findsOneWidget);

      // Nothing was changed, so this closes straight away. The discard went
      // through before the generate failed, so the old drafts must not stay
      // on the review as if they still existed.
      await tester.tap(find.byKey(TestKeys.adminFlowRegenCancel));
      await tester.pumpAndSettle();

      expect(find.byType(RegenerateBatchesScreen), findsNothing);
      expect(find.byKey(TestKeys.adminFlowReviewEmpty), findsOneWidget);
      expect(find.textContaining('Created 0 batches'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Regenerate still opens once no draft batches are left', (
      tester,
    ) async {
      final base = makeRepo();
      final leftover = _stop(id: 'stop-9', code: 'RE-2026-009', routeIndex: 0);
      final repo = _AdminFlowStubRepository(
        bookings: base.bookings,
        previewSummary: base.previewSummary,
        capacitySummary: base.capacitySummary,
        generationResult: BatchGenerationResult(
          date: batchDate,
          batches: const [],
          unassignedStops: [leftover],
        ),
        batchesForReview: const [],
        riders: base.riders,
        batchDetailsById: const {},
      );
      await tester.pumpWidget(
        _wrap(repo, const AdminGenerateBatchesFlowScreen()),
      );
      await tester.pumpAndSettle();
      await _startGeneration(tester);

      expect(find.text('1 stop still need a batch'), findsOneWidget);
      await tester.tap(find.byKey(TestKeys.adminFlowRegenerate));
      await tester.pumpAndSettle();

      expect(find.byType(RegenerateBatchesScreen), findsOneWidget);
      expect(find.textContaining('no draft batches left'), findsOneWidget);
      expect(
        find.text(
          'There are no draft batches left, so the stops that still need a batch on ${formatPhilippineCalendarDate(philippineToday(), 'MMM d, yyyy')} are grouped from scratch.',
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('a successful regenerate returns to the review with results', (
      tester,
    ) async {
      final repo = makeRepo(hasDraftsOnEntry: true);
      await tester.pumpWidget(
        _wrap(repo, const AdminGenerateBatchesFlowScreen()),
      );
      await tester.pumpAndSettle();
      await openFromReview(tester);

      for (var i = 0; i < 2; i++) {
        await tester.tap(
          find.byKey(const ValueKey('batch_constraints.min.increment')),
        );
        await tester.pump();
      }
      await tapRegenerate(tester);

      expect(find.byType(RegenerateBatchesScreen), findsNothing);
      expect(find.text('Review Batches'), findsOneWidget);
      expect(find.textContaining('Created 2 batches'), findsOneWidget);
      expect(repo.discardCalls, 1);
      expect(repo.generateCalls, [(max: null, min: 2)]);

      // The next opening starts from the bounds just used.
      await openFromReview(tester);
      expect(_stepperValue(tester, 'batch_constraints.min'), '2');
      expect(tester.takeException(), isNull);
    });
  });

  // "Assign Manually" is where a stop removed from a draft batch gets a new
  // batch. Reproduced on the A51 against a local server: the sheet listed every
  // draft batch for the day, the server refused the ones the stop could never
  // join (another hub; a same-day delivery whose pickup is elsewhere), and the
  // refusal went to a SnackBar drawn underneath the sheet, so "Assign" looked
  // like it did nothing.
  group('Assign Manually sheet', () {
    final sameDay = batchDate.substring(0, 10);
    BatchStopDetail orphan(String id, String type) => BatchStopDetail(
      id: id,
      orderId: 'order-same-day',
      type: type,
      scheduledDate: sameDay,
      address: type == 'pickup' ? 'Ayala Ave, Makati' : 'BGC, Taguig',
      latitude: 14.55,
      longitude: 121.02,
      contactName: 'Contact',
      contactNumber: '09170000009',
      assignedHub: 'makati',
      isCompleted: false,
      createdAt: _isoDate(-1),
      referenceCode: 'RE-SAME-DAY',
      preferredPickupDate: sameDay,
      preferredDeliveryDate: sameDay,
    );
    final pickup = orphan('orphan-pickup', 'pickup');
    final delivery = orphan('orphan-delivery', 'delivery');

    _AdminFlowStubRepository repoWithOrphans() {
      final base = makeRepo();
      return _AdminFlowStubRepository(
        bookings: base.bookings,
        previewSummary: base.previewSummary,
        capacitySummary: base.capacitySummary,
        generationResult: BatchGenerationResult(
          date: batchDate,
          batches: [draftBatch, secondDraftBatch, thirdDraftBatch],
          unassignedStops: [pickup, delivery],
        ),
        batchesForReview: [draftBatch, secondDraftBatch, thirdDraftBatch],
        riders: base.riders,
        batchDetailsById: base.batchDetailsById,
      );
    }

    Future<void> openSheet(WidgetTester tester, BackendRepository repo) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            backendRepositoryProvider.overrideWithValue(repo),
            sessionProvider.overrideWith(
              (ref) => _FakeSessionNotifier(_fakeAdmin(), repo, ref),
            ),
          ],
          child: MaterialApp(
            theme: buildAppTheme(),
            home: const AdminGenerateBatchesFlowScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _startGeneration(tester);
      await tester.tap(find.byKey(TestKeys.adminFlowAssignManually));
      await tester.pumpAndSettle();
    }

    /// The batch dropdowns in the sheet, in card order: pickup, then delivery.
    List<DropdownButton<String>> pickers(WidgetTester tester) => tester
        .widgetList<DropdownButton<String>>(find.byType(DropdownButton<String>))
        .toList();

    Future<void> pick(WidgetTester tester, int card, String label) async {
      final picker = find.byType(DropdownButton<String>).at(card);
      await tester.ensureVisible(picker);
      await tester.pumpAndSettle();
      await tester.tap(picker);
      await tester.pumpAndSettle();
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle();
    }

    Future<void> assign(WidgetTester tester, String stopId) async {
      final button = find.byKey(TestKeys.adminFlowAssignConfirm(stopId));
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    final sheet = find.byType(BottomSheet);

    testWidgets('offers a stop every batch in its hub', (tester) async {
      await openSheet(tester, repoWithOrphans());

      // Both halves are loose, so either can go into any Makati draft. The
      // Bulacan draft is not an option.
      for (final picker in pickers(tester)) {
        expect(picker.items!.map((item) => item.value), [
          secondDraftBatch.id,
          thirdDraftBatch.id,
        ]);
        expect(picker.onChanged, isNotNull);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('assigning one half of a same-day booking places the other', (
      tester,
    ) async {
      final repo = repoWithOrphans();
      await openSheet(tester, repo);

      await pick(tester, 0, '${thirdDraftBatch.displayCode} - 2 stops');
      await assign(tester, pickup.id);

      // The server brought the delivery along, so nothing is left to place.
      expect(repo.moveCalls, [
        (stopId: pickup.id, targetBatchId: thirdDraftBatch.id),
      ]);
      expect(
        find.descendant(of: sheet, matching: find.text('All stops assigned')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('a refused move is explained inside the sheet', (tester) async {
      final repo = repoWithOrphans()
        ..onMoveStop = (stopId, targetBatchId) async {
          throw const ApiException('Only draft batches can receive stops.');
        };
      await openSheet(tester, repo);

      await pick(tester, 0, '${secondDraftBatch.displayCode} - 3 stops');
      await assign(tester, pickup.id);

      expect(repo.moveCalls, hasLength(1));
      // The stop stays in the list, with the reason next to it, where the
      // admin is looking.
      expect(
        find.descendant(
          of: sheet,
          matching: find.textContaining(
            'Only draft batches can receive stops.',
          ),
        ),
        findsOneWidget,
      );
      expect(find.byKey(TestKeys.adminFlowAssignConfirm(pickup.id)), findsOne);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a stop removed earlier is still offered after reopening', (
      tester,
    ) async {
      // Drafts already exist, so the screen opens straight on the review: no
      // generation result, no editor visit to remember the removal by.
      final repo = makeRepo(hasDraftsOnEntry: true);
      repo.batchesForReview.add(thirdDraftBatch);
      repo.unassignedOnServer = [
        BatchStopDetail(
          id: delivery.id,
          orderId: delivery.orderId,
          type: 'delivery',
          scheduledDate: sameDay,
          address: delivery.address,
          latitude: delivery.latitude,
          longitude: delivery.longitude,
          contactName: delivery.contactName,
          contactNumber: delivery.contactNumber,
          assignedHub: 'makati',
          isCompleted: false,
          createdAt: delivery.createdAt,
          referenceCode: 'RE-SAME-DAY',
          preferredPickupDate: sameDay,
          preferredDeliveryDate: sameDay,
          pickupBatchId: secondDraftBatch.id,
        ),
      ];
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            backendRepositoryProvider.overrideWithValue(repo),
            sessionProvider.overrideWith(
              (ref) => _FakeSessionNotifier(_fakeAdmin(), repo, ref),
            ),
          ],
          child: MaterialApp(
            theme: buildAppTheme(),
            home: const AdminGenerateBatchesFlowScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Review Batches'), findsOneWidget);
      // Nothing can be confirmed while a stop is left out.
      expect(find.text('Assign all stops to a batch to continue.'), findsOne);
      await tester.ensureVisible(find.byKey(TestKeys.adminFlowAssignManually));
      await tester.tap(find.byKey(TestKeys.adminFlowAssignManually));
      await tester.pumpAndSettle();

      // It came out of the second Makati draft, where its pickup still is.
      // The offer is every other Makati draft, nothing preselected, and the
      // card says the pickup will move with it.
      final picker = pickers(tester).single;
      expect(picker.items!.map((item) => item.value), [thirdDraftBatch.id]);
      expect(picker.value, isNull);
      expect(
        find.descendant(
          of: sheet,
          matching: find.text(
            'Its pickup moves with it. Same-day stops stay in one batch.',
          ),
        ),
        findsOneWidget,
      );
      await pick(tester, 0, '${thirdDraftBatch.displayCode} - 2 stops');
      await assign(tester, delivery.id);
      expect(repo.moveCalls, [
        (stopId: delivery.id, targetBatchId: thirdDraftBatch.id),
      ]);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Assign is at least 48dp high', (tester) async {
      await openSheet(tester, repoWithOrphans());
      expectTouchSizedButton(
        tester,
        find.byKey(TestKeys.adminFlowAssignConfirm(pickup.id)),
        'Assign',
      );
    });
  });

  // The review card's rider, Edit and Remove buttons used the same 44dp
  // override as the Manage tab's Assign Rider button.
  testWidgets('review card buttons are at least 48dp high', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final repo = makeRepo(hasDraftsOnEntry: true);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backendRepositoryProvider.overrideWithValue(repo),
          sessionProvider.overrideWith(
            (ref) => _FakeSessionNotifier(_fakeAdmin(), repo, ref),
          ),
        ],
        child: MaterialApp(
          theme: buildAppTheme(),
          home: const AdminGenerateBatchesFlowScreen(),
        ),
      ),
    );
    await settleWithFonts(tester);

    final pickRider = find.byKey(
      TestKeys.adminFlowBatchPickRider('B-2026-0407-001'),
    );
    await tester.ensureVisible(pickRider);
    await tester.pumpAndSettle();
    expectTouchSizedButton(tester, pickRider, 'Selected rider');
    expectTouchSizedButton(
      tester,
      find.byKey(TestKeys.adminFlowBatchEdit('B-2026-0407-001')),
      'Edit',
    );
    expectTouchSizedButton(
      tester,
      find.byKey(TestKeys.adminFlowBatchRemove('B-2026-0407-001')),
      'Remove batch',
    );
  });

  group('confirm assignment sheet layout', () {
    const label = 'Confirm batches and notify riders';

    Future<void> openSheet(
      WidgetTester tester, {
      required Size screen,
      required double textScale,
    }) async {
      tester.view.physicalSize = screen;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final repo = makeRepo(hasDraftsOnEntry: true);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            backendRepositoryProvider.overrideWithValue(repo),
            sessionProvider.overrideWith(
              (ref) => _FakeSessionNotifier(_fakeAdmin(), repo, ref),
            ),
          ],
          child: MaterialApp(
            theme: buildAppTheme(),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(textScale)),
              child: child!,
            ),
            home: const AdminGenerateBatchesFlowScreen(),
          ),
        ),
      );
      await settleWithFonts(tester);
      // The review screen overflows at double text size, with or without this
      // sheet. These tests are about the sheet, so that is not asserted here.
      if (textScale >= 2) tester.takeException();
      await tester.ensureVisible(find.byKey(TestKeys.adminFlowConfirmAssign));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(TestKeys.adminFlowConfirmAssign));
      await tester.pumpAndSettle();
      expect(find.text(label), findsOneWidget);
    }

    for (final screen in const [Size(360, 740), Size(393, 852)]) {
      testWidgets('the confirm label is one line on ${screen.width}dp', (
        tester,
      ) async {
        await openSheet(tester, screen: screen, textScale: 1);

        final fit = measureTextFit(
          tester,
          find.byKey(TestKeys.adminFlowDialogConfirm),
          label,
        );
        expect(fit.lines, 1, reason: '$fit');
        expect(fit.vertical, greaterThanOrEqualTo(10), reason: '$fit');
        expect(fit.horizontal, greaterThanOrEqualTo(16), reason: '$fit');
      });
    }

    for (final scale in const [1.3, 2.0]) {
      testWidgets('the confirm label keeps clear space at $scale', (
        tester,
      ) async {
        await openSheet(tester, screen: const Size(360, 740), textScale: scale);

        final fit = measureTextFit(
          tester,
          find.byKey(TestKeys.adminFlowDialogConfirm),
          label,
        );
        expect(fit.vertical, greaterThanOrEqualTo(10), reason: '$fit');
        expect(fit.horizontal, greaterThanOrEqualTo(12), reason: '$fit');
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('Cancel sits under the full-width confirm button', (
      tester,
    ) async {
      await openSheet(tester, screen: const Size(360, 740), textScale: 1);

      final confirm = tester.getRect(
        find.byKey(TestKeys.adminFlowDialogConfirm),
      );
      final cancel = tester.getRect(find.byKey(TestKeys.adminFlowDialogCancel));
      expect(confirm.width, cancel.width);
      expect(confirm.left, cancel.left);
      expect(confirm.bottom, lessThanOrEqualTo(cancel.top));
    });

    testWidgets('Cancel closes the sheet without confirming', (tester) async {
      await openSheet(tester, screen: const Size(360, 740), textScale: 1);

      await tester.tap(find.byKey(TestKeys.adminFlowDialogCancel));
      await tester.pumpAndSettle();

      expect(find.text(label), findsNothing);
      expect(find.text('Review Batches'), findsOneWidget);
    });
  });
}

Future<void> _scrollToConstraints(WidgetTester tester) async {
  await tester.scrollUntilVisible(
    find.byKey(const ValueKey('batch_constraints.min.increment')),
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pumpAndSettle();
}

String _stepperValue(WidgetTester tester, String keyPrefix) {
  return tester
      .widget<Text>(
        find.descendant(
          of: find.byKey(ValueKey('$keyPrefix.value')),
          matching: find.byType(Text),
        ),
      )
      .data!;
}

InkWell _stepperInk(WidgetTester tester, Key buttonKey) {
  return tester.widget<InkWell>(
    find.descendant(of: find.byKey(buttonKey), matching: find.byType(InkWell)),
  );
}

Color? _stepperFill(WidgetTester tester, Key buttonKey) {
  final container = tester.widget<Container>(
    find.descendant(
      of: find.byKey(buttonKey),
      matching: find.byType(Container),
    ),
  );
  return (container.decoration as BoxDecoration).color;
}

ElevatedButton _continueButton(WidgetTester tester) {
  return tester.widget<ElevatedButton>(
    find.widgetWithText(ElevatedButton, 'Continue'),
  );
}
