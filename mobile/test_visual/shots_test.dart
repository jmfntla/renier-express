// Visual harness for the reskin: renders screens with the real theme and
// fonts into test_visual/shots/*.png. Run with --update-goldens; see
// docs/design/VISUAL-REFRESH.md. Lives outside test/ so the default suite
// never runs it.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:renier_express/config/app_theme.dart';
import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/providers/developer_mode_provider.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/screens/admin/admin_home_screen.dart';
import 'package:renier_express/screens/admin/admin_ai_insights_screen.dart';
import 'package:renier_express/screens/admin/admin_analytics_screen.dart';
import 'package:renier_express/screens/admin/admin_invite_codes_screen.dart';
import 'package:renier_express/screens/admin/admin_profile_screen.dart';
import 'package:renier_express/screens/auth/forgot_password_screen.dart';
import 'package:renier_express/screens/auth/pending_approval_screen.dart';
import 'package:renier_express/screens/common/notification_preferences_screen.dart';
import 'package:renier_express/screens/common/support_screens.dart';
import 'package:renier_express/screens/common/terms_of_service_screen.dart';
import 'package:renier_express/screens/member/member_onboarding_screen.dart';
import 'package:renier_express/screens/rider/rider_delivery_history_screen.dart';
import 'package:renier_express/screens/rider/rider_earnings_screen.dart';
import 'package:renier_express/screens/rider/rider_profile_screen.dart';
import 'package:renier_express/screens/admin/admin_orders_screen.dart';
import 'package:renier_express/screens/auth/login_screen.dart';
import 'package:renier_express/screens/auth/register_screen.dart';
import 'package:renier_express/screens/common/notifications_screen.dart';
import 'package:renier_express/screens/member/member_orders_screen.dart';
import 'package:renier_express/screens/member/member_profile_screen.dart';
import 'package:renier_express/screens/member/saved_addresses_screen.dart';
import 'package:renier_express/screens/member/create_booking_screen.dart';
import 'package:renier_express/screens/member/member_home_screen.dart';
import 'package:renier_express/screens/rider/rider_home_screen.dart';
import 'package:renier_express/screens/rider/rider_route_screen.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';
import 'package:renier_express/utils/philippine_time.dart';

import '../test/booking_test_support.dart';
import '../test/support/form_test_fonts.dart';

/// `--dart-define=TEXT_SCALE=1.3` renders everything at a larger system text
/// size; shots then land as `<name>@1.3.png`.
const _textScale = String.fromEnvironment('TEXT_SCALE', defaultValue: '1.0');

Widget _scaled(BuildContext context, Widget? child) => MediaQuery(
  data: MediaQuery.of(
    context,
  ).copyWith(textScaler: TextScaler.linear(double.parse(_textScale))),
  child: child!,
);

class ShotRepo extends BackendRepository {
  ShotRepo() : super(ApiClient());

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
      builder: _scaled,
      routerConfig: router,
    ),
  );
}

Future<void> shot(WidgetTester tester, String name) async {
  await tester.runAsync(() => GoogleFonts.pendingFonts());
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile(
      _textScale == '1.0' ? 'shots/$name.png' : 'shots/$name@$_textScale.png',
    ),
  );
}

