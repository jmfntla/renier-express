// Fixture-only admin batch screenshots. Existing drafts resume in review;
// step2 captures success after confirming the fixture rider assignments.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/screens/admin/admin_batch_detail_screen.dart';
import 'package:renier_express/screens/admin/admin_generate_batches_flow_screen.dart';
import 'package:renier_express/screens/admin/batch_add_orders_screen.dart';
import 'package:renier_express/screens/admin/batch_split_screen.dart';
import 'package:renier_express/screens/admin/regenerate_batches_screen.dart';
import 'package:renier_express/utils/philippine_time.dart';

import 'shot_support.dart';

class _BatchShotRepo extends ShotRepo {
  final day = philippineDateKey(philippineToday());
  final updatedBatchIds = <String>[];
  final optimizedBatchIds = <String>[];

  late final drafts = [
    _summary('draft-bulacan', 'B-1103-01', 'bulacan', 'rider-1'),
    _summary('draft-manila', 'B-1103-02', 'manila', 'rider-2'),
    _summary('draft-cavite', 'B-1103-03', 'cavite', 'rider-2'),
  ];

  BatchSummary _summary(String id, String code, String hub, String riderId) =>
      BatchSummary(
        id: id,
        batchCode: code,
        hub: hub,
        stopCount: 5,
        status: 'draft',
        batchDate: day,
        isConfirmed: false,
        isRouteOptimized: false,
        assignedRiderId: riderId,
        assignedRiderName: riderId == 'rider-1'
            ? 'Carlo Reyes'
            : 'Miguel Santos',
        pickupCount: 2,
        deliveryCount: 3,
        orderCount: 3,
        totalDistanceKm: hub == 'cavite' ? 32.8 : 24.6,
        estimatedDurationHours: 2.5,
      );

  List<BatchStopDetail> stops(
    String batchId, {
    String hub = 'bulacan',
    bool active = false,
  }) {
    final locations = switch (hub) {
      'manila' => [
        ('Liza Mendoza', '28 Juan Luna St, Binondo, Manila', 14.6004, 120.9748),
        (
          'Paolo Garcia',
          '156 Espana Blvd, Sampaloc, Manila',
          14.6132,
          120.9954,
        ),
        ('Ana Cruz', '72 Taft Avenue, Malate, Manila', 14.5652, 120.9931),
        ('Jose Ramos', '18 P. Ocampo St, Pasay City', 14.5594, 120.9982),
        ('Mia Flores', '45 Ayala Avenue, Makati City', 14.5547, 121.0244),
      ],
      'cavite' => [
        ('Liza Mendoza', '24 Molino Blvd, Bacoor, Cavite', 14.4236, 120.9743),
        ('Paolo Garcia', '16 Aguinaldo Hwy, Imus, Cavite', 14.4297, 120.9367),
        ('Ana Cruz', '81 Quirino Avenue, Las Pinas City', 14.4826, 120.9814),
        ('Jose Ramos', '12 Sucat Road, Paranaque City', 14.4669, 121.0216),
        ('Mia Flores', '35 Alabang-Zapote Rd, Las Pinas', 14.4445, 120.9939),
      ],
      _ => [
        (
          'Liza Mendoza',
          '23 MacArthur Hwy, Marilao, Bulacan',
          14.7574,
          120.9482,
        ),
        (
          'Paolo Garcia',
          '18 Gov. Pascual Ave, Malabon City',
          14.6688,
          120.9568,
        ),
        ('Ana Cruz', '42 Rizal Avenue, Caloocan City', 14.6507, 120.9835),
        ('Jose Ramos', '67 West Avenue, Quezon City', 14.6418, 121.0252),
        ('Mia Flores', '12 Scout Tobias, Quezon City', 14.6347, 121.0348),
      ],
    };
    return [
      for (var i = 0; i < locations.length; i++)
        BatchStopDetail(
          id: '$batchId-stop-${i + 1}',
          orderId: '$batchId-order-${[1, 2, 1, 2, 3][i]}',
          type: i < 2 ? 'pickup' : 'delivery',
          scheduledDate: day,
          address: locations[i].$2,
          latitude: locations[i].$3,
          longitude: locations[i].$4,
          contactName: locations[i].$1,
          contactNumber: '0917123456$i',
          assignedHub: hub,
          isCompleted: active && i < 2,
          createdAt: '${day}T07:30:00+08:00',
          batchId: batchId,
          routeSequenceIndex: i + 1,
          referenceCode: 'RE-1103-${[101, 102, 101, 102, 103][i]}',
          recipientName: locations[i < 2 ? i + 2 : i].$1,
          senderName: i == 4 ? 'Rosa Lim' : locations[i % 2].$1,
          senderContact: '09181234567',
          pickupAddress: i == 4
              ? '90 Banawe Street, Quezon City'
              : locations[i % 2].$2,
          dropoffAddress: locations[i < 2 ? i + 2 : i].$2,
          itemDescription: i.isEven ? 'Clothing - sealed parcel' : 'Documents',
          currentStatus: active ? 'out_for_delivery' : 'confirmed',
          timeWindowPreference: i.isEven ? 'morning' : 'afternoon',
          preferredPickupDate: day,
          preferredDeliveryDate: day,
          riderRemarks: active && i == 0
              ? 'Parcel collected at reception.'
              : null,
        ),
    ];
  }

