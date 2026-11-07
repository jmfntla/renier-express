import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:renier_express/config/design_tokens.dart';
import 'package:renier_express/config/maps_config.dart';
import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/screens/member/booking_detail_screen.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';
import 'package:renier_express/utils/simulated_clock.dart';

class _StubRepository extends BackendRepository {
  _StubRepository({required this.stubDetail, this.stubTracking})
    : super(ApiClient());

  BookingDetail stubDetail;
  final DeliveryTracking? stubTracking;

  /// Every booking id `cancelBooking` was actually called with. The point of
  /// the F60 fix is that this stays empty until the dialog is confirmed.
  final List<String> cancelledBookingIds = [];

  @override
  Future<BookingDetail> bookingDetail(
    String accessToken,
    String bookingId, {
    bool forceRefresh = false,
  }) async {
    return stubDetail;
  }

  @override
  Future<DeliveryTracking?> bookingTracking(
    String accessToken,
    String bookingId,
  ) async => stubTracking;

  @override
  Future<void> cancelBooking(String accessToken, String bookingId) async {
    cancelledBookingIds.add(bookingId);
  }
}

class _FakeSessionNotifier extends SessionNotifier {
  _FakeSessionNotifier(SessionUser? user, BackendRepository repo, Ref ref)
    : super(repo, ref) {
    state = user;
  }
}

SessionUser _fakeMember({UserRole role = UserRole.member}) {
  return SessionUser(
    id: 'member-1',
    email: 'member@renierexpress.local',
    fullName: 'Alice Member',
    role: role,
    registrationStatus: RegistrationStatus.approved,
    isActive: true,
    accessToken: 'fake-token',
  );
}

String _isoDate(int offsetDays) {
  final day = DateTime.now().add(Duration(days: offsetDays));
  return '${day.year.toString().padLeft(4, '0')}-'
      '${day.month.toString().padLeft(2, '0')}-'
      '${day.day.toString().padLeft(2, '0')}';
}

BookingDetail _booking({
  String status = 'confirmed',
  double? estimatedDeliveryMinutes,
  String? etaComputedAt,
  String? etaSource,
  bool hasAssignedRider = false,
  bool paymentOnDelivery = false,
  double? codAmount,
  double deliveryFeeAmount = 100,
  double totalCollectionAmount = 100,
  List<BookingHistoryEntry> history = const [],
  PodSummary? pod,
  PickupProofSummary? pickupProof,
  bool canRate = false,
  BookingEditability editability = const BookingEditability(),
}) {
  return BookingDetail(
    editability: editability,
    id: 'booking-1',
    referenceCode: 'RE-2026-0042',
    recipientName: 'Liza Mendoza',
    recipientContact: '09170000001',
    pickupAddress: 'Salcedo Village, Makati',
    pickupLatitude: 14.5601,
    pickupLongitude: 121.0223,
    dropoffAddress: 'Marilao, Bulacan',
    dropoffLatitude: 14.7583,
    dropoffLongitude: 120.9481,
    pickupDate: _isoDate(1),
    deliveryDate: _isoDate(2),
    status: status,
    estimatedDeliveryMinutes: estimatedDeliveryMinutes,
    etaComputedAt: etaComputedAt,
    etaSource: etaSource,
    hasAssignedRider: hasAssignedRider,
    itemDescription: 'Diecast cars (x5)',
    history: history,
    pod: pod,
    pickupProof: pickupProof,
    canRate: canRate,
    paymentOnDelivery: paymentOnDelivery,
    codAmount: codAmount,
    deliveryFeeAmount: deliveryFeeAmount,
    totalCollectionAmount: totalCollectionAmount,
  );
}

Widget _wrap(_StubRepository repo) {
  return ProviderScope(
    overrides: [
      backendRepositoryProvider.overrideWithValue(repo),
      sessionProvider.overrideWith(
        (ref) => _FakeSessionNotifier(_fakeMember(), repo, ref),
      ),
    ],
    child: const MaterialApp(home: BookingDetailScreen(bookingId: 'booking-1')),
  );
}

