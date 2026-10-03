import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter_platform_interface/google_maps_flutter_platform_interface.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';
import 'package:renier_express/widgets/app_ui.dart';
import 'package:renier_express/screens/admin/admin_batch_detail_screen.dart';
import 'package:renier_express/screens/admin/admin_generate_batches_flow_screen.dart';
import 'package:renier_express/screens/admin/admin_create_order_screen.dart';
import 'package:renier_express/screens/member/member_onboarding_screen.dart';
import 'package:renier_express/screens/rider/delivery_pod_screen.dart';
import 'package:renier_express/screens/rider/pickup_proof_screen.dart';

import 'package:renier_express/utils/philippine_time.dart';
import 'package:renier_express/screens/auth/login_screen.dart';
import 'package:renier_express/screens/auth/register_screen.dart';
import 'package:renier_express/screens/auth/forgot_password_screen.dart';
import 'package:renier_express/screens/auth/pending_approval_screen.dart';
import 'package:renier_express/screens/auth/verify_email_screen.dart';
import 'package:renier_express/screens/auth/account_status_screen.dart';
import 'package:renier_express/screens/admin/admin_home_screen.dart';
import 'package:renier_express/screens/admin/admin_shell_screen.dart';
import 'package:renier_express/screens/admin/admin_orders_screen.dart';
import 'package:renier_express/screens/admin/admin_profile_screen.dart';
import 'package:renier_express/screens/member/member_home_screen.dart';
import 'package:renier_express/screens/member/member_shell_screen.dart';
import 'package:renier_express/screens/member/member_orders_screen.dart';
import 'package:renier_express/screens/member/member_profile_screen.dart';
import 'package:renier_express/screens/member/create_booking_screen.dart';
import 'package:renier_express/screens/member/booking_detail_screen.dart';
import 'package:renier_express/screens/rider/rider_home_screen.dart';
import 'package:renier_express/screens/rider/rider_shell_screen.dart';
import 'package:renier_express/screens/rider/rider_route_screen.dart';
import 'package:renier_express/screens/rider/rider_profile_screen.dart';
import 'package:renier_express/screens/rider/delivery_execution_screen.dart';
import 'package:renier_express/screens/rider/rider_delivery_history_screen.dart';
import 'package:renier_express/screens/rider/rider_earnings_screen.dart';
import 'package:renier_express/screens/common/notifications_screen.dart';

final _today = philippineToday().toIso8601String().split('T').first;
final _tomorrow = addPhilippineDays(
  philippineToday(),
  1,
).toIso8601String().split('T').first;

// Populated fixtures expose the rows that empty-state-only probes miss.
final _booking = BookingSummary(
  id: 'order-1',
  referenceCode: 'RE-2026-0042',
  recipientName: 'Liza Mendoza with a long recipient name',
  senderName: 'Alice Member',
  pickupDate: _today,
  deliveryDate: _tomorrow,
  status: 'out_for_delivery',
  pickupAddress: 'Salcedo Village, Makati City',
  dropoffAddress: 'Marilao, Bulacan',
  batchId: 'BATCH-001',
);
// No live coordinates: canvas marker rasterization and GPS are outside this
// layout check. Native map views are replaced, but their Flutter controls stay.
final _stop = RouteStop(
  stopId: 'stop-1',
  orderId: 'order-1',
  sequence: 1,
  type: 'DELIVERY',
  contactName: 'Liza Mendoza with a long recipient name',
  address: 'Salcedo Village, Makati City, Metro Manila',
  status: 'Pending',
  orderStatus: 'out_for_delivery',
  referenceCode: 'RE-2026-0042',
  batchId: 'BATCH-001',
  scheduledDate: _today,
  isCompleted: false,
  latitude: 0,
  longitude: 0,
  hub: 'makati',
  batchCode: 'RE-20261004-MKT-01',
);
final _detail = BookingDetail(
  id: 'order-1',
  referenceCode: 'RE-2026-0042',
  recipientName: 'Liza Mendoza with a long recipient name',
  recipientContact: '09170000001',
  pickupAddress: 'Salcedo Village, Makati City, Metro Manila',
  dropoffAddress: 'Marilao, Bulacan, Central Luzon',
  pickupDate: _today,
  deliveryDate: _tomorrow,
  status: 'out_for_delivery',
  itemDescription: 'Fragile collectible diecast cars',
  pickupLatitude: 14.55,
  pickupLongitude: 121.02,
  dropoffLatitude: 14.75,
  dropoffLongitude: 120.94,
  paymentOnDelivery: true,
  codAmount: 2500,
  deliveryFeeAmount: 100,
  totalCollectionAmount: 2600,
  history: [
    BookingHistoryEntry(
      id: 'history-1',
      toStatus: 'out_for_delivery',
      createdAt: '2026-10-04T02:00:00Z',
    ),
  ],
);

