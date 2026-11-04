// Shared pieces for the visual harness files in test_visual/: a stub
// repository, session overrides, app wrappers and the shot() helper.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:renier_express/config/app_theme.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/providers/developer_mode_provider.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';
import 'package:renier_express/utils/philippine_time.dart';

import '../test/support/form_test_fonts.dart';

/// `--dart-define=TEXT_SCALE=1.3` renders everything at a larger system text
/// size; shots then land as `<name>@1.3.png`.
const shotTextScale = String.fromEnvironment('TEXT_SCALE', defaultValue: '1.0');

Widget scaledShotBuilder(BuildContext context, Widget? child) => MediaQuery(
  data: MediaQuery.of(
    context,
  ).copyWith(textScaler: TextScaler.linear(double.parse(shotTextScale))),
  child: child!,
);

class ShotRepo extends BackendRepository {
  ShotRepo() : super(ApiClient());

  @override
  Future<AiStatusSummary> aiStatus(
    String accessToken, {
    bool forceRefresh = false,
  }) async => const AiStatusSummary(
    trainingDataCount: 6806,
    daysCollected: 90,
    forecastStatus: 'active',
    prophetEnabled: true,
    prophetPhase: 'active',
    prophetDaysCollected: 90,
    prophetLastRetrain: '2026-10-02T08:00:00Z',
    prophetMae: 2.5,
    prophetMape: 0.12,
    xgboostEnabled: true,
    xgboostPhase: 'active',
    xgboostDeliveriesCollected: 6806,
    xgboostLastRetrain: '2026-10-02T08:00:00Z',
    xgboostMae: 8.5,
    xgboostWithin30: 0.94,
  );

  @override
  Future<ForecastSummary> forecast(
    String accessToken, {
    bool forceRefresh = false,
  }) async => ForecastSummary(
    available: true,
    days: List.generate(
      14,
      (i) => ForecastDay(
        date: '2026-10-${(i + 3).toString().padLeft(2, '0')}',
        predictedBookings: 20 + i.toDouble(),
        lower: 15 + i.toDouble(),
        upper: 30 + i.toDouble(),
      ),
    ),
  );

  @override
  Future<ResultPage<BookingSummary>> memberBookings(
    String accessToken, {
    bool forceRefresh = false,
    int? limit,
    int? offset,
    String? search,
  }) async {
    final items = [
      _booking('b1', 'REF-1042', 'out_for_delivery', 'Maria Santos'),
      _booking('b2', 'REF-1039', 'confirmed', 'Pedro Reyes'),
      _booking('b3', 'REF-1031', 'delivered', 'Ana Cruz'),
      _booking('b4', 'REF-1029', 'delivered', 'Jose Rizal'),
    ];
    return ResultPage(
      items: items,
      total: items.length,
      limit: items.length,
      offset: 0,
      hasMore: false,
    );
  }

  @override
  Future<List<NotificationItem>> notifications(
    String accessToken, {
    bool forceRefresh = false,
    int? limit,
    int? offset,
  }) async => [];

  @override
  Future<void> preloadMemberPrimaryData(String accessToken) async {}

  @override
  Future<List<SavedAddress>> savedAddresses(
    String token, {
    required bool isSender,
    bool forceRefresh = false,
  }) async => [
    SavedAddress(
      id: isSender ? 'sender-1' : 'recipient-1',
      label: isSender ? 'Home' : 'Office',
      personName: isSender ? 'Juan Dela Cruz' : 'Maria Santos',
      contactNumber: isSender ? '09171234567' : '09181234567',
      address: isSender ? '123 Quezon Ave, QC' : '456 Ayala Avenue, Makati',
      lat: isSender ? 14.55 : 14.56,
      lng: isSender ? 121.02 : 121.03,
    ),
  ];

  @override
  Future<BusinessSettings> businessSettings(
    String token, {
    bool forceRefresh = false,
  }) async => const BusinessSettings(
    deliveryFeePhp: 125,
    riderCommissionPhp: 50,
    cutoffTime: '20:00',
    dailyCapacity: 150,
  );

