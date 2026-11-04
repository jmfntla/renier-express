import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/screens/member/member_home_screen.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';
import 'package:renier_express/utils/simulated_clock.dart';

class _Repository extends BackendRepository {
  _Repository(this.bookings) : super(ApiClient());

  final List<BookingSummary> bookings;

  // The home header loads the profile photo; answer locally so no request
  // goes out (a real response would reset the simulated clock these tests
  // set). Throwing is what a failed load does: the monogram stays.
  @override
  Future<AccountProfile> me(String accessToken) async =>
      throw StateError('no profile in this test');

  @override
  Future<ResultPage<BookingSummary>> memberBookings(
    String accessToken, {
    bool forceRefresh = false,
    int? limit,
    int? offset,
    String? search,
  }) async => ResultPage(
    items: bookings,
    total: bookings.length,
    limit: bookings.length,
    offset: 0,
    hasMore: false,
  );

  @override
  Future<List<NotificationItem>> notifications(
    String accessToken, {
    bool forceRefresh = false,
    int? limit,
    int? offset,
  }) async => [];

  @override
  Future<void> preloadMemberPrimaryData(String accessToken) async {}
}

class _Session extends SessionNotifier {
  _Session(super.repo, super.ref) {
    state = const SessionUser(
      id: 'member-1',
      email: 'member@example.test',
      fullName: 'Alice Member',
      role: UserRole.member,
      registrationStatus: RegistrationStatus.approved,
      isActive: true,
      accessToken: 'token',
    );
  }
}

BookingSummary _booking(
  String status, {
  String? id,
  String? intradayExpiresAt,
  double? estimatedDeliveryMinutes,
  String? etaComputedAt,
}) => BookingSummary(
  id: id ?? status,
  referenceCode: 'REF-$status',
  recipientName: 'Recipient',
  pickupDate: '2026-10-02',
  deliveryDate: '2026-10-03',
  status: status,
  intradayExpiresAt: intradayExpiresAt,
  estimatedDeliveryMinutes: estimatedDeliveryMinutes,
  etaComputedAt: etaComputedAt,
);