  BatchDetail detail(String id) {
    final active = id == 'active-bulacan';
    final summary = active
        ? drafts.first
        : drafts.singleWhere((b) => b.id == id);
    return BatchDetail(
      id: id,
      batchCode: active ? 'B-1103-04' : summary.batchCode,
      hub: summary.hub,
      stopCount: 5,
      batchDate: day,
      isConfirmed: active,
      isRouteOptimized: active,
      canEdit: !active,
      status: active ? 'active' : 'draft',
      statusLabel: active ? 'In Progress' : 'Draft',
      assignedRiderId: summary.assignedRiderId,
      assignedRiderName: summary.assignedRiderName,
      assignedRiderCoverageZone: [summary.hub],
      totalDistanceKm: summary.totalDistanceKm,
      estimatedDurationHours: summary.estimatedDurationHours,
      stops: stops(id, hub: summary.hub, active: active),
    );
  }

  @override
  Future<BatchDetail> batchDetail(
    String accessToken,
    String batchId, {
    bool forceRefresh = false,
  }) async => detail(batchId);

  @override
  Future<List<BatchStopDetail>> eligibleStopsForBatch(
    String accessToken,
    String batchId, {
    bool forceRefresh = false,
  }) async => stops('eligible');

  @override
  Future<List<BatchSummary>> batches(
    String accessToken, {
    String? date,
    bool forceRefresh = false,
  }) async => drafts;

  @override
  Future<List<AdminRiderSummary>> adminRiders(
    String accessToken, {
    bool forceRefresh = false,
  }) async => const [
    AdminRiderSummary(
      id: 'rider-1',
      profileId: 'profile-carlo',
      fullName: 'Carlo Reyes',
      email: 'carlo@example.test',
      contactNumber: '09171234567',
      coverageZone: ['bulacan', 'manila'],
      isAvailable: true,
      status: 'available',
      currentBatchStopCount: 0,
      remainingStops: 0,
      completedToday: 4,
      vehiclePlate: '123 ABC',
    ),
    AdminRiderSummary(
      id: 'rider-2',
      profileId: 'profile-miguel',
      fullName: 'Miguel Santos',
      email: 'miguel@example.test',
      contactNumber: '09181234567',
      coverageZone: ['manila', 'cavite'],
      isAvailable: true,
      status: 'available',
      currentBatchStopCount: 0,
      remainingStops: 0,
      completedToday: 3,
      vehiclePlate: '456 DEF',
    ),
  ];

  @override
  Future<CapacitySummary> capacity(
    String accessToken,
    DateTime date, {
    bool forceRefresh = false,
  }) async => CapacitySummary(
    date: day,
    remainingCapacity: 126,
    totalCapacity: 150,
    usedCapacity: 24,
  );

  @override
  Future<BatchPreviewSummary> batchPreviewSummary(
    String accessToken,
    DateTime date, {
    bool forceRefresh = false,
  }) async => BatchPreviewSummary(
    date: day,
    stopCount: 15,
    pickupCount: 6,
    deliveryCount: 9,
    orderCount: 9,
  );

  BatchGenerationResult get generationResult => BatchGenerationResult(
    date: day,
    batches: drafts,
    unassignedStops: const [],
  );

  // Every batch mutator stays local, including those behind untapped controls.
  @override
  Future<BatchGenerationResult> generateBatches(
    String accessToken, {
    List<String>? availableRiderIds,
    required DateTime date,
    List<({double lat, double lng, String stopId})>? excludedAssignments,
    int? maxStopsPerBatch,
    int? minStopsPerBatch,
  }) async => generationResult;

  @override
  Future<void> updateBatch(
    String accessToken,
    String batchId, {
    String? assignedRiderId,
    bool? isConfirmed,
  }) async {
    updatedBatchIds.add(batchId);
  }

  @override
  Future<void> optimizeBatchRoute(String accessToken, String batchId) async {
    optimizedBatchIds.add(batchId);
  }

  @override
  Future<void> discardDraftBatches(
    String accessToken, {
    required DateTime date,
  }) async {}