  @override
  Future<List<RouteStop>> riderTodayRoute(
    String accessToken, {
    bool forceRefresh = false,
  }) async {
    final today = philippineDateKey(DateTime.now());
    RouteStop stop(
      int seq,
      String type,
      String name,
      String address, {
      bool done = false,
    }) => RouteStop(
      stopId: 's$seq',
      orderId: 'o$seq',
      sequence: seq,
      type: type,
      contactName: name,
      address: address,
      status: done ? 'completed' : 'pending',
      orderStatus: done ? 'delivered' : 'out_for_delivery',
      referenceCode: 'REF-10$seq',
      batchId: 'batch-1',
      batchCode: 'B-0412',
      scheduledDate: today,
      isCompleted: done,
      latitude: 14.55 + seq / 100,
      longitude: 121.02,
      batchDate: today,
    );
    return [
      stop(1, 'pickup', 'Juan Dela Cruz', '123 Quezon Ave, QC', done: true),
      stop(2, 'delivery', 'Maria Santos', 'Molino Blvd, Bacoor'),
      stop(3, 'delivery', 'Ana Cruz', '21 Bonifacio St, Marikina'),
    ];
  }

  @override
  Future<RiderEarningsSummary> riderEarnings(
    String accessToken, {
    bool forceRefresh = false,
  }) async => const RiderEarningsSummary(
    totalCompleted: 42,
    totalEarningsPhp: 2100,
    todayCompleted: 1,
    todayEarningsPhp: 50,
    history: [],
  );

  @override
  Future<List<PendingMember>> pendingMembers(
    String accessToken, {
    bool forceRefresh = false,
  }) async => const [];

  @override
  Future<List<BatchSummary>> batches(
    String accessToken, {
    String? date,
    bool forceRefresh = false,
  }) async {
    final day = date ?? philippineDateKey(DateTime.now());
    return [
      BatchSummary(
        id: 'batch-1',
        batchCode: 'B-0412',
        hub: 'bulacan',
        stopCount: 5,
        status: 'in_progress',
        batchDate: day,
        isConfirmed: true,
        isRouteOptimized: true,
        assignedRiderId: 'rider-1',
        assignedRiderName: 'Dino Rider',
        totalDistanceKm: 28,
        estimatedDurationHours: 3.5,
        pickupCount: 2,
        deliveryCount: 3,
        orderCount: 3,
      ),
      BatchSummary(
        id: 'batch-2',
        batchCode: 'B-0413',
        hub: 'manila',
        stopCount: 4,
        status: 'draft',
        batchDate: day,
        isConfirmed: false,
        isRouteOptimized: true,
        pickupCount: 2,
        deliveryCount: 2,
        orderCount: 2,
      ),
    ];
  }

  @override
  Future<ResultPage<BookingSummary>> adminBookings(
    String accessToken, {
    bool forceRefresh = false,
    int? limit,
    int? offset,
    String? search,
  }) => memberBookings(accessToken);

  @override
  Future<List<AdminMemberSummary>> adminMembers(
    String accessToken, {
    bool forceRefresh = false,
  }) async => const [];

  @override
  Future<List<AdminRiderSummary>> adminRiders(
    String accessToken, {
    bool forceRefresh = false,
  }) async => const [
    AdminRiderSummary(
      id: 'rider-1',
      profileId: 'p-1',
      fullName: 'Dino Rider',
      email: 'dino@example.test',
      contactNumber: '09171234567',
      coverageZone: ['bulacan'],
      isAvailable: true,
      status: 'on_route',
      currentBatchStopCount: 5,
      remainingStops: 3,
      completedToday: 2,
      currentBatchId: 'batch-1',
    ),
  ];

  @override
  Future<AdminDashboardSummary> adminDashboard(
    String accessToken, {
    bool forceRefresh = false,
    String? from,
    String? to,
  }) async => const AdminDashboardSummary(
    totalDeliveriesToday: 156,
    activeBatches: 8,
    availableRiders: 6,
    pendingBookings: 12,
    totalOrders: 218,
    completedOrders: 46,
    inTransitOrders: 20,
    failedOrders: 2,
    ordersToday: 40,
    completedToday: 12,
    inTransitToday: 20,
    failedToday: 0,
    completionRatePercent: 64,
    trainingDataCount: 0,
  );
}

BookingSummary _booking(String id, String ref, String status, String name) =>
    BookingSummary(
      id: id,
      referenceCode: ref,
      recipientName: name,
      pickupDate: philippineDateKey(DateTime.now()),
      deliveryDate: philippineDateKey(DateTime.now()),
      status: status,
      pickupAddress: '123 Quezon Ave, QC',
      dropoffAddress: '456 Ayala Avenue, Makati',
    );

class _Session extends SessionNotifier {
  _Session(super.repo, super.ref, SessionUser user) {
    state = user;
  }
}

SessionUser shotUser(UserRole role, String name) => SessionUser(
  id: '${role.name}-1',
  email: '${role.name}@example.test',
  fullName: name,
  contactNumber: '09171234567',
  role: role,
  registrationStatus: RegistrationStatus.approved,
  isActive: true,
  accessToken: 'token',
);

