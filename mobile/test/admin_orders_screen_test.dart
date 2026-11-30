import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:go_router/go_router.dart';

import 'package:renier_express/config/app_theme.dart';
import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/screens/admin/admin_coverage_screen.dart';
import 'package:renier_express/screens/admin/admin_orders_screen.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/utils/api_exception.dart';
import 'package:renier_express/services/backend_repository.dart';
import 'fixtures/coverage_fixture.dart';
import 'support/form_test_fonts.dart';
import 'support/text_fit.dart';
import 'support/touch_target.dart';

class _StubRepository extends BackendRepository {
  _StubRepository({
    this.stubOrders = const [],
    this.stubMembers = const [],
    this.stubRiders = const [],
    this.stubBatches = const [],
    this.stubOrdersTotal,
    this.stubOrdersHasMore = false,
  }) : super(ApiClient());

  final List<BookingSummary> stubOrders;
  final List<AdminMemberSummary> stubMembers;
  final List<AdminRiderSummary> stubRiders;
  final List<BatchSummary> stubBatches;

  /// How many orders match on the server, which is larger than the page when
  /// [stubOrdersHasMore] is set — the shape that produced "218 orders" above
  /// "No orders found".
  final int? stubOrdersTotal;
  final bool stubOrdersHasMore;

  Map<String, dynamic>? createdRiderData;
  Map<String, String>? updatedRiderData;
  String? resetRiderId;
  String? reactivatedRiderId;
  String? suspendedRiderId;
  String? createError;
  bool failBookings = false;

  @override
  Future<Map<String, dynamic>> createRider(
    String accessToken, {
    required String fullName,
    required String contactNumber,
    required String email,
    required List<String> coverageZone,
    String? vehiclePlate,
  }) async {
    if (createError != null) throw ApiException(createError!);
    createdRiderData = {
      'id': 'new-rider',
      'fullName': fullName,
      'contactNumber': contactNumber,
      'email': email,
      'coverageZone': coverageZone,
      'vehiclePlate': vehiclePlate,
      'isActive': true,
    };
    stubRiders.add(AdminRiderSummary.fromJson(createdRiderData!));
    return {...createdRiderData!, 'temporaryPassword': 'Temporary123!'};
  }

  @override
  Future<void> updateRider(
    String accessToken,
    String riderId, {
    String? fullName,
    String? contactNumber,
    String? vehiclePlate,
    List<String>? coverageZone,
  }) async {
    updatedRiderData = {
      'id': riderId,
      'fullName': fullName!,
      'contactNumber': contactNumber!,
      'vehiclePlate': vehiclePlate!,
    };
  }

  @override
  Future<String> resetRiderPassword(String accessToken, String riderId) async {
    resetRiderId = riderId;
    return 'ResetPassword123!';
  }

  @override
  Future<void> reactivateRider(String accessToken, String riderId) async {
    reactivatedRiderId = riderId;
  }

  @override
  Future<void> suspendRider(
    String accessToken,
    String riderId, {
    bool acknowledgeCoverageGap = false,
  }) async {
    suspendAcknowledgements.add(acknowledgeCoverageGap);
    if (suspendGapMessage != null && !acknowledgeCoverageGap) {
      throw ApiException(suspendGapMessage!, statusCode: 409);
    }
    suspendedRiderId = riderId;
  }

  final List<bool> adminBookingsForceRefresh = [];
  final List<({String memberId, String reason})> rejections = [];

  @override
  Future<String?> getMemberDcphPhotoUrl(
    String accessToken,
    String memberId,
  ) async {
    return null;
  }

  @override
  Future<void> rejectMember(
    String accessToken,
    String memberId, {
    required String rejectionReason,
  }) async {
    rejections.add((memberId: memberId, reason: rejectionReason));
  }

  final List<bool> adminMembersForceRefresh = [];
  final List<bool> adminRidersForceRefresh = [];
  final List<bool> suspendAcknowledgements = [];
  String? suspendGapMessage;
  final List<({String? date, bool forceRefresh})> batchRequests = [];

  @override
  Future<ResultPage<BookingSummary>> adminBookings(
    String accessToken, {
    bool forceRefresh = false,
    int? limit,
    int? offset,
    String? search,
  }) async {
    if (failBookings) throw ApiException('Bookings unavailable');
    adminBookingsForceRefresh.add(forceRefresh);
    return ResultPage(
      items: stubOrders,
      total: stubOrdersTotal ?? stubOrders.length,
      limit: limit ?? stubOrders.length,
      offset: offset ?? 0,
      hasMore: stubOrdersHasMore,
    );
  }