// Native map pixels are outside the layout invariant. Retain the map's
// actual parent constraints and every Flutter legend/control around it.
class _MapsPlatform extends GoogleMapsFlutterPlatform {
  @override
  Widget buildViewWithConfiguration(
    int creationId,
    PlatformViewCreatedCallback onPlatformViewCreated, {
    required MapWidgetConfiguration widgetConfiguration,
    MapConfiguration mapConfiguration = const MapConfiguration(),
    MapObjects mapObjects = const MapObjects(),
  }) => const SizedBox.expand();
}

class _Repository extends BackendRepository {
  @override
  Future<AccountProfile> me(String accessToken) async => const AccountProfile(
    id: 'user-1',
    fullName: 'Renier User with a long full name',
    email: 'long.email.address@example.test',
    contactNumber: '09170000001',
  );

  @override
  Future<BatchDetail> batchDetail(
    String accessToken,
    String batchId, {
    bool forceRefresh = false,
  }) async => BatchDetail.fromJson({
    'id': 'BATCH-001',
    'assignedHub': 'makati',
    'stopCount': 1,
    'batchDate': _today,
    'isConfirmed': true,
    'status': 'assigned',
    'assignedRiderName': 'Ramon Rider with a long name',
    'stops': [
      {
        'id': 'stop-1',
        'orderId': 'order-1',
        'type': 'delivery',
        'scheduledDate': _today,
        'address': 'Salcedo Village, Makati City, Metro Manila',
        'contactName': 'Liza Mendoza with a long recipient name',
        'referenceCode': 'RE-2026-0042',
        'currentStatus': 'out_for_delivery',
      },
    ],
  });
  @override
  Future<CapacitySummary> capacity(
    String accessToken,
    DateTime date, {
    bool forceRefresh = false,
  }) async => CapacitySummary.fromJson({
    'date': _today,
    'remainingCapacity': 50,
    'totalCapacity': 100,
    'usedCapacity': 50,
  });
  @override
  Future<BatchPreviewSummary> batchPreviewSummary(
    String accessToken,
    DateTime date, {
    bool forceRefresh = false,
  }) async => BatchPreviewSummary.fromJson({
    'date': _today,
    'stopCount': 37,
    'pickupCount': 17,
    'deliveryCount': 20,
    'orderCount': 37,
  });

  _Repository({this.hasPopulatedData = true}) : super(ApiClient());
  // Empty-state coverage must not hide populated row layout failures.
  final bool hasPopulatedData;
  @override
  Future<List<PendingMember>> pendingMembers(
    String accessToken, {
    bool forceRefresh = false,
  }) async {
    if (!hasPopulatedData) return const [];
    return [
      PendingMember.fromJson({
        'id': 'pending-1',
        'fullName': 'Pending Member with a long name',
        'email': 'pending@example.test',
      }),
    ];
  }