  @override
  Future<void> moveStop(
    String accessToken,
    String stopId, {
    String? targetBatchId,
    int? routeSequenceIndex,
    bool clearBatch = false,
  }) async {}

  @override
  Future<void> splitBatch(
    String accessToken,
    String batchId, {
    required List<String> stopIds,
  }) async {}

  @override
  Future<void> mergeBatches(
    String accessToken, {
    required String sourceBatchId,
    required String targetBatchId,
  }) async {}

  @override
  Future<void> deleteBatch(String accessToken, String batchId) async {}
}

Future<void> _open(
  WidgetTester tester,
  _BatchShotRepo repo,
  Widget screen,
  String name,
) async {
  await setupShot(tester, height: 1600);
  await tester.pumpWidget(
    routedApp(repo, shotUser(UserRole.admin, 'Renier Admin'), screen, '/$name'),
  );
}

Future<void> _tap(WidgetTester tester, Key key) async {
  final button = find.byKey(key);
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  for (final edit in [false, true]) {
    final name = edit ? 'admin_batch_detail_edit' : 'admin_batch_detail';
    testWidgets(name, (tester) async {
      final repo = _BatchShotRepo();
      await _open(
        tester,
        repo,
        AdminBatchDetailScreen(
          batchId: edit ? 'draft-bulacan' : 'active-bulacan',
          startInEditMode: edit,
        ),
        name,
      );
      await shot(tester, name);
      expect(find.byKey(TestKeys.adminBatchError), findsNothing);
      expect(find.text('Carlo Reyes'), findsWidgets);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('admin_generate_flow and fixture confirmation', (tester) async {
    final repo = _BatchShotRepo();
    await _open(
      tester,
      repo,
      const AdminGenerateBatchesFlowScreen(),
      'admin_generate_flow',
    );
    await shot(tester, 'admin_generate_flow');
    expect(find.byKey(TestKeys.adminFlowReviewEmpty), findsNothing);
    // Later cards are lazily built and may be below the enlarged-text viewport.
    expect(
      find.byKey(TestKeys.adminFlowBatchCard(repo.drafts.first.id)),
      findsOneWidget,
    );
    await _tap(tester, TestKeys.adminFlowConfirmAssign);
    await _tap(tester, TestKeys.adminFlowDialogConfirm);
    await shot(tester, 'admin_generate_flow_step2');
    expect(repo.updatedBatchIds, unorderedEquals(repo.drafts.map((b) => b.id)));
    expect(
      repo.optimizedBatchIds,
      unorderedEquals(repo.drafts.map((b) => b.id)),
    );
    expect(find.byKey(TestKeys.adminFlowViewBatches), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('admin_batch_add_orders', (tester) async {
    final repo = _BatchShotRepo();
    await _open(
      tester,
      repo,
      BatchAddOrdersScreen(
        batch: repo.detail('draft-bulacan'),
        loadStops: () => repo.eligibleStopsForBatch('token', 'draft-bulacan'),
        addStop: (_) async {},
      ),
      'admin_batch_add_orders',
    );
    await tester.pump();
    await _tap(tester, TestKeys.adminBatchStopPick('eligible-stop-1'));
    await _tap(tester, TestKeys.adminBatchStopPick('eligible-stop-3'));
    await shot(tester, 'admin_batch_add_orders');
    expect(find.byKey(TestKeys.adminBatchOrdersError), findsNothing);
    expect(find.byKey(TestKeys.adminBatchOrdersEmpty), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('admin_batch_split', (tester) async {
    final repo = _BatchShotRepo();
    await _open(
      tester,
      repo,
      BatchSplitScreen(
        batch: repo.detail('draft-bulacan'),
        onSplit: (_) async {},
      ),
      'admin_batch_split',
    );
    await tester.pump();
    await _tap(tester, TestKeys.adminBatchStopPick('draft-bulacan-stop-1'));
    await _tap(tester, TestKeys.adminBatchStopPick('draft-bulacan-stop-3'));
    await shot(tester, 'admin_batch_split');
    expect(find.textContaining('Liza Mendoza'), findsWidgets);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('admin_regenerate', (tester) async {
    final repo = _BatchShotRepo();
    await _open(
      tester,
      repo,
      RegenerateBatchesScreen(
        date: philippineToday(),
        initialConstraints: const BatchConstraints(
          maxStopsPerBatch: 12,
          minStopsPerBatch: 4,
        ),
        draftBatchCount: 3,
        availableRiderCount: 2,
        excludedStopCount: 2,
        onSubmit: (_) async => repo.generationResult,
      ),
      'admin_regenerate',
    );
    await shot(tester, 'admin_regenerate');
    expect(find.byKey(TestKeys.adminFlowRegenConfirm), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