void main() {
  testWidgets('member home', (tester) async {
    await setupShot(tester);
    final repo = ShotRepo();
    await tester.pumpWidget(
      routedApp(
        repo,
        shotUser(UserRole.member, 'Justinn Fontanilla'),
        const MemberHomeScreen(),
        '/member',
      ),
    );
    await shot(tester, 'member_home');
  });

  testWidgets('booking flow', (tester) async {
    await setupShot(tester, height: 1500);
    final repo = ShotRepo();
    await tester.pumpWidget(
      ProviderScope(
        overrides: shotOverrides(
          repo,
          shotUser(UserRole.member, 'Juan Dela Cruz'),
        ),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(),
          builder: _scaled,
          home: const CreateBookingScreen(),
        ),
      ),
    );
    await shot(tester, 'booking_1_addresses');
    await fillBookingAddresses(tester);
    await shot(tester, 'booking_1b_filled');
    await tapBooking(tester, TestKeys.bookingNext);
    await shot(tester, 'booking_2_parcel');
    await fillBookingParcel(tester);
    await tapBooking(tester, TestKeys.bookingNext);
    await shot(tester, 'booking_3_schedule');
    await tapBooking(tester, TestKeys.bookingNext);
    await shot(tester, 'booking_4_review');
  });

  testWidgets('rider home', (tester) async {
    await setupShot(tester);
    final repo = ShotRepo();
    await tester.pumpWidget(
      routedApp(
        repo,
        shotUser(UserRole.rider, 'Dino Rider'),
        const RiderHomeScreen(),
        '/rider',
      ),
    );
    await shot(tester, 'rider_home');
  });

  testWidgets('admin home', (tester) async {
    await setupShot(tester);
    final repo = ShotRepo();
    await tester.pumpWidget(
      routedApp(
        repo,
        shotUser(UserRole.admin, 'Renier Admin'),
        const AdminHomeScreen(),
        '/admin',
      ),
    );
    await shot(tester, 'admin_home');
  });

  testWidgets('rider route', (tester) async {
    await setupShot(tester, height: 1500);
    final repo = ShotRepo();
    await tester.pumpWidget(
      routedApp(
        repo,
        shotUser(UserRole.rider, 'Dino Rider'),
        const RiderRouteScreen(initialBatchId: 'batch-1'),
        '/rider/route',
      ),
    );
    await shot(tester, 'rider_route');
  });

  // Screens rendered as-is: whatever data the repo above does not stub shows
  // the screen's own empty or error state, which is worth seeing too.
  final simple = <String, (UserRole, Widget)>{
    'login': (UserRole.member, const LoginScreen()),
    'register': (UserRole.member, const RegisterScreen()),
    'member_orders': (UserRole.member, const MemberOrdersScreen()),
    'member_profile': (UserRole.member, const MemberProfileScreen()),
    'saved_addresses': (UserRole.member, const SavedAddressesScreen()),
    'notifications': (
      UserRole.member,
      const NotificationsScreen(title: 'Notifications'),
    ),
    'admin_orders': (UserRole.admin, const AdminOrdersScreen()),
    'admin_analytics': (UserRole.admin, const AdminAnalyticsScreen()),
    'admin_ai_insights': (UserRole.admin, const AdminAiInsightsScreen()),
    'admin_invite_codes': (UserRole.admin, const AdminInviteCodesScreen()),
    'admin_profile': (UserRole.admin, const AdminProfileScreen()),
    'rider_profile': (UserRole.rider, const RiderProfileScreen()),
    'rider_history': (UserRole.rider, const RiderDeliveryHistoryScreen()),
    'rider_earnings': (UserRole.rider, const RiderEarningsScreen()),
    'forgot_password': (UserRole.member, const ForgotPasswordScreen()),
    'pending_approval': (UserRole.member, const PendingApprovalScreen()),
    'notification_prefs': (
      UserRole.member,
      const NotificationPreferencesScreen(),
    ),
    'help_faqs': (UserRole.member, const HelpFaqsScreen()),
    'terms': (UserRole.member, const TermsOfServiceScreen()),
    'member_onboarding': (UserRole.member, const MemberOnboardingScreen()),
  };
  for (final entry in simple.entries) {
    testWidgets(entry.key, (tester) async {
      await setupShot(tester, height: 1100);
      final repo = ShotRepo();
      await tester.pumpWidget(
        routedApp(
          repo,
          shotUser(entry.value.$1, 'Justinn Fontanilla'),
          entry.value.$2,
          '/${entry.key}',
        ),
      );
      await shot(tester, entry.key);
    });
  }
}