  @override
  Future<List<BatchSummary>> batches(
    String accessToken, {
    String? date,
    bool forceRefresh = false,
  }) async {
    if (!hasPopulatedData) return const [];
    return [
      BatchSummary.fromJson({
        'id': 'BATCH-001',
        'hub': 'Makati',
        'stopCount': 4,
        'status': 'Assigned',
        'batchDate': _today,
        'isConfirmed': true,
        'assignedRiderName': 'Ramon Rider with a long name',
      }),
    ];
  }

  @override
  Future<List<AdminMemberSummary>> adminMembers(
    String accessToken, {
    bool forceRefresh = false,
  }) async {
    if (!hasPopulatedData) return const [];
    return [
      AdminMemberSummary.fromJson({
        'id': 'member-1',
        'fullName': 'Alice Member with a long name',
        'email': 'alice.member@example.test',
        'registrationStatus': 'pending',
      }),
    ];
  }

  @override
  Future<List<AdminRiderSummary>> adminRiders(
    String accessToken, {
    bool forceRefresh = false,
  }) async {
    if (!hasPopulatedData) return const [];
    return [
      AdminRiderSummary.fromJson({
        'id': 'rider-1',
        'profileId': 'rider-1',
        'fullName': 'Ramon Rider with a long name',
        'email': 'rider@example.test',
        'coverageZone': ['makati'],
        'status': 'available',
      }),
    ];
  }

  @override
  Future<AdminDashboardSummary> adminDashboard(
    String accessToken, {
    bool forceRefresh = false,
    String? from,
    String? to,
  }) async {
    return AdminDashboardSummary.fromJson({
      'pendingBookings': 37,
      'availableRiders': 1,
      'totalOrders': 218,
    });
  }

  @override
  Future<List<NotificationItem>> notifications(
    String accessToken, {
    bool forceRefresh = false,
    int? limit,
    int? offset,
  }) async {
    if (!hasPopulatedData) return const [];
    return [
      const NotificationItem(
        id: 'notice-1',
        title: 'Your delivery is on its way to the recipient',
        body: 'A rider has started the delivery route for your booking.',
        isRead: false,
        createdAt: '2026-10-04T02:00:00Z',
      ),
    ];
  }

  @override
  Future<ResultPage<BookingSummary>> memberBookings(
    String accessToken, {
    bool forceRefresh = false,
    int? limit,
    int? offset,
    String? search,
  }) async {
    if (!hasPopulatedData) {
      return const ResultPage(
        items: [],
        total: 0,
        limit: 20,
        offset: 0,
        hasMore: false,
      );
    }
    return ResultPage(
      items: [_booking],
      total: 1,
      limit: 20,
      offset: 0,
      hasMore: false,
    );
  }

  @override
  Future<ResultPage<BookingSummary>> adminBookings(
    String accessToken, {
    bool forceRefresh = false,
    int? limit,
    int? offset,
    String? search,
  }) async {
    if (!hasPopulatedData) {
      return const ResultPage(
        items: [],
        total: 0,
        limit: 20,
        offset: 0,
        hasMore: false,
      );
    }
    return ResultPage(
      items: [_booking],
      total: 1,
      limit: 20,
      offset: 0,
      hasMore: false,
    );
  }

  @override
  Future<BookingDetail> bookingDetail(
    String accessToken,
    String bookingId, {
    bool forceRefresh = false,
  }) async {
    return _detail;
  }

  @override
  Future<DeliveryTracking?> bookingTracking(
    String accessToken,
    String bookingId,
  ) async {
    return null;
  }

  @override
  Future<List<RouteStop>> riderTodayRoute(
    String accessToken, {
    bool forceRefresh = false,
  }) async {
    if (!hasPopulatedData) return const [];
    return [_stop];
  }

  @override
  Future<RiderEarningsSummary> riderEarnings(
    String accessToken, {
    bool forceRefresh = false,
  }) async {
    return RiderEarningsSummary.fromJson({
      'today_completed': 3,
      'today_earnings_php': 150,
      'total_completed': 17,
      'total_earnings_php': 850,
    });
  }