Future<void> _mount(
  WidgetTester tester,
  List<String> statuses, {
  List<BookingSummary> extraBookings = const [],
}) async {
  // Phone width catches card text/action collisions; the height keeps every
  // group available for ordering assertions without scroll-dependent offsets.
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(360, 2400);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  final repo = _Repository([
    ...statuses.map((status) => _booking(status)),
    ...extraBookings,
  ]);
  final router = GoRouter(
    initialLocation: '/member',
    routes: [
      GoRoute(
        path: '/member',
        builder: (context, state) => const Scaffold(body: MemberHomeScreen()),
      ),
      GoRoute(
        path: '/member/bookings/:id',
        builder: (context, state) =>
            Scaffold(body: Text('Detail ${state.pathParameters['id']}')),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        backendRepositoryProvider.overrideWithValue(repo),
        sessionProvider.overrideWith((ref) => _Session(repo, ref)),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  expect(find.text('Book a delivery'), findsOneWidget);
  expect(tester.takeException(), isNull);
}

void main() {
  tearDown(SimulatedClock.reset);

  testWidgets('attention cards are ordered, unique, and above ongoing', (
    tester,
  ) async {
    await _mount(
      tester,
      [
        'returned_to_sender',
        'out_for_pickup',
        'confirmed',
        'out_for_delivery',
        'cancelled',
        'failed_attempt',
        'delivered',
      ],
      extraBookings: [
        _booking(
          'order_placed',
          intradayExpiresAt: SimulatedClock.now()
              .add(const Duration(minutes: 10))
              .toIso8601String(),
        ),
      ],
    );

    final ongoingY = tester
        .getTopLeft(find.byKey(TestKeys.memberHomeActiveSection))
        .dy;
    var previousY = tester.getTopLeft(find.text('Needs your attention')).dy;
    for (final status in [
      'failed_attempt',
      'out_for_delivery',
      'order_placed',
      'out_for_pickup',
    ]) {
      final card = find.byKey(TestKeys.memberHomeOrderItem(status));
      expect(card, findsOneWidget);
      final y = tester.getTopLeft(card).dy;
      expect(y, greaterThan(previousY));
      expect(y, lessThan(ongoingY));
      previousY = y;
    }
    expect(find.text('Have the parcel ready'), findsOneWidget);
    expect(find.text('Ongoing Orders (1)'), findsOneWidget);
    final confirmedY = tester
        .getTopLeft(find.byKey(TestKeys.memberHomeOrderItem('confirmed')))
        .dy;
    final recentY = tester
        .getTopLeft(find.byKey(TestKeys.memberHomeRecentSection))
        .dy;
    expect(confirmedY, greaterThan(ongoingY));
    expect(confirmedY, lessThan(recentY));
    for (final status in ['delivered', 'cancelled', 'returned_to_sender']) {
      final card = find.byKey(TestKeys.memberHomeOrderItem(status));
      expect(card, findsOneWidget);
      expect(tester.getTopLeft(card).dy, greaterThan(recentY));
    }
  });

  testWidgets('hides the attention group when it is empty', (tester) async {
    await _mount(tester, ['in_transit', 'order_placed', 'picked_up']);
    expect(find.text('Needs your attention'), findsNothing);
    expect(find.text('Ongoing Orders (3)'), findsOneWidget);
    expect(find.byKey(TestKeys.memberHomeEmptyRecent), findsOneWidget);
  });

  testWidgets('waiting card uses the simulated clock and opens detail', (
    tester,
  ) async {
    // The deadline is past on the device clock, but future in the simulation.
    SimulatedClock.adopt(DateTime(2020, 10, 2, 10).difference(DateTime.now()));
    await _mount(
      tester,
      [],
      extraBookings: [
        _booking(
          'order_placed',
          intradayExpiresAt: DateTime(
            2020,
            10,
            2,
            10,
            30,
          ).toUtc().toIso8601String(),
        ),
      ],
    );
    expect(
      find.text('Waiting for a rider to accept. Response due by 10:30 AM.'),
      findsOneWidget,
    );
    expect(find.text('Ongoing Orders (0)'), findsOneWidget);
    expect(
      find.byKey(TestKeys.memberHomeOrderItem('order_placed')),
      findsOneWidget,
    );
    expect(
      find.byKey(TestKeys.memberHomeTrackOrder('order_placed')),
      findsNothing,
    );
    await tester.tap(find.byKey(TestKeys.memberHomeOrderItem('order_placed')));
    await tester.pumpAndSettle();
    expect(find.text('Detail order_placed'), findsOneWidget);
  });

  for (final scenario in [
    (name: 'expired', status: 'order_placed', deadline: '2040-10-02T09:59:00'),
    (
      name: 'at deadline',
      status: 'order_placed',
      deadline: '2040-10-02T10:00:00',
    ),
    (name: 'missing deadline', status: 'order_placed', deadline: null),
    (name: 'invalid deadline', status: 'order_placed', deadline: 'invalid'),
    (name: 'accepted', status: 'confirmed', deadline: '2040-10-02T10:30:00'),
    (name: 'cancelled', status: 'cancelled', deadline: '2040-10-02T10:30:00'),
  ]) {
    testWidgets('${scenario.name} request has no waiting attention card', (
      tester,
    ) async {
      SimulatedClock.adopt(
        DateTime(2040, 10, 2, 10).difference(DateTime.now()),
      );
      await _mount(
        tester,
        [],
        extraBookings: [
          _booking(scenario.status, intradayExpiresAt: scenario.deadline),
        ],
      );
      expect(find.text('Needs your attention'), findsNothing);
      expect(find.textContaining('Waiting for a rider'), findsNothing);
      expect(
        find.byKey(TestKeys.memberHomeOrderItem(scenario.status)),
        findsOneWidget,
      );
    });
  }

  testWidgets('delivery card shows cached ETA as an arrival time', (
    tester,
  ) async {
    await _mount(
      tester,
      [],
      extraBookings: [
        _booking(
          'out_for_delivery',
          estimatedDeliveryMinutes: 40.5,
          etaComputedAt: DateTime(2026, 10, 2, 9, 45).toUtc().toIso8601String(),
        ),
      ],
    );
    expect(find.text('Estimated arrival 10:25 AM'), findsOneWidget);
    expect(find.text('Track'), findsOneWidget);
    expect(find.text('Ongoing Orders (0)'), findsOneWidget);
  });

  for (final scenario in [
    (
      name: 'missing duration',
      minutes: null,
      computedAt: '2026-10-02T09:45:00Z',
    ),
    (name: 'missing timestamp', minutes: 40.0, computedAt: null),
    (name: 'invalid timestamp', minutes: 40.0, computedAt: 'invalid'),
    (
      name: 'negative duration',
      minutes: -1.0,
      computedAt: '2026-10-02T09:45:00Z',
    ),
  ]) {
    testWidgets('delivery with ${scenario.name} still offers tracking', (
      tester,
    ) async {
      await _mount(
        tester,
        [],
        extraBookings: [
          _booking(
            'out_for_delivery',
            estimatedDeliveryMinutes: scenario.minutes,
            etaComputedAt: scenario.computedAt,
          ),
        ],
      );
      expect(find.textContaining('Estimated arrival'), findsNothing);
      expect(find.text('Track'), findsOneWidget);
      expect(find.text('Needs your attention'), findsOneWidget);
    });
  }

  for (final status in ['failed_attempt', 'out_for_delivery']) {
    testWidgets('$status action opens the booking detail', (tester) async {
      await _mount(tester, [status]);
      final action = find.byKey(TestKeys.memberHomeTrackOrder(status));
      expect(
        find.descendant(
          of: action,
          matching: find.text(
            status == 'failed_attempt' ? 'Reschedule' : 'Track',
          ),
        ),
        findsOneWidget,
      );
      await tester.tap(action);
      await tester.pumpAndSettle();
      expect(find.text('Detail $status'), findsOneWidget);
    });
  }
}