Widget _wrapRouter(
  _StubRepository repo,
  GoRouter router,
  SessionUser? session,
) {
  return ProviderScope(
    overrides: [
      backendRepositoryProvider.overrideWithValue(repo),
      sessionProvider.overrideWith(
        (ref) => _FakeSessionNotifier(session, repo, ref),
      ),
    ],
    child: MaterialApp.router(routerConfig: router),
  );
}

GoRouter _bookingRouter({UserRole role = UserRole.rider}) {
  final home = '/${role.name}';
  return GoRouter(
    initialLocation: home,
    routes: [
      // Match the app's shell home and separate, top-level details route.
      ShellRoute(
        builder: (context, state, child) => Scaffold(body: child),
        routes: [
          GoRoute(
            path: home,
            builder: (context, state) => Column(
              children: [
                Text('${role.name} home'),
                const TextField(key: ValueKey('previous-screen-state')),
              ],
            ),
          ),
        ],
      ),
      GoRoute(
        path: '$home/bookings/:id',
        builder: (context, state) =>
            BookingDetailScreen(bookingId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) => const Scaffold(body: Text('Login')),
      ),
    ],
  );
}

Future<void> _tapBookingBack(WidgetTester tester) async {
  await tester.tap(
    find.widgetWithIcon(IconButton, Icons.arrow_back_ios_new_rounded),
  );
  await tester.pumpAndSettle();
}

/// Keep action taps independent of the detail page's scroll position.
Future<void> _tapCancel(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(TestKeys.bookingCancel));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(TestKeys.bookingCancel));
  await tester.pumpAndSettle();
}

Color? _timelineDotColor(WidgetTester tester, String entryId) {
  final container = tester.widget<Container>(
    find.byKey(ValueKey('booking.detail.timeline_dot.$entryId')),
  );
  return (container.decoration as BoxDecoration?)?.color;
}