  @override
  Future<List<AdminMemberSummary>> adminMembers(
    String accessToken, {
    bool forceRefresh = false,
  }) async {
    adminMembersForceRefresh.add(forceRefresh);
    return stubMembers;
  }

  @override
  Future<CoverageReport> adminCoverage(
    String accessToken, {
    bool forceRefresh = false,
  }) async => coverageFixture();

  @override
  Future<List<AdminRiderSummary>> adminRiders(
    String accessToken, {
    bool forceRefresh = false,
  }) async {
    adminRidersForceRefresh.add(forceRefresh);
    return stubRiders;
  }

  @override
  Future<List<BatchSummary>> batches(
    String accessToken, {
    String? date,
    bool forceRefresh = false,
  }) async {
    batchRequests.add((date: date, forceRefresh: forceRefresh));
    return stubBatches;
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

String _isoDate(int offsetDays) {
  return DateTime.now().add(Duration(days: offsetDays)).toIso8601String();
}

_StubRepository _demoRepository({
  int? ordersTotal,
  bool ordersHasMore = false,
}) {
  return _StubRepository(
    stubOrdersTotal: ordersTotal,
    stubOrdersHasMore: ordersHasMore,
    stubOrders: [
      BookingSummary(
        id: 'order-1',
        referenceCode: 'RE-2026-001',
        recipientName: 'Jordan Cruz',
        senderName: 'Alice Member',
        pickupDate: _isoDate(0),
        deliveryDate: _isoDate(0),
        status: 'pending_pickup',
        pickupAddress: 'Salcedo Village, Makati',
        dropoffAddress: 'Marilao, Bulacan',
        batchId: 'BATCH-002',
        assignedHub: 'makati',
      ),
      BookingSummary(
        id: 'order-2',
        referenceCode: 'RE-2026-002',
        recipientName: 'Pat Reyes',
        senderName: 'Pending Member',
        pickupDate: _isoDate(0),
        deliveryDate: _isoDate(0),
        status: 'delivered',
        pickupAddress: 'Rockwell Center, Makati',
        dropoffAddress: 'Bocaue, Bulacan',
        batchId: 'BATCH-001',
        assignedHub: 'makati',
      ),
    ],
    stubMembers: [
      AdminMemberSummary(
        id: 'member-1',
        fullName: 'Alice Member',
        email: 'alice@renierexpress.local',
        contactNumber: '09170000001',
        registrationStatus: 'approved',
        isActive: true,
        bookingCount: 3,
        createdAt: _isoDate(-14),
        lastBookingAt: _isoDate(-1),
      ),
      AdminMemberSummary(
        id: 'member-2',
        fullName: 'Pending Member',
        email: 'pending@renierexpress.local',
        contactNumber: '09170000002',
        registrationStatus: 'pending',
        isActive: true,
        bookingCount: 0,
        createdAt: _isoDate(-2),
        dcphIdPhotoPath: 'member-2/dcph-id.jpg',
        verificationMethod: 'dcph_id',
      ),
    ],
    stubRiders: [
      AdminRiderSummary(
        id: 'rider-1',
        profileId: 'profile-1',
        fullName: 'Ramon Rider',
        email: 'ramon@renierexpress.local',
        contactNumber: '09180000001',
        coverageZone: const ['Makati'],
        isAvailable: true,
        status: 'available',
        currentBatchStopCount: 0,
        remainingStops: 0,
        completedToday: 2,
      ),
      AdminRiderSummary(
        id: 'rider-2',
        profileId: 'profile-2',
        fullName: 'Olive On Route',
        email: 'olive@renierexpress.local',
        contactNumber: '09180000002',
        coverageZone: const ['Bulacan'],
        isAvailable: false,
        status: 'on_route',
        currentBatchStopCount: 4,
        remainingStops: 2,
        completedToday: 1,
        currentBatchId: 'BATCH-002',
      ),
    ],
    stubBatches: [
      BatchSummary(
        id: 'BATCH-001',
        hub: 'Makati',
        stopCount: 2,
        status: 'Draft',
        batchDate: _isoDate(0),
        isConfirmed: false,
        isRouteOptimized: false,
      ),
      BatchSummary(
        id: 'BATCH-002',
        hub: 'Bulacan',
        stopCount: 4,
        status: 'Assigned',
        batchDate: _isoDate(0),
        isConfirmed: true,
        isRouteOptimized: false,
        assignedRiderId: 'rider-2',
        assignedRiderName: 'Olive On Route',
      ),
    ],
  );
}

GoRouter _router({
  String initialLocation = '/admin/orders?tab=members',
  ValueChanged<String>? onOrderVisit,
}) {
  return GoRouter(
    initialLocation: initialLocation,
    routes: [
      GoRoute(
        path: '/admin/coverage',
        builder: (context, state) => const AdminCoverageScreen(),
      ),
      GoRoute(
        path: '/admin/orders',
        builder: (context, state) => AdminOrdersScreen(
          initialTab: state.uri.queryParameters['tab'] ?? 'batches',
        ),
      ),
      GoRoute(
        path: '/admin/bookings/:id',
        builder: (context, state) {
          onOrderVisit?.call(state.pathParameters['id']!);
          return const SizedBox();
        },
      ),
      GoRoute(path: '/admin', builder: (context, state) => const SizedBox()),
    ],
  );
}

/// One pending member and nothing else, so the badge under test is the only
/// one on the Members tab.
_StubRepository _pendingMemberRepository({
  String? dcphIdPhotoPath,
  String? verificationMethod,
}) {
  return _StubRepository(
    stubMembers: [
      AdminMemberSummary(
        id: 'member-9',
        fullName: 'Victor Pascual',
        email: 'victor@renierexpress.local',
        contactNumber: '09170000009',
        registrationStatus: 'pending',
        isActive: true,
        bookingCount: 0,
        createdAt: _isoDate(-1),
        dcphIdPhotoPath: dcphIdPhotoPath,
        verificationMethod: verificationMethod,
      ),
    ],
  );
}

const _photoSubmittedBadge = 'Diecast Philippines (DCPH) ID photo submitted';

Widget _wrap(
  _StubRepository repo, {
  String initialLocation = '/admin/orders?tab=members',
  ValueChanged<String>? onOrderVisit,
  ThemeData? theme,
}) {
  return ProviderScope(
    overrides: [
      backendRepositoryProvider.overrideWithValue(repo),
      sessionProvider.overrideWith(
        (ref) => _FakeSessionNotifier(_fakeAdmin(), repo, ref),
      ),
    ],
    child: MaterialApp.router(
      theme: theme,
      routerConfig: _router(
        initialLocation: initialLocation,
        onOrderVisit: onOrderVisit,
      ),
    ),
  );
}

String _orderCountLabel(WidgetTester tester) {
  return tester
      .widget<Text>(find.byKey(const ValueKey('admin.manage.orders.count')))
      .data!;
}

Future<void> _usePhoneViewport(WidgetTester tester) async {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

void main() {
  // The batch card's Assign/Reassign button set its own 44dp minimum, below
  // both the theme's 52 and Material's 48dp touch target. Measured with the
  // real theme and Geist, because the test font and the default theme give
  // different metrics from a phone.
  group('batch card rider button', () {
    // settleWithFonts runs real async, which lets the fake session's restore
    // reach the secure-storage plugin; the other tests never get that far.
    setUp(() {
      FlutterSecureStorage.setMockInitialValues({});
      SharedPreferences.setMockInitialValues({});
    });

    Future<void> pumpBatches(WidgetTester tester) async {
      await tester.runAsync(installFormTestFonts);
      await _usePhoneViewport(tester);
      await tester.pumpWidget(
        _wrap(
          _demoRepository(),
          initialLocation: '/admin/orders?tab=batches',
          theme: buildAppTheme(),
        ),
      );
      await settleWithFonts(tester);
    }

    testWidgets('Assign Rider and Reassign Rider are at least 48dp high', (
      tester,
    ) async {
      await pumpBatches(tester);

      expect(find.text('Assign Rider'), findsOneWidget);
      expect(find.text('Reassign Rider'), findsOneWidget);
      expectTouchSizedButton(
        tester,
        find.byKey(TestKeys.adminBatchAssign('BATCH-001')),
        'Assign Rider',
      );
      expectTouchSizedButton(
        tester,
        find.byKey(TestKeys.adminBatchAssign('BATCH-002')),
        'Reassign Rider',
      );
    });

    // A golden of a finder captures its nearest RepaintBoundary, which here
    // is the whole batches list: both cards, Assign and Reassign.
    testWidgets('batch cards match the golden', (tester) async {
      await pumpBatches(tester);

      await expectLater(
        find.byKey(TestKeys.adminBatchCard('BATCH-001')),
        matchesGoldenFile('goldens/admin_batches_rider_buttons.png'),
      );
    });
  });

  testWidgets('full reference fits a 360dp order card with a long status', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repo = _StubRepository(stubOrders: [
      BookingSummary(
        id: 'narrow-order',
        referenceCode: 'RE-20261107-0001',
        recipientName: 'Jordan Cruz',
        pickupDate: _isoDate(0),
        deliveryDate: _isoDate(0),
        status: 'returned_to_sender',
        pickupAddress: 'Salcedo Village, Makati',
        dropoffAddress: 'Marilao, Bulacan',
      ),
    ]);
    await tester.pumpWidget(_wrap(repo, initialLocation: '/admin/orders?tab=orders'));
    await tester.pumpAndSettle();
    final card = find.byKey(TestKeys.adminOrderCard('narrow-order'));
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    final code = find.descendant(of: card, matching: find.text('RE-20261107-0001'));
    expect(code, findsOneWidget);
    expect(find.descendant(of: card, matching: find.text('Returned to sender')), findsOneWidget);
    final paragraph = tester.renderObject<RenderParagraph>(code);
    // The transform includes the FittedBox scale, unlike the Text's layout size.
    final bounds = MatrixUtils.transformRect(
      paragraph.getTransformTo(null),
      Offset.zero & tester.getSize(code),
    );
    final cardBounds = tester.getRect(card);
    expect(paragraph.didExceedMaxLines, isFalse);
    expect(bounds.width.isFinite, isTrue);
    expect(bounds.width, greaterThan(100));
    expect(cardBounds.inflate(0.01).contains(bounds.topLeft), isTrue);
    expect(cardBounds.inflate(0.01).contains(bounds.bottomRight), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('copying an order reference keeps the list open', (tester) async {
    String? copied;
    final orderVisits = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await tester.pumpWidget(_wrap(
      _demoRepository(),
      initialLocation: '/admin/orders?tab=orders',
      onOrderVisit: orderVisits.add,
    ));
    await tester.pumpAndSettle();
    final copy = find.byKey(TestKeys.adminOrderReferenceCopy('order-1'));
    await tester.ensureVisible(copy);
    await tester.tap(copy);
    await tester.pumpAndSettle();
    expect(find.byType(AdminOrdersScreen), findsOneWidget);
    expect(find.text('Reference copied'), findsOneWidget);
    expect(copied, 'RE-2026-001');
    expect(orderVisits, isEmpty);
  });

  group('AdminOrdersScreen', () {
    testWidgets('empty bookings explain filters and creating a booking', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(_StubRepository(), initialLocation: '/admin/orders?tab=orders'),
      );
      await tester.pumpAndSettle();
      expect(find.text('No bookings yet.'), findsOneWidget);
      expect(find.text('Create a delivery booking from Home.'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();
      expect(find.text('No bookings yet.'), findsOneWidget);
      expect(find.text('Create a delivery booking from Home.'), findsOneWidget);
    });

    testWidgets('filtered bookings explain how to find matches', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(_demoRepository(), initialLocation: '/admin/orders?tab=orders'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('All Status').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelled').last);
      await tester.pumpAndSettle();
      expect(find.text('No bookings match'), findsOneWidget);
      expect(
        find.text('Try a different search or clear the filters.'),
        findsOneWidget,
      );
    });

    testWidgets('booking load failure offers the existing refresh', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          _StubRepository()..failBookings = true,
          initialLocation: '/admin/orders?tab=orders',
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text("We couldn't load bookings. Try again."),
        findsOneWidget,
      );
      expect(find.text('No bookings yet.'), findsNothing);
      expect(find.text('No bookings match'), findsNothing);
      expect(find.byIcon(Icons.refresh_rounded), findsOneWidget);
    });

    testWidgets('Riders tab shows Add Rider and suspended actions', (
      tester,
    ) async {
      final repo = _StubRepository(
        stubRiders: [
          AdminRiderSummary.fromJson({
            'id': 'suspended-rider',
            'fullName': 'Suspended Rider',
            'isActive': false,
          }),
        ],
      );
      await tester.pumpWidget(
        _wrap(repo, initialLocation: '/admin/orders?tab=riders'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Add Rider'), findsOneWidget);
      expect(find.text('Suspended'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('rider-menu-suspended-rider')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Reactivate'), findsOneWidget);
    });

    testWidgets('creates a rider and displays its password once', (
      tester,
    ) async {
      final repo = _StubRepository(stubRiders: []);
      await tester.pumpWidget(
        _wrap(repo, initialLocation: '/admin/orders?tab=riders'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add Rider'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('rider-fullName')),
        'New Rider',
      );
      await tester.enterText(
        find.byKey(const ValueKey('rider-contactNumber')),
        '+639171234567',
      );
      await tester.enterText(
        find.byKey(const ValueKey('rider-email')),
        'new.rider@example.test',
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Laguna'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Laguna'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create Rider'));
      await tester.pumpAndSettle();
      expect(repo.createdRiderData?['fullName'], 'New Rider');
      expect(repo.createdRiderData?['coverageZone'], ['Laguna']);
      expect(find.text('Temporary password'), findsOneWidget);
      expect(find.text('Temporary123!'), findsOneWidget);
      expect(find.text('Copy password'), findsOneWidget);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('New Rider'), findsOneWidget);
      expect(find.text('Temporary123!'), findsNothing);
    });

    testWidgets('edit and reset actions call rider-scoped repository methods', (
      tester,
    ) async {
      final repo = _demoRepository();
      await tester.pumpWidget(
        _wrap(repo, initialLocation: '/admin/orders?tab=riders'),
      );
      await tester.pumpAndSettle();
      final id = repo.stubRiders.first.id;
      await tester.tap(find.byKey(ValueKey('rider-menu-$id')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('rider-email')), findsNothing);
      await tester.enterText(
        find.byKey(const ValueKey('rider-fullName')),
        'Edited Rider',
      );
      await tester.enterText(
        find.byKey(const ValueKey('rider-vehiclePlate')),
        'XYZ 999',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(repo.updatedRiderData?['id'], id);
      expect(repo.updatedRiderData?['fullName'], 'Edited Rider');
      expect(repo.updatedRiderData?['vehiclePlate'], 'XYZ 999');
      await tester.tap(find.byKey(ValueKey('rider-menu-$id')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reset password'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reset password'));
      await tester.pumpAndSettle();
      expect(repo.resetRiderId, id);
      expect(find.text('ResetPassword123!'), findsOneWidget);
    });

    testWidgets('reactivation requires confirmation', (tester) async {
      final repo = _StubRepository(
        stubRiders: [
          AdminRiderSummary.fromJson({
            'id': 'suspended',
            'fullName': 'Suspended Rider',
            'isActive': false,
          }),
        ],
      );
      await tester.pumpWidget(
        _wrap(repo, initialLocation: '/admin/orders?tab=riders'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('rider-menu-suspended')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Reactivate'));
      await tester.pumpAndSettle();
      expect(repo.reactivatedRiderId, isNull);
      await tester.tap(find.text('Reactivate'));
      await tester.pumpAndSettle();
      expect(repo.reactivatedRiderId, 'suspended');
    });

    testWidgets('Riders tab suspends an active rider', (tester) async {
      final repo = _StubRepository(
        stubRiders: [
          AdminRiderSummary.fromJson({
            'id': 'active-rider',
            'profileId': 'active-rider-profile',
            'fullName': 'Active Rider',
            'isActive': true,
          }),
        ],
      );
      await tester.pumpWidget(
        _wrap(repo, initialLocation: '/admin/orders?tab=riders'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('rider-menu-active-rider')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Suspend'));
      await tester.pumpAndSettle();
      expect(repo.suspendedRiderId, isNull);
      await tester.tap(find.text('Suspend'));
      await tester.pumpAndSettle();
      // The backend route takes rider_profiles.id, not the profile id.
      expect(repo.suspendedRiderId, 'active-rider');
      expect(repo.reactivatedRiderId, isNull);
    });

    testWidgets('suspending the last rider in an area asks first', (
      tester,
    ) async {
      final repo = _StubRepository(
        stubRiders: [
          AdminRiderSummary.fromJson({
            'id': 'active-rider',
            'profileId': 'active-rider-profile',
            'fullName': 'Active Rider',
            'isActive': true,
          }),
        ],
      )..suspendGapMessage = 'Laguna will have no rider if you suspend this rider.';
      await tester.pumpWidget(
        _wrap(repo, initialLocation: '/admin/orders?tab=riders'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('rider-menu-active-rider')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Suspend'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Suspend'));
      await tester.pumpAndSettle();

      expect(find.text('Leave an area without a rider?'), findsOneWidget);
      expect(repo.suspendAcknowledgements, [false]);
      expect(repo.suspendedRiderId, isNull);

      await tester.tap(find.text('Suspend anyway'));
      await tester.pumpAndSettle();
      expect(repo.suspendAcknowledgements, [false, true]);
      expect(repo.suspendedRiderId, 'active-rider');
    });

    testWidgets('declining the coverage warning leaves the rider active', (
      tester,
    ) async {
      final repo = _StubRepository(
        stubRiders: [
          AdminRiderSummary.fromJson({
            'id': 'active-rider',
            'profileId': 'active-rider-profile',
            'fullName': 'Active Rider',
            'isActive': true,
          }),
        ],
      )..suspendGapMessage = 'Laguna will have no rider if you suspend this rider.';
      await tester.pumpWidget(
        _wrap(repo, initialLocation: '/admin/orders?tab=riders'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('rider-menu-active-rider')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Suspend'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Suspend'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(repo.suspendAcknowledgements, [false]);
      expect(repo.suspendedRiderId, isNull);
    });

    testWidgets('Riders tab flags a gap and opens the coverage check', (
      tester,
    ) async {
      await _usePhoneViewport(tester);
      await tester.pumpWidget(
        _wrap(_StubRepository(), initialLocation: '/admin/orders?tab=riders'),
      );
      await tester.pumpAndSettle();
      expect(find.text('1 coverage area has no rider'), findsOneWidget);
      expect(find.text('Pampanga'), findsOneWidget);

      await tester.tap(find.byKey(TestKeys.adminRidersCoverageCheck));
      await tester.pumpAndSettle();

      expect(find.byType(AdminCoverageScreen), findsOneWidget);
      expect(find.text('1 area has no rider'), findsOneWidget);
      expect(find.text('No rider'), findsOneWidget);
      expect(find.text('1 of 1 online'), findsOneWidget);
      expect(find.text('1 of 2 online'), findsOneWidget);
      expect(find.text('Ramon Rider, Second Rider'), findsOneWidget);
    });

    testWidgets(
      'form validates fields and preserves the server error message',
      (tester) async {
        final repo = _StubRepository(stubRiders: [])
          ..createError = 'Email is already registered';
        await tester.pumpWidget(
          _wrap(repo, initialLocation: '/admin/orders?tab=riders'),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Add Rider'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Create Rider'));
        await tester.pumpAndSettle();
        expect(repo.createdRiderData, isNull);
        expect(find.text('Choose at least one coverage area'), findsOneWidget);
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
          'new@example.test',
        );
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Laguna'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Laguna'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Create Rider'));
        await tester.pumpAndSettle();
        expect(find.text('Email is already registered'), findsOneWidget);
        expect(find.text('Temporary password'), findsNothing);
      },
    );

    testWidgets('rider cards fit a phone viewport with the action menu', (
      tester,
    ) async {
      await _usePhoneViewport(tester);
      await tester.pumpWidget(
        _wrap(_demoRepository(), initialLocation: '/admin/orders?tab=riders'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Add Rider'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('AdminOrdersScreen keeps assignment heading without narration', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(_demoRepository(), initialLocation: '/admin/orders?tab=batches'),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Assign Rider').first);
      await tester.tap(find.text('Assign Rider').first);
      await tester.pumpAndSettle();
      final heading = find.textContaining('Assign rider to ');
      expect(heading, findsOneWidget);
      final sheetColumn = find
          .ancestor(of: heading, matching: find.byType(Column))
          .first;
      // Rider rows carry data, while the sheet needs only its assignment heading.
      expect(
        tester.widget<Column>(sheetColumn).children.whereType<Text>().length,
        1,
      );
    });

    testWidgets('loads admin datasets on first open from the cached path', (
      tester,
    ) async {
      final repo = _demoRepository();

      await tester.pumpWidget(_wrap(repo));
      await tester.pumpAndSettle();

      expect(repo.adminBookingsForceRefresh, [false]);
      expect(repo.adminMembersForceRefresh, [false]);
      expect(repo.adminRidersForceRefresh, [false]);
      expect(repo.batchRequests.length, 1);
      expect(repo.batchRequests.single.forceRefresh, isFalse);
      expect(repo.batchRequests.single.date, isNotEmpty);
      expect(find.text('Alice Member'), findsOneWidget);
      expect(find.text('Pending Member'), findsOneWidget);
      expect(
        find.text('Diecast Philippines (DCPH) ID photo submitted'),
        findsOneWidget,
      );
    });

    testWidgets('keeps search text scoped to each manage tab', (tester) async {
      final repo = _demoRepository();

      await tester.pumpWidget(_wrap(repo));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('admin-manage-search-members')),
        'Alice',
      );
      await tester.pumpAndSettle();

      expect(find.text('Alice Member'), findsOneWidget);
      expect(find.text('Pending Member'), findsNothing);

      await tester.tap(find.byKey(const ValueKey('admin.manage.tab.riders')));
      await tester.pumpAndSettle();

      expect(find.text('Ramon Rider'), findsOneWidget);
      expect(find.text('Olive On Route'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('admin.manage.tab.orders')));
      await tester.pumpAndSettle();

      expect(find.text('RE-2026-001'), findsOneWidget);
      expect(find.text('Manage bookings'), findsOneWidget);
      expect(find.text('Bookings'), findsOneWidget);
      expect(find.text('RE-2026-002'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('admin.manage.tab.members')));
      await tester.pumpAndSettle();

      final searchField = tester.widget<TextFormField>(
        find.byKey(const ValueKey('admin-manage-search-members')),
      );
      expect(searchField.controller?.text, 'Alice');
      expect(find.text('Alice Member'), findsOneWidget);
      expect(find.text('Pending Member'), findsNothing);
    });

    // The hub dropdown was replaced by a date filter; status is the only
    // dropdown left on the batches tab.
    testWidgets('filters batches by status label', (tester) async {
      final repo = _demoRepository();

      await tester.pumpWidget(
        _wrap(repo, initialLocation: '/admin/orders?tab=batches'),
      );
      await tester.pumpAndSettle();

      expect(find.text('BATCH-001'), findsOneWidget);
      expect(find.text('BATCH-002'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('batch-status-all')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Assigned').last);
      await tester.pumpAndSettle();

      expect(find.text('BATCH-001'), findsNothing);
      expect(find.text('BATCH-002'), findsOneWidget);
    });

    // The list renders the locally filtered rows but used to label them with
    // the server's unfiltered total, so a filter that matched nothing printed
    // "218 orders" directly above "No orders found".
    testWidgets('counts the filtered orders, not the server total', (
      tester,
    ) async {
      final repo = _demoRepository(ordersTotal: 25, ordersHasMore: true);

      await tester.pumpWidget(
        _wrap(repo, initialLocation: '/admin/orders?tab=orders'),
      );
      await tester.pumpAndSettle();

      // Clear the date chip so only the status dropdown narrows the page.
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();

      // Nothing is filtered locally, so the server total is the real answer -
      // said alongside how much of it is on screen.
      expect(_orderCountLabel(tester), 'Showing 2 of 25 bookings');

      await tester.tap(find.byKey(const ValueKey('order-status-filter-all')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancelled').last);
      await tester.pumpAndSettle();

      expect(find.text('No bookings match'), findsOneWidget);
      expect(
        find.text(
          'None of the 2 bookings loaded so far match this filter. Try a different search or clear the filters. Load more to keep looking.',
        ),
        findsOneWidget,
      );
      expect(find.text('25 bookings'), findsNothing);
      expect(
        _orderCountLabel(tester),
        '0 of the first 2 bookings match this filter (25 in total)',
      );
      // The page can be filtered empty while later pages still hold matches.
      expect(find.textContaining('Load More'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('order-status-filter-cancelled')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delivered').last);
      await tester.pumpAndSettle();

      expect(
        _orderCountLabel(tester),
        '1 of the first 2 bookings match this filter (25 in total)',
      );
      expect(find.text('RE-2026-002'), findsOneWidget);
    });

    testWidgets('review now switches the member filter to pending', (
      tester,
    ) async {
      final repo = _demoRepository();

      await tester.pumpWidget(_wrap(repo));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Review Now'));
      await tester.pumpAndSettle();

      expect(find.text('Alice Member'), findsNothing);
      expect(find.text('Pending Member'), findsOneWidget);

      final dropdown = tester.widget<DropdownButtonFormField<String>>(
        find.byKey(const ValueKey('member-filter-pending')),
      );
      expect(dropdown.initialValue, 'pending');
    });

    testWidgets('renders populated manage tabs on a phone-width viewport', (
      tester,
    ) async {
      final repo = _demoRepository();

      await _usePhoneViewport(tester);
      await tester.pumpWidget(
        _wrap(repo, initialLocation: '/admin/orders?tab=batches'),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('admin-manage-search-batches')),
        findsOneWidget,
      );
      expect(find.text('BATCH-001'), findsOneWidget);
      expect(find.text('BATCH-002'), findsOneWidget);

      await tester.tap(find.byKey(TestKeys.adminManageMembersTab));
      await tester.pumpAndSettle();
      expect(find.text('Pending Member'), findsOneWidget);
      expect(find.text('Alice Member'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('admin.manage.tab.orders')));
      await tester.pumpAndSettle();
      expect(find.text('RE-2026-001'), findsOneWidget);
      expect(find.text('Delivered'), findsOneWidget);
      expect(find.text('BATCH-002'), findsOneWidget);

      // This is the point of the test: a batch card used to overflow its row
      // by 92px at this width. Assert it explicitly so a regression reads as a
      // layout failure rather than a mystery finder miss.
      expect(tester.takeException(), isNull);
    });

    testWidgets('rejecting a registration requires a reason', (tester) async {
      final repo = _demoRepository();

      await tester.pumpWidget(_wrap(repo));
      await tester.pumpAndSettle();

      final review = find.byKey(TestKeys.adminPendingApprove('member-2'));
      await tester.ensureVisible(review);
      await tester.pumpAndSettle();
      await tester.tap(review);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Reject Registration'));
      await tester.tap(find.text('Reject Registration'));
      await tester.pumpAndSettle();

      FilledButton confirm() => tester.widget<FilledButton>(
        find.byKey(TestKeys.adminConfirmRejection),
      );

      expect(confirm().onPressed, isNull);

      await tester.tap(find.text('Other reason…'));
      await tester.pumpAndSettle();
      expect(confirm().onPressed, isNull);

      final field = find.byKey(TestKeys.adminRejectionReasonField);
      await tester.enterText(field, '   ');
      await tester.pumpAndSettle();
      expect(
        find.text('Give the reason for rejecting this registration'),
        findsOneWidget,
      );
      expect(confirm().onPressed, isNull);

      await tester.enterText(field, '  Selfie does not match the ID  ');
      await tester.pumpAndSettle();
      expect(
        find.text('Give the reason for rejecting this registration'),
        findsNothing,
      );
      expect(confirm().onPressed, isNotNull);

      await tester.ensureVisible(find.byKey(TestKeys.adminConfirmRejection));
      await tester.tap(find.byKey(TestKeys.adminConfirmRejection));
      await tester.pumpAndSettle();

      expect(repo.rejections, [
        (memberId: 'member-2', reason: 'Selfie does not match the ID'),
      ]);
    });
  });
  group('pending member verification badge', () {
    testWidgets('pending card without a photo says No ID photo submitted', (
      tester,
    ) async {
      // Invariant: the badge never claims a photo that does not exist.
      await tester.pumpWidget(
        _wrap(_pendingMemberRepository(verificationMethod: 'unknown')),
      );
      await tester.pumpAndSettle();

      expect(find.text('Victor Pascual'), findsOneWidget);
      expect(find.text('No ID photo submitted'), findsOneWidget);
      expect(find.text(_photoSubmittedBadge), findsNothing);
    });

    testWidgets('pending card with an empty photo path has no photo', (
      tester,
    ) async {
      // Same rule as the review screen: an empty path is not a photo.
      await tester.pumpWidget(
        _wrap(_pendingMemberRepository(dcphIdPhotoPath: '')),
      );
      await tester.pumpAndSettle();

      expect(find.text('No ID photo submitted'), findsOneWidget);
      expect(find.text(_photoSubmittedBadge), findsNothing);
    });

    testWidgets('pending card that joined by invite says so', (tester) async {
      // Invariant: invite members are not described as missing a photo.
      await tester.pumpWidget(
        _wrap(_pendingMemberRepository(verificationMethod: 'invite_code')),
      );
      await tester.pumpAndSettle();

      expect(find.text('Joined with an invite code'), findsOneWidget);
      expect(find.text('No ID photo submitted'), findsNothing);
      expect(find.text(_photoSubmittedBadge), findsNothing);
    });

    testWidgets('pending card with a photo keeps the submitted badge', (
      tester,
    ) async {
      // Invariant: the true case is unchanged.
      await tester.pumpWidget(
        _wrap(
          _pendingMemberRepository(
            dcphIdPhotoPath: 'member-9/dcph-id.jpg',
            verificationMethod: 'dcph_id',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(_photoSubmittedBadge), findsOneWidget);
      expect(find.text('No ID photo submitted'), findsNothing);
    });
  });
}