  @override
  Future<RiderDeliveryHistory> riderDeliveries(
    String accessToken, {
    bool forceRefresh = false,
  }) async {
    return RiderDeliveryHistory.fromJson({
      'total': 1,
      'completed': 1,
      'deliveries': [
        {
          'id': 'order-1',
          'referenceCode': 'RE-2026-0042',
          'recipientName': 'Liza Mendoza with a long name',
          'dropoffAddress': 'Marilao, Bulacan',
          'status': 'delivered',
          'deliveryDate': _today,
        },
      ],
    });
  }

  @override
  Future<RiderProfileSummary> riderProfile(
    String accessToken, {
    bool forceRefresh = false,
  }) async {
    return RiderProfileSummary.fromJson({
      'id': 'rider-1',
      'profileId': 'rider-1',
      'coverageZone': ['makati', 'bulacan'],
      'vehiclePlate': 'ABC 1234',
    });
  }

  @override
  Future<BusinessSettings> businessSettings(
    String accessToken, {
    bool forceRefresh = false,
  }) async {
    return BusinessSettings.fromJson({});
  }

  @override
  Future<List<SavedAddress>> savedAddresses(
    String accessToken, {
    required bool isSender,
    bool forceRefresh = false,
  }) async {
    return const [];
  }

  @override
  Future<void> preloadMemberPrimaryData(String accessToken) async {}
  @override
  Future<void> preloadAdminPrimaryData(String accessToken) async {}
  @override
  Future<void> preloadRiderPrimaryData(String accessToken) async {}
}

class _Session extends SessionNotifier {
  _Session(super.repo, super.ref, UserRole role, RegistrationStatus status) {
    state = SessionUser(
      id: 'user-1',
      email: 'long.email.address@example.test',
      fullName: 'Renier User with a long full name',
      role: role,
      registrationStatus: status,
      isActive: true,
      accessToken: 'test-token',
      contactNumber: '09170000001',
    );
  }
}