void main() {
  test('BookingDetail parses the optional ETA computation timestamp', () {
    final json = <String, dynamic>{
      'id': 'booking-1',
      'estimatedDeliveryMinutes': 45,
      'etaComputedAt': '2026-10-02T03:52:00+08:00',
    };
    final detail = BookingDetail.fromJson(json);
    expect(detail.etaComputedAt, json['etaComputedAt']);
    expect(detail.estimatedDeliveryMinutes, 45);
    expect(
      BookingDetail.fromJson({'id': 'legacy-booking'}).etaComputedAt,
      isNull,
    );
    expect(
      BookingDetail.fromJson({
        'id': 'booking-1',
        'etaComputedAt': null,
      }).etaComputedAt,
      isNull,
    );
  });

  group('BookingDetailScreen website alignment', () {
    for (final nextDay in [false, true]) {
      testWidgets('arrival uses cached computation time (next day: $nextDay)', (
        tester,
      ) async {
        final now = DateTime(2026, 10, 2, nextDay ? 23 : 4);
        SimulatedClock.adopt(now.difference(DateTime.now()));
        addTearDown(SimulatedClock.reset);
        final computedAt = DateTime(2026, 10, 2, nextDay ? 23 : 3, 52);
        await tester.pumpWidget(
          _wrap(
            _StubRepository(
              stubDetail: _booking(
                status: 'out_for_delivery',
                estimatedDeliveryMinutes: 45,
                etaComputedAt: computedAt.toUtc().toIso8601String(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final arrival = find.text(
          nextDay ? 'Arrives around Oct 3, 12:37 AM' : 'Arrives around 4:37 AM',
        );
        expect(arrival, findsOneWidget);
        expect(find.text('~45 min'), findsNothing);
        expect(
          tester.getTopLeft(arrival).dy,
          greaterThan(
            tester.getTopLeft(find.byKey(TestKeys.bookingDetailStatus)).dy,
          ),
        );
        expect(
          tester.getTopLeft(arrival).dy,
          lessThan(tester.getTopLeft(find.text('RE-2026-0042')).dy),
        );
        expect(tester.takeException(), isNull);
      });
    }

    for (final timestamp in <String?>[null, 'invalid']) {
      testWidgets('ETA falls back to duration for timestamp $timestamp', (
        tester,
      ) async {
        await tester.pumpWidget(
          _wrap(
            _StubRepository(
              stubDetail: _booking(
                status: 'out_for_delivery',
                estimatedDeliveryMinutes: 45,
                etaComputedAt: timestamp,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Estimated delivery time'), findsOneWidget);
        expect(find.text('~45 min'), findsOneWidget);
        expect(find.textContaining('Arrives around'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }

    for (final status in [
      'order_placed',
      'confirmed',
      'batched',
      'assigned',
      'out_for_pickup',
      'picked_up',
      'in_transit',
      'arrived_at_hub',
      'out_for_delivery',
      'failed_attempt',
      'delivered',
      'cancelled',
      'returned_to_sender',
    ]) {
      testWidgets('cancel permission matches backend for $status', (
        tester,
      ) async {
        await tester.pumpWidget(
          _wrap(_StubRepository(stubDetail: _booking(status: status))),
        );
        await tester.pumpAndSettle();
        final cancellable = const {
          'order_placed',
          'confirmed',
        }.contains(status);
        expect(
          find.byKey(TestKeys.bookingCancel),
          cancellable ? findsOneWidget : findsNothing,
        );
      });
    }

    testWidgets('status leads ETA and rider before booking information', (
      tester,
    ) async {
      final repo = _StubRepository(
        stubDetail: _booking(
          status: 'out_for_delivery',
          estimatedDeliveryMinutes: 42,
          hasAssignedRider: true,
        ),
        stubTracking: const DeliveryTracking(
          available: true,
          status: 'out_for_delivery',
          rider: TrackedRider(
            firstName: 'Rico',
            fullName: 'Rico Rider',
            contactNumber: '09170000002',
          ),
        ),
      );
      await tester.pumpWidget(_wrap(repo));
      await tester.pumpAndSettle();
      expect(find.byKey(TestKeys.bookingDetailReferenceCopy), findsOneWidget);
      final ordered = [
        find.byKey(TestKeys.bookingDetailStatus),
        find.text('Estimated delivery time'),
        find.text('Rico Rider'),
        find.text('RE-2026-0042'),
      ];
      var previousY = -1.0;
      for (final finder in ordered) {
        expect(finder, findsOneWidget);
        final y = tester.getTopLeft(finder).dy;
        expect(y, greaterThan(previousY));
        previousY = y;
      }
      expect(find.text('Out for delivery'), findsOneWidget);
      expect(find.text('Call rider'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('allowed actions precede booking information', (tester) async {
      await tester.pumpWidget(_wrap(_StubRepository(stubDetail: _booking(
        editability: const BookingEditability(
          delivery: BookingLegEditability(locked: false),
        ),
      ))));
      await tester.pumpAndSettle();
      final summaryY = tester.getTopLeft(find.text('RE-2026-0042')).dy;
      expect(
        tester.getTopLeft(find.text('Reschedule')).dy,
        lessThan(summaryY),
      );
      expect(
        tester.getTopLeft(find.byKey(TestKeys.bookingCancel)).dy,
        lessThan(summaryY),
      );
    });

    for (final recent in [false, true]) {
      testWidgets(
        'delivery proof precedes pickup and hides coordinates ($recent)',
        (tester) async {
          SimulatedClock.adopt(
            DateTime.utc(
              2026,
              10,
              recent ? 2 : 5,
              4,
            ).difference(DateTime.now().toUtc()),
          );
          addTearDown(SimulatedClock.reset);
          await tester.pumpWidget(
            _wrap(
              _StubRepository(
                stubDetail: _booking(
                  status: 'delivered',
                  pod: const PodSummary(
                    id: 'pod',
                    photoPath: '',
                    signaturePath: '',
                    paymentStatus: 'paid',
                    capturedAt: '2026-10-02T02:25:00.000Z',
                    latitude: 14.7583,
                    longitude: 120.9481,
                  ),
                  pickupProof: const PickupProofSummary(
                    id: 'pickup-proof',
                    photoPath: '',
                    capturedAt: '2026-10-01T02:25:00.000Z',
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            tester.getTopLeft(find.text('Proof of Delivery')).dy,
            lessThan(tester.getTopLeft(find.text('Proof of Pickup')).dy),
          );
          expect(find.text('Open in Maps'), findsOneWidget);
          expect(find.text('14.75830, 120.94810'), findsNothing);
          expect(
            find.text(recent ? 'Today, 10:25 AM' : 'Oct 2, 10:25 AM'),
            findsOneWidget,
          );
          expect(
            find.text(recent ? 'Yesterday, 10:25 AM' : 'Oct 1, 10:25 AM'),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets('rating identifies required stars and an optional comment', (
      tester,
    ) async {
      await tester.pumpWidget(
        _wrap(
          _StubRepository(
            stubDetail: _booking(status: 'delivered', canRate: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Rating *'), findsOneWidget);
      expect(find.text('* Required'), findsOneWidget);
      final comment = tester.widget<TextField>(find.byType(TextField));
      expect(comment.decoration?.labelText, 'Comment (optional)');
    });
  });

  group('BookingDetailScreen implementation-detail copy', () {
    for (final source in <String?>['xgboost', null]) {
      testWidgets('ETA card shows no model provenance caption ($source)', (
        tester,
      ) async {
        final repo = _StubRepository(
          stubDetail: _booking(
            status: 'out_for_delivery',
            estimatedDeliveryMinutes: 42,
            etaSource: source,
          ),
        );

        await tester.pumpWidget(_wrap(repo));
        await tester.pumpAndSettle();

        expect(find.text('Estimated delivery time'), findsOneWidget);
        expect(find.text('~42 min'), findsOneWidget);
        expect(find.text('Predicted from delivery history (AI)'), findsNothing);
        expect(find.text('Standard delivery-window estimate'), findsNothing);
      });
    }

    testWidgets('live tracking omits raw coordinates', (tester) async {
      final repo = _StubRepository(
        stubDetail: _booking(
          status: 'out_for_delivery',
          hasAssignedRider: true,
        ),
        stubTracking: const DeliveryTracking(
          available: true,
          status: 'out_for_delivery',
          location: RiderLocationSnapshot(
            id: 'location-1',
            riderId: 'rider-1',
            latitude: 14.59951,
            longitude: 120.98444,
            accuracy: 12,
            recordedAt: '2026-10-03T06:00:00.000Z',
          ),
        ),
      );

      await tester.pumpWidget(_wrap(repo));
      await tester.pumpAndSettle();

      expect(find.text('GPS Active'), findsOneWidget);
      expect(find.textContaining('Last updated'), findsOneWidget);
      expect(find.text('Dropoff destination'), findsOneWidget);
      expect(find.text('Marilao, Bulacan'), findsWidgets);
      expect(find.text('Destination coordinates'), findsNothing);
      expect(find.text('Rider coordinates'), findsNothing);
      expect(find.text('GPS accuracy'), findsNothing);
      expect(find.text('14.75830, 120.94810'), findsNothing);
      expect(find.text('14.59951, 120.98444'), findsNothing);
      expect(find.text('12.0 m'), findsNothing);
    });

    testWidgets('map fallback never mentions an API key', (tester) async {
      // Tests do not load the bundled environment, so the map is unavailable.
      expect(MapsConfig.isConfigured, isFalse);
      final repo = _StubRepository(
        stubDetail: _booking(status: 'out_for_delivery'),
      );

      await tester.pumpWidget(_wrap(repo));
      await tester.pumpAndSettle();

      expect(find.text('Map unavailable'), findsOneWidget);
      expect(find.text('Waiting for GPS'), findsOneWidget);
      expect(find.textContaining('Google Maps key'), findsNothing);
    });
  });

  group('BookingDetailScreen back navigation (TC-004)', () {
    for (final role in [UserRole.rider, UserRole.admin, UserRole.member]) {
      testWidgets('back after go-only entry lands on ${role.name} home', (
        tester,
      ) async {
        final repo = _StubRepository(stubDetail: _booking());
        final router = _bookingRouter(role: role);
        addTearDown(router.dispose);
        await tester.pumpWidget(
          _wrapRouter(repo, router, _fakeMember(role: role)),
        );
        await tester.pumpAndSettle();

        router.go('/${role.name}/bookings/booking-1');
        await tester.pumpAndSettle();
        expect(find.byType(BookingDetailScreen), findsOneWidget);
        expect(router.canPop(), isFalse);

        await _tapBookingBack(tester);

        expect(find.text('${role.name} home'), findsOneWidget);
        expect(find.byType(BookingDetailScreen), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('back after push returns to the previous screen', (
      tester,
    ) async {
      final repo = _StubRepository(stubDetail: _booking());
      final router = _bookingRouter();
      addTearDown(router.dispose);
      await tester.pumpWidget(
        _wrapRouter(repo, router, _fakeMember(role: UserRole.rider)),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('previous-screen-state')),
        'preserved',
      );

      router.push('/rider/bookings/booking-1');
      await tester.pumpAndSettle();
      expect(find.byType(BookingDetailScreen), findsOneWidget);
      expect(router.canPop(), isTrue);

      await _tapBookingBack(tester);

      expect(find.text('rider home'), findsOneWidget);
      // A go('/rider') would replace the shell and lose this field's state.
      expect(find.text('preserved'), findsOneWidget);
      expect(find.byType(BookingDetailScreen), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('back without a session lands on login', (tester) async {
      final repo = _StubRepository(stubDetail: _booking());
      final router = _bookingRouter();
      addTearDown(router.dispose);
      await tester.pumpWidget(_wrapRouter(repo, router, null));
      router.go('/rider/bookings/booking-1');
      await tester.pumpAndSettle();

      await _tapBookingBack(tester);

      expect(find.text('Login'), findsOneWidget);
      expect(find.byType(BookingDetailScreen), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('system back on a go-only entry keeps the last page mounted', (
      tester,
    ) async {
      final repo = _StubRepository(stubDetail: _booking());
      final router = _bookingRouter();
      addTearDown(router.dispose);
      await tester.pumpWidget(
        _wrapRouter(repo, router, _fakeMember(role: UserRole.rider)),
      );
      router.go('/rider/bookings/booking-1');
      await tester.pumpAndSettle();

      // This is the delegate called by Android's router back dispatcher.
      final handled = await router.routerDelegate.popRoute();
      await tester.pumpAndSettle();

      expect(handled, isFalse);
      expect(find.byType(BookingDetailScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('system back after push preserves the previous screen', (
      tester,
    ) async {
      final repo = _StubRepository(stubDetail: _booking());
      final router = _bookingRouter();
      addTearDown(router.dispose);
      await tester.pumpWidget(
        _wrapRouter(repo, router, _fakeMember(role: UserRole.rider)),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('previous-screen-state')),
        'preserved',
      );
      router.push('/rider/bookings/booking-1');
      await tester.pumpAndSettle();

      final handled = await router.routerDelegate.popRoute();
      await tester.pumpAndSettle();

      expect(handled, isTrue);
      expect(find.text('rider home'), findsOneWidget);
      expect(find.text('preserved'), findsOneWidget);
      expect(find.byType(BookingDetailScreen), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('BookingDetailScreen cancel confirmation (F60)', () {
    testWidgets('tapping Cancel Booking asks before cancelling anything', (
      tester,
    ) async {
      final repo = _StubRepository(stubDetail: _booking());

      await tester.pumpWidget(_wrap(repo));
      await tester.pumpAndSettle();

      await _tapCancel(tester);

      expect(find.byKey(const ValueKey('dialog.confirm')), findsOneWidget);
      expect(find.byKey(const ValueKey('dialog.cancel')), findsOneWidget);
      // Nothing is sent while the dialog is still open.
      expect(repo.cancelledBookingIds, isEmpty);
    });

    testWidgets('dismissing the dialog cancels nothing', (tester) async {
      final repo = _StubRepository(stubDetail: _booking());

      await tester.pumpWidget(_wrap(repo));
      await tester.pumpAndSettle();

      await _tapCancel(tester);
      await tester.tap(find.byKey(const ValueKey('dialog.cancel')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('dialog.confirm')), findsNothing);
      expect(repo.cancelledBookingIds, isEmpty);
      // The booking is still there to cancel later.
      expect(find.byKey(TestKeys.bookingCancel), findsOneWidget);
    });

    testWidgets('confirming the dialog cancels the booking once', (
      tester,
    ) async {
      final repo = _StubRepository(stubDetail: _booking());

      await tester.pumpWidget(_wrap(repo));
      await tester.pumpAndSettle();

      await _tapCancel(tester);
      await tester.tap(find.byKey(const ValueKey('dialog.confirm')));
      await tester.pumpAndSettle();

      expect(repo.cancelledBookingIds, ['booking-1']);
    });

    testWidgets('cancel is the outlined action, reschedule the filled one', (
      tester,
    ) async {
      final repo = _StubRepository(stubDetail: _booking(
        editability: const BookingEditability(
          delivery: BookingLegEditability(locked: false),
        ),
      ));

      await tester.pumpWidget(_wrap(repo));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(TestKeys.bookingCancel),
          matching: find.byType(ElevatedButton),
        ),
        findsNothing,
      );
      expect(
        tester.widget(find.byKey(TestKeys.bookingCancel)),
        isA<OutlinedButton>(),
      );
      expect(find.byType(ElevatedButton), findsOneWidget);
      expect(find.text('Reschedule'), findsOneWidget);
    });
  });

  group('BookingDetailScreen recipient charges (F62)', () {
    testWidgets('breaks the amount due into fee and item amount', (
      tester,
    ) async {
      final repo = _StubRepository(
        stubDetail: _booking(
          paymentOnDelivery: true,
          codAmount: 2500,
          totalCollectionAmount: 2600,
        ),
      );

      await tester.pumpWidget(_wrap(repo));
      await tester.pumpAndSettle();

      expect(find.text('Flat delivery fee'), findsOneWidget);
      expect(find.text('Item amount to collect'), findsOneWidget);
      expect(find.text('Recipient total due'), findsOneWidget);
      expect(find.text('PHP 100.00'), findsOneWidget);
      expect(find.text('PHP 2500.00'), findsOneWidget);
      expect(find.text('PHP 2600.00'), findsOneWidget);
    });

    testWidgets('without COD the amount due is the delivery fee alone', (
      tester,
    ) async {
      final repo = _StubRepository(stubDetail: _booking());

      await tester.pumpWidget(_wrap(repo));
      await tester.pumpAndSettle();

      // "Cash on Delivery: No" beside "PHP 100.00" only reads as a
      // contradiction while the fee line is missing.
      expect(find.text('No'), findsOneWidget);
      expect(find.text('Flat delivery fee'), findsOneWidget);
      expect(find.text('Item amount to collect'), findsNothing);
      expect(find.text('PHP 100.00'), findsNWidgets(2));
    });
  });

  group('BookingDetailScreen timeline colours (F63)', () {
    // Colours come from AppStatusColors via utils/status_palette.dart. The
    // brand palette is checked negatively on purpose: "confirmed" wearing the
    // same red as the button beside it was the review finding that split the
    // two vocabularies apart.
    testWidgets('cancelled does not share the delivered dot colour', (
      tester,
    ) async {
      final repo = _StubRepository(
        stubDetail: _booking(
          status: 'cancelled',
          history: [
            BookingHistoryEntry(
              id: 'history-1',
              toStatus: 'confirmed',
              createdAt: '2026-09-08T02:00:00.000Z',
            ),
            BookingHistoryEntry(
              id: 'history-2',
              toStatus: 'cancelled',
              fromStatus: 'confirmed',
              createdAt: '2026-09-08T03:00:00.000Z',
            ),
          ],
        ),
      );

      await tester.pumpWidget(_wrap(repo));
      await tester.pumpAndSettle();

      expect(_timelineDotColor(tester, 'history-1'), AppStatusColors.confirmed);
      expect(_timelineDotColor(tester, 'history-2'), AppStatusColors.neutral);
      expect(
        _timelineDotColor(tester, 'history-2'),
        isNot(_timelineDotColor(tester, 'history-1')),
      );
      expect(
        _timelineDotColor(tester, 'history-2'),
        isNot(AppStatusColors.success),
      );
      // Status is a state, not chrome: no dot may wear a brand colour.
      expect(_timelineDotColor(tester, 'history-1'), isNot(AppColors.primary));
    });

    testWidgets('delivered keeps the success colour', (tester) async {
      final repo = _StubRepository(
        stubDetail: _booking(
          status: 'delivered',
          history: [
            BookingHistoryEntry(
              id: 'history-1',
              toStatus: 'delivered',
              createdAt: '2026-09-08T04:00:00.000Z',
            ),
          ],
        ),
      );

      await tester.pumpWidget(_wrap(repo));
      await tester.pumpAndSettle();

      expect(_timelineDotColor(tester, 'history-1'), AppStatusColors.success);
      expect(_timelineDotColor(tester, 'history-1'), isNot(AppColors.accent));
    });
  });
}