Future<void> _loadIcons() async {
  const flutterRoot = String.fromEnvironment('FLUTTER_ROOT');
  final file = File(
    '$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  final loader = FontLoader('MaterialIcons')
    ..addFont(Future.value(ByteData.sublistView(await file.readAsBytes())));
  await loader.load();
}

Future<void> setupShot(WidgetTester tester, {double height = 1300}) async {
  // Parity dumps need every lazily built row on screen, whatever its height.
  if (shotParity && height < 4000) height = 4000;
  tester.view.physicalSize = Size(393 * 2, height * 2);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  // Real file reads must run outside the test's fake async zone.
  await tester.runAsync(installFormTestFonts);
  await tester.runAsync(_loadIcons);
  // SessionNotifier restores from the keystore on construction.
  // ignore: invalid_use_of_visible_for_testing_member
  SharedPreferences.setMockInitialValues({});
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
        const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
        (call) async => null,
      );
}

List<Override> shotOverrides(ShotRepo repo, SessionUser user) => [
  backendRepositoryProvider.overrideWithValue(repo),
  effectiveDeveloperModeProvider.overrideWithValue(false),
  sessionProvider.overrideWith((ref) => _Session(repo, ref, user)),
];

Widget routedApp(ShotRepo repo, SessionUser user, Widget home, String path) {
  final router = GoRouter(
    initialLocation: path,
    routes: [
      GoRoute(
        path: path,
        builder: (context, state) => Scaffold(body: SafeArea(child: home)),
      ),
    ],
  );
  return ProviderScope(
    overrides: shotOverrides(repo, user),
    child: MaterialApp.router(
      debugShowCheckedModeBanner: false,
      theme: buildAppTheme(),
      builder: scaledShotBuilder,
      routerConfig: router,
    ),
  );
}

/// `--dart-define=PARITY=true` also writes `parity/<name>.txt`: every
/// semantics node with an identifier, text or action, in traversal order.
/// Run the same harness against `main` and diff the two folders
/// (tool/parity_diff.sh) -- a reskin may change how things look, never this
/// list.
const shotParity = bool.fromEnvironment('PARITY');

/// Image decoding runs outside the test's fake clock, so pumping alone leaves
/// the logo blank in the shot.
Future<void> _decodeAssetImages(WidgetTester tester) async {
  await tester.pump();
  await tester.runAsync(() async {
    for (final element in find.byType(Image).evaluate()) {
      final image = (element.widget as Image).image;
      if (image is AssetImage) await precacheImage(image, element);
    }
  });
}

Future<void> shot(WidgetTester tester, String name) async {
  final semantics = shotParity ? tester.ensureSemantics() : null;
  await tester.runAsync(() => GoogleFonts.pendingFonts());
  await _decodeAssetImages(tester);
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
  final suffix = shotTextScale == '1.0' ? '' : '@$shotTextScale';
  if (semantics != null) {
    final lines = <String>[];
    void visit(SemanticsNode node) {
      final data = node.getSemanticsData();
      final actions = [
        for (final action in SemanticsAction.values)
          if (data.hasAction(action)) action.name,
      ];
      final flags = [
        // ignore: deprecated_member_use
        for (final flag in SemanticsFlag.values)
          // ignore: deprecated_member_use
          if (data.hasFlag(flag)) flag.name,
      ]
        ..remove('isFocused')
        // Off-screen is layout, not behaviour.
        ..remove('isHidden');
      final text = [
        if (data.identifier.isNotEmpty) 'id=${data.identifier}',
        if (data.label.isNotEmpty) 'label=${data.label.replaceAll('\n', ' ')}',
        if (data.value.isNotEmpty) 'value=${data.value}',
        if (data.hint.isNotEmpty) 'hint=${data.hint}',
        if (data.tooltip.isNotEmpty) 'tooltip=${data.tooltip}',
      ];
      if (text.isNotEmpty || actions.isNotEmpty) {
        lines.add(
          [
            ...text,
            'actions=${actions.join(',')}',
            'flags=${flags.join(',')}',
          ].join(' | '),
        );
      }
      node.visitChildren((child) {
        visit(child);
        return true;
      });
    }

    for (final view in tester.binding.renderViews) {
      final root = view.owner?.semanticsOwner?.rootSemanticsNode;
      if (root != null) visit(root);
    }
    final file = File('test_visual/parity/$name$suffix.txt');
    file.parent.createSync(recursive: true);
    file.writeAsStringSync('${lines.join('\n')}\n');
    semantics.dispose();
  }
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('shots/$name$suffix.png'),
  );
}