// The harness is shared by every screen/size combination. It preserves the OS
// text scale and disposes timers/router state after each screen.
Future<void> _sweep(
  WidgetTester tester,
  Widget screen,
  UserRole role,
  RegistrationStatus status,
  double width,
  double scale, {
  bool hasPopulatedData = true,
}) async {
  tester.view.physicalSize = Size(width, 740);
  tester.view.devicePixelRatio = 1;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  final repo = _Repository(hasPopulatedData: hasPopulatedData);
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => Scaffold(body: SafeArea(child: screen)),
      ),
    ],
  );
  addTearDown(router.dispose);
  try {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          backendRepositoryProvider.overrideWithValue(repo),
          sessionProvider.overrideWith(
            (ref) => _Session(repo, ref, role, status),
          ),
        ],
        child: MaterialApp.router(
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    // Font loading uses native asynchronous work outside the fake clock. Let
    // the square test-font assets load before waiting for animations to stop.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 5),
    );
    expect(tester.takeException(), isNull);
    _expectParagraphsFit(tester);
    // Walk vertical lazy lists as well as the first viewport. Horizontal tab
    // strips intentionally scroll, so their offscreen content is not clipped.
    final scrollables = tester
        .stateList<ScrollableState>(find.byType(Scrollable))
        .where((state) => state.position.axis == Axis.vertical)
        .toList();
    for (final state in scrollables) {
      while (state.mounted &&
          state.position.pixels < state.position.maxScrollExtent) {
        state.position.jumpTo(
          (state.position.pixels + 500).clamp(
            0,
            state.position.maxScrollExtent,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        _expectParagraphsFit(tester);
      }
    }
    // PageView content (onboarding) is visited page by page too. Chip strips
    // continue to scroll horizontally and are not discrete pages.
    final pages = tester
        .stateList<ScrollableState>(
          find.descendant(
            of: find.byType(PageView),
            matching: find.byType(Scrollable),
          ),
        )
        .where((state) => state.position.axis == Axis.horizontal)
        .toList();
    for (final page in pages) {
      while (page.mounted &&
          page.position.pixels < page.position.maxScrollExtent) {
        page.position.jumpTo(
          (page.position.pixels + page.position.viewportDimension).clamp(
            0,
            page.position.maxScrollExtent,
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        _expectParagraphsFit(tester);
        final verticalPages = tester
            .stateList<ScrollableState>(find.byType(Scrollable))
            .where((state) => state.position.axis == Axis.vertical)
            .toList();
        for (final vertical in verticalPages) {
          while (vertical.mounted &&
              vertical.position.pixels < vertical.position.maxScrollExtent) {
            vertical.position.jumpTo(
              (vertical.position.pixels + 500).clamp(
                0,
                vertical.position.maxScrollExtent,
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            _expectParagraphsFit(tester);
          }
        }
      }
    }
  } finally {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  }
}

void _expectParagraphsFit(WidgetTester tester) {
  for (final element in find.byType(RichText).evaluate()) {
    final paragraph = element.renderObject! as RenderParagraph;
    // Only laid-out paragraphs can be measured; offstage dropdown choices do
    // not participate in the screen's layout.
    final isInputDecoration =
        element.findAncestorWidgetOfExactType<InputDecorator>() != null;
    final isLaidOut =
        paragraph.hasSize && paragraph.size.width > 0 && !isInputDecoration;
    final isBrandParagraph =
        paragraph.text.toPlainText() == 'Renier Express' ||
        paragraph.text.toPlainText() == 'Renier\nExpress';
    if (isLaidOut) {
      final stack = element.findAncestorRenderObjectOfType<RenderStack>();
      // Stack can silently clip positioned text without a RenderFlex error.
      // Horizontal scroll strips intentionally allow content beyond a frame.
      final shouldCheckStackWidth =
          stack != null &&
          stack.clipBehavior != Clip.none &&
          !_hasHorizontalScrollAncestor(element);
      if (shouldCheckStackWidth) {
        final bounds = MatrixUtils.transformRect(
          paragraph.getTransformTo(stack),
          paragraph.paintBounds,
        );
        expect(
          bounds.left,
          greaterThanOrEqualTo(-0.01),
          reason: paragraph.text.toPlainText(),
        );
        expect(
          bounds.right,
          lessThanOrEqualTo(stack.size.width + 0.01),
          reason: paragraph.text.toPlainText(),
        );
      }
      expect(
        paragraph.didExceedMaxLines,
        isFalse,
        reason: '${paragraph.text.toPlainText()} ${paragraph.debugCreator}',
      );
      expect(
        paragraph.size.height + (isBrandParagraph ? 0 : 0.01),
        greaterThanOrEqualTo(
          paragraph.getMinIntrinsicHeight(
            // Brand regressions use the exact intrinsic-width invariant. Other
            // paragraphs allow only floating-point rounding at a glyph boundary.
            paragraph.size.width + (isBrandParagraph ? 0 : 0.01),
          ),
        ),
        reason: '${paragraph.text.toPlainText()} ${paragraph.debugCreator}',
      );
    }
  }
}

bool _hasHorizontalScrollAncestor(Element element) {
  var hasHorizontalScroll = false;
  element.visitAncestorElements((ancestor) {
    final widget = ancestor.widget;
    final isHorizontalScroll =
        widget is Scrollable &&
        axisDirectionToAxis(widget.axisDirection) == Axis.horizontal;
    if (isHorizontalScroll) {
      hasHorizontalScroll = true;
      return false;
    }
    return true;
  });
  return hasHorizontalScroll;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final fontBytes = File('test/fixtures/Ahem.ttf').readAsBytesSync();
  final fonts = <String, dynamic>{
    for (final family in ['PlusJakartaSans', 'BeVietnamPro'])
      for (final weight in [
        'Thin',
        'ExtraLight',
        'Light',
        'Regular',
        'Medium',
        'SemiBold',
        'Bold',
        'ExtraBold',
        'Black',
      ])
        'test-fonts/$family-$weight.ttf': [
          {'asset': 'test-fonts/$family-$weight.ttf'},
        ],
  };
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    GoogleFonts.config.allowRuntimeFetching = false;
    final previousMaps = GoogleMapsFlutterPlatform.instance;
    GoogleMapsFlutterPlatform.instance = _MapsPlatform();
    addTearDown(() {
      GoogleMapsFlutterPlatform.instance = previousMaps;
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler('flutter/assets', (message) async {
          final asset = const StringCodec().decodeMessage(message)!;
          final isFontManifest = asset == 'AssetManifest.bin';
          final isTestFont = asset.startsWith('test-fonts/');
          if (isFontManifest) {
            return const StandardMessageCodec().encodeMessage(fonts);
          }
          if (isTestFont) return ByteData.sublistView(fontBytes);
          return null;
        });
  });
  final screens =
      <
        ({
          String name,
          Widget widget,
          UserRole role,
          RegistrationStatus status,
          bool hasPopulatedData,
        })
      >[
        (
          name: 'LoginScreen',
          widget: const LoginScreen(),
          role: UserRole.member,
          status: RegistrationStatus.approved,
          hasPopulatedData: true,
        ),
        (
          name: 'RegisterScreen',
          widget: const RegisterScreen(),
          role: UserRole.member,
          status: RegistrationStatus.approved,
          hasPopulatedData: true,
        ),
        (
          name: 'ForgotPasswordScreen',
          widget: const ForgotPasswordScreen(),
          role: UserRole.member,
          status: RegistrationStatus.approved,
          hasPopulatedData: true,
        ),
        (
          name: 'PendingApprovalScreen',
          widget: const PendingApprovalScreen(),
          role: UserRole.member,
          status: RegistrationStatus.pending,
          hasPopulatedData: true,
        ),
        (
          name: 'VerifyEmailScreen',
          widget: const VerifyEmailScreen(),
          role: UserRole.member,
          status: RegistrationStatus.approved,
          hasPopulatedData: true,
        ),
        (
          name: 'AccountStatusScreen rejected',
          widget: const AccountStatusScreen(mode: 'rejected'),
          role: UserRole.member,
          status: RegistrationStatus.approved,
          hasPopulatedData: true,
        ),
        (
          name: 'AccountStatusScreen suspended',
          widget: const AccountStatusScreen(mode: 'suspended'),
          role: UserRole.member,
          status: RegistrationStatus.approved,
          hasPopulatedData: true,
        ),
        (
          name: 'AdminHomeScreen',
          widget: const AdminShellScreen(
            currentLocation: '/admin',
            child: AdminHomeScreen(),
          ),
          role: UserRole.admin,
          status: RegistrationStatus.approved,
          hasPopulatedData: true,
        ),
        (
          name: 'AdminProfileScreen',
          widget: const AdminShellScreen(
            currentLocation: '/admin/profile',
            child: AdminProfileScreen(),
          ),
          role: UserRole.admin,
          status: RegistrationStatus.approved,
          hasPopulatedData: true,
        ),
        (
          name: 'AdminNotificationsScreen',
          widget: const AdminShellScreen(
            currentLocation: '/admin/notifications',
            child: NotificationsScreen(
              title: 'Notifications',
              embeddedInShell: true,
            ),
          ),
          role: UserRole.admin,
          status: RegistrationStatus.approved,
          hasPopulatedData: true,
        ),
        (
          name: 'MemberHomeScreen',
          widget: const MemberShellScreen(
            currentLocation: '/member',
            child: MemberHomeScreen(),
          ),
          role: UserRole.member,
          status: RegistrationStatus.approved,
          hasPopulatedData: true,
        ),
        (
          name: 'MemberProfileScreen',
          widget: const MemberShellScreen(
            currentLocation: '/member/profile',
            child: MemberProfileScreen(),
          ),
          role: UserRole.member,
          status: RegistrationStatus.approved,
          hasPopulatedData: true,
        ),
        (
          name: 'MemberNotificationsScreen',
          widget: const MemberShellScreen(
            currentLocation: '/member/notifications',
            child: NotificationsScreen(
              title: 'Notifications',
              embeddedInShell: true,
            ),
          ),
          role: UserRole.member,
          status: RegistrationStatus.approved,
          hasPopulatedData: true,
        ),
        (
          name: 'RiderHomeScreen',
          widget: const RiderShellScreen(
            currentLocation: '/rider',
            child: RiderHomeScreen(),
          ),
          role: UserRole.rider,
          status: RegistrationStatus.approved,
          hasPopulatedData: true,
        ),
        (
          name: 'RiderProfileScreen',
          widget: const RiderShellScreen(
            currentLocation: '/rider/profile',
            child: RiderProfileScreen(),
          ),
          role: UserRole.rider,
          status: RegistrationStatus.approved,
          hasPopulatedData: true,
        ),
        (
          name: 'RiderNotificationsScreen',
          widget: const RiderShellScreen(
            currentLocation: '/rider/notifications',
            child: NotificationsScreen(
              title: 'Notifications',
              embeddedInShell: true,
            ),
          ),
          role: UserRole.rider,
          status: RegistrationStatus.approved,
          hasPopulatedData: true,
        ),
        (
          name: 'AdminOrdersScreen batches',
          widget: const AdminShellScreen(
            currentLocation: '/admin/orders',
            child: AdminOrdersScreen(initialTab: 'batches'),
          ),
          role: UserRole.admin,
          status: RegistrationStatus.approved,
          hasPopulatedData: true,
        ),
        (
          name: 'AdminOrdersScreen members',
          widget: const AdminShellScreen(
            currentLocation: '/admin/orders',
            child: AdminOrdersScreen(initialTab: 'members'),
          ),
          role: UserRole.admin,
          status: RegistrationStatus.approved,
          hasPopulatedData: true,
        ),
        (
          name: 'AdminOrdersScreen riders',
          widget: const AdminShellScreen(
            currentLocation: '/admin/orders',
            child: AdminOrdersScreen(initialTab: 'riders'),
          ),
          role: UserRole.admin,
          status: RegistrationStatus.approved,
          hasPopulatedData: true,
        ),
        (
          name: 'AdminOrdersScreen orders',
          widget: const AdminShellScreen(
            currentLocation: '/admin/orders',
            child: AdminOrdersScreen(initialTab: 'orders'),
          ),
          role: UserRole.admin,
          status: RegistrationStatus.approved,
          hasPopulatedData: true,
        ),
        (
          name: 'MemberOrdersScreen',
          widget: const MemberShellScreen(
            currentLocation: '/member/orders',
            child: MemberOrdersScreen(),
          ),
          role: UserRole.member,
          status: RegistrationStatus.approved,
          hasPopulatedData: true,
        ),
        (
          name: 'CreateBookingScreen',
          widget: const CreateBookingScreen(),
          role: UserRole.member,
          status: RegistrationStatus.approved,
          hasPopulatedData: true,
        ),
        (
          name: 'BookingDetailScreen',
          widget: const BookingDetailScreen(bookingId: 'order-1'),
          role: UserRole.member,
          status: RegistrationStatus.approved,
          hasPopulatedData: true,
        ),
        (
          name: 'RiderRouteScreen',
          widget: const RiderRouteScreen(),
          role: UserRole.rider,
          status: RegistrationStatus.approved,
          hasPopulatedData: true,
        ),
        (
          name: 'DeliveryExecutionScreen',
          widget: DeliveryExecutionScreen(
            orderId: 'order-1',
            stopId: 'stop-1',
            routeStop: _stop,
          ),
          role: UserRole.rider,
          status: RegistrationStatus.approved,
          hasPopulatedData: true,
        ),
        (
          name: 'RiderDeliveryHistoryScreen',
          widget: const RiderDeliveryHistoryScreen(),
          role: UserRole.rider,
          status: RegistrationStatus.approved,
          hasPopulatedData: true,
        ),
        (
          name: 'RiderEarningsScreen',
          widget: const RiderEarningsScreen(),
          role: UserRole.rider,
          status: RegistrationStatus.approved,
          hasPopulatedData: true,
        ),
        (
          name: 'DashboardBrandBar',
          widget: const SingleChildScrollView(
            child: DashboardBrandBar(trailing: NotificationBellButton()),
          ),
          role: UserRole.admin,
          status: RegistrationStatus.approved,
          hasPopulatedData: true,
        ),
        (
          name: 'WordmarkLogo',
          widget: const SingleChildScrollView(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 24),
              child: WordmarkLogo(),
            ),
          ),
          role: UserRole.member,
          status: RegistrationStatus.approved,
          hasPopulatedData: true,
        ),
        (
          name: 'AdminBatchDetailScreen',
          widget: const AdminBatchDetailScreen(batchId: 'BATCH-001'),
          role: UserRole.admin,
          status: RegistrationStatus.approved,
          hasPopulatedData: true,
        ),
        (
          name: 'AdminGenerateBatchesFlowScreen',
          widget: const AdminGenerateBatchesFlowScreen(),
          role: UserRole.admin,
          status: RegistrationStatus.approved,
          hasPopulatedData: true,
        ),
        (
          name: 'AdminCreateOrderScreen',
          widget: const AdminCreateOrderScreen(),
          role: UserRole.admin,
          status: RegistrationStatus.approved,
          hasPopulatedData: true,
        ),
        (
          name: 'MemberOnboardingScreen',
          widget: const MemberOnboardingScreen(),
          role: UserRole.member,
          status: RegistrationStatus.approved,
          hasPopulatedData: true,
        ),
        (
          name: 'DeliveryPodScreen',
          widget: DeliveryPodScreen(
            orderId: 'order-1',
            stopId: 'stop-1',
            routeStop: _stop,
          ),
          role: UserRole.rider,
          status: RegistrationStatus.approved,
          hasPopulatedData: true,
        ),
        (
          name: 'PickupProofScreen',
          widget: PickupProofScreen(
            orderId: 'order-1',
            stopId: 'stop-1',
            routeStop: _stop,
          ),
          role: UserRole.rider,
          status: RegistrationStatus.approved,
          hasPopulatedData: true,
        ),
        (
          name: 'PendingMemberShellScreen',
          widget: const MemberShellScreen(
            currentLocation: '/member',
            child: PendingApprovalScreen(embeddedInShell: true),
          ),
          role: UserRole.member,
          status: RegistrationStatus.pending,
          hasPopulatedData: true,
        ),
      ];
  // The home, order, route and notification roots also render distinct empty
  // states. Visit those explicitly instead of depending on one fixture shape.
  final emptyStateNames = {
    'AdminHomeScreen',
    'MemberHomeScreen',
    'RiderHomeScreen',
    'MemberOrdersScreen',
    'RiderRouteScreen',
    'AdminNotificationsScreen',
    'MemberNotificationsScreen',
    'RiderNotificationsScreen',
    'AdminOrdersScreen batches',
    'AdminOrdersScreen members',
    'AdminOrdersScreen riders',
    'AdminOrdersScreen orders',
  };
  screens.addAll([
    for (final screen in screens)
      if (emptyStateNames.contains(screen.name))
        (
          name: '${screen.name} empty',
          widget: screen.widget,
          role: screen.role,
          status: screen.status,
          hasPopulatedData: false,
        ),
  ]);
  for (final screen in screens) {
    for (final width in [320.0, 360.0]) {
      for (final scale in [1.0, 1.3, 2.0]) {
        testWidgets('${screen.name} fits at ${width.toInt()}dp x$scale', (
          tester,
        ) async {
          await _sweep(
            tester,
            screen.widget,
            screen.role,
            screen.status,
            width,
            scale,
            hasPopulatedData: screen.hasPopulatedData,
          );
        });
      }
    }
  }
}
