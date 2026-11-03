// Fixture-only rider stop screenshots. Run with --update-goldens to write
// test_visual/shots/*.png; this harness stays outside the default test suite.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/screens/rider/delivery_execution_screen.dart';
import 'package:renier_express/screens/rider/delivery_pod_screen.dart';
import 'package:renier_express/screens/rider/pickup_proof_screen.dart';
import 'package:renier_express/utils/simulated_clock.dart';

import 'shot_support.dart';

const _day = '2026-11-03';
const _codWarning = 'COD payment required to complete delivery';
final _captureTime = DateTime.utc(2026, 11, 3, 2, 15);

class _RiderStopShotRepo extends ShotRepo {
  _RiderStopShotRepo({this.isPickup = false, this.isCod = false});

  final bool isPickup;
  final bool isCod;

  String get orderStatus => isPickup ? 'out_for_pickup' : 'out_for_delivery';

  late final detail = BookingDetail(
    id: 'order-0042',
    referenceCode: 'RE-20261103-0042',
    recipientName: 'Maria Santos',
    recipientContact: '09181234567',
    orderedByName: 'Liza Mendoza',
    orderedByContact: '09171234567',
    pickupContactName: 'Liza Mendoza',
    pickupContactNumber: '09171234567',
    deliveryContactName: 'Maria Santos',
    deliveryContactNumber: '09181234567',
    pickupAddress: '12 Scout Tobias, Barangay Laging Handa, Quezon City',
    pickupLatitude: 14.6347,
    pickupLongitude: 121.0348,
    dropoffAddress: '45 Ayala Avenue, Barangay Urdaneta, Makati City',
    dropoffLatitude: 14.5547,
    dropoffLongitude: 121.0244,
    pickupDate: _day,
    deliveryDate: _day,
    status: orderStatus,
    itemDescription: 'Ceramic coffee mugs - 1 sealed box',
    handling: const ItemHandling(
      lengthCm: 30,
      widthCm: 20,
      heightCm: 18,
      weightKg: 1.8,
      isFragile: true,
      keepUpright: true,
      notes: 'Keep upright. Please hand the parcel to reception.',
    ),
    timeWindowPreference: 'morning',
    pickupStopId: 'pickup-0042',
    deliveryStopId: 'delivery-0042',
    hasAssignedRider: true,
    paymentOnDelivery: isCod,
    codAmount: isCod ? 1450 : 0,
    deliveryFeeAmount: 125,
    totalCollectionAmount: isCod ? 1575 : 0,
    paymentStatus: isCod ? 'unpaid' : 'paid',
    history: [
      const BookingHistoryEntry(
        id: 'history-0042-confirmed',
        fromStatus: 'pending',
        toStatus: 'confirmed',
        createdAt: '2026-11-03T07:30:00+08:00',
        remarks: 'Booking confirmed for the morning route.',
      ),
      const BookingHistoryEntry(
        id: 'history-0042-assigned',
        fromStatus: 'confirmed',
        toStatus: 'assigned',
        createdAt: '2026-11-03T08:00:00+08:00',
        remarks: 'Assigned to Carlo Reyes.',
      ),
      if (!isPickup)
        const BookingHistoryEntry(
          id: 'history-0042-picked-up',
          fromStatus: 'out_for_pickup',
          toStatus: 'picked_up',
          createdAt: '2026-11-03T08:45:00+08:00',
          remarks: 'Sealed parcel collected from the sender.',
        ),
      BookingHistoryEntry(
        id: 'history-0042-current',
        fromStatus: isPickup ? 'assigned' : 'arrived_at_hub',
        toStatus: orderStatus,
        createdAt: isPickup
            ? '2026-11-03T08:15:00+08:00'
            : '2026-11-03T09:45:00+08:00',
        remarks: isPickup
            ? 'On the way to the pickup address.'
            : 'On the way to Makati. Recipient notified.',
      ),
    ],
  );

  RouteStop _stop({required bool pickup}) => RouteStop(
    stopId: pickup ? detail.pickupStopId! : detail.deliveryStopId!,
    orderId: detail.id,
    sequence: pickup ? 1 : 2,
    type: pickup ? 'PICKUP' : 'DELIVERY',
    contactName: pickup ? detail.pickupContactName! : detail.recipientName,
    contactNumber: pickup
        ? detail.pickupContactNumber
        : detail.recipientContact,
    senderName: detail.pickupContactName,
    recipientName: detail.recipientName,
    address: pickup ? detail.pickupAddress : detail.dropoffAddress,
    status: pickup && !isPickup ? 'completed' : 'pending',
    orderStatus: orderStatus,
    referenceCode: detail.referenceCode,
    batchId: 'batch-makati-1103',
    batchCode: 'B-1103-04',
    hub: 'makati',
    scheduledDate: _day,
    batchDate: _day,
    batchDistanceKm: 24.6,
    batchDurationHours: 2.5,
    isCompleted: pickup && !isPickup,
    latitude: pickup ? detail.pickupLatitude : detail.dropoffLatitude,
    longitude: pickup ? detail.pickupLongitude : detail.dropoffLongitude,
    paymentOnDelivery: detail.paymentOnDelivery,
    codAmount: detail.codAmount,
    deliveryFeeAmount: detail.deliveryFeeAmount,
    totalCollectionAmount: detail.totalCollectionAmount,
    paymentStatus: detail.paymentStatus,
  );

  late final stops = [_stop(pickup: true), _stop(pickup: false)];
  RouteStop get activeStop => stops[isPickup ? 0 : 1];

  @override
  Future<BookingDetail> bookingDetail(
    String accessToken,
    String bookingId, {
    bool forceRefresh = false,
  }) async {
    if (bookingId != detail.id) {
      throw StateError('Unknown fixture booking: $bookingId');
    }
    return detail;
  }

  @override
  Future<List<RouteStop>> riderTodayRoute(
    String accessToken, {
    bool forceRefresh = false,
  }) async => stops;

  // Keep all repository calls local, including GPS and untapped actions.
  @override
  Future<void> updateOrderStatus(
    String accessToken,
    String orderId, {
    required String toStatus,
    String? remarks,
  }) async {}

  @override
  Future<void> recordRiderLocation(
    String accessToken, {
    required double latitude,
    required double longitude,
    double? accuracy,
    double? heading,
    double? speed,
    DateTime? recordedAt,
  }) async {}

  @override
  Future<void> submitPod(
    String accessToken,
    String orderId, {
    required String stopId,
    required String photoPath,
    required String signaturePath,
    required String paymentStatus,
    double? amountCollected,
    String? collectionShortfallReason,
    String? remarks,
    double? latitude,
    double? longitude,
  }) async {}

  @override
  Future<void> submitPickupProof(
    String accessToken,
    String orderId, {
    required String stopId,
    required String photoPath,
    String? remarks,
    double? latitude,
    double? longitude,
  }) async {}
}

Future<void> _capture(
  WidgetTester tester,
  _RiderStopShotRepo repo,
  Widget screen,
  String name,
) async {
  await setupShot(tester, height: 1600);
  // Match metadata to the fixture day, independent of the runner's clock.
  final previousOffset = SimulatedClock.offset;
  SimulatedClock.adopt(_captureTime.difference(DateTime.now()));
  addTearDown(() => SimulatedClock.adopt(previousOffset));
  try {
    await tester.pumpWidget(
      routedApp(
        repo,
        shotUser(UserRole.rider, 'Carlo Reyes'),
        screen,
        '/$name',
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text(repo.detail.referenceCode), findsWidgets);
    expect(find.byKey(TestKeys.riderExecError), findsNothing);
    expect(find.byKey(TestKeys.riderPodError), findsNothing);
    expect(find.byKey(TestKeys.riderPickupError), findsNothing);
    if (name == 'rider_pod_cod') {
      expect(find.text(_codWarning), findsOneWidget);
      // The extra collection fields can push the warning below the viewport,
      // especially with TEXT_SCALE. Include it in the requested COD shot.
      await tester.ensureVisible(find.text(_codWarning));
      await tester.pump();
    } else if (name == 'rider_pod') {
      expect(find.text(_codWarning), findsNothing);
    }
    await shot(tester, name);
  } finally {
    // POD starts a periodic GPS timer; unmount before test timer checks.
    await tester.pumpWidget(const SizedBox.shrink());
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    // ApiClient requires a host even when every screen call is stubbed. The
    // placeholder Maps key selects the screen's built-in painted map preview.
    dotenv.loadFromString(
      envString: 'ENV=dev\n'
          'API_BASE_URL=https://renier-api-staging.up.railway.app\n'
          'GOOGLE_MAPS_API_KEY=maps-key',
    );
    const channel = MethodChannel('flutter.baseflow.com/geolocator');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      switch (call.method) {
        case 'isLocationServiceEnabled':
          return true;
        case 'checkPermission':
        case 'requestPermission':
          return 3; // LocationPermission.always
        case 'getCurrentPosition':
          return {
            'latitude': 14.5547,
            'longitude': 121.0244,
            'timestamp': _captureTime.millisecondsSinceEpoch,
            'accuracy': 5.0,
            'altitude': 12.0,
            'heading': 0.0,
            'speed': 0.0,
            'speed_accuracy': 0.0,
          };
        default:
          throw StateError('Unexpected fixture location call: ${call.method}');
      }
    });
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      dotenv.clean();
    });
  });

  for (final pickup in [false, true]) {
    final name = pickup ? 'rider_exec_pickup' : 'rider_exec_delivery';
    testWidgets(name, (tester) async {
      final repo = _RiderStopShotRepo(isPickup: pickup);
      final stop = repo.activeStop;
      await _capture(
        tester,
        repo,
        DeliveryExecutionScreen(
          orderId: stop.orderId,
          stopId: stop.stopId,
          routeStop: stop,
        ),
        name,
      );
    });
  }

  for (final cod in [false, true]) {
    final name = cod ? 'rider_pod_cod' : 'rider_pod';
    testWidgets(name, (tester) async {
      final repo = _RiderStopShotRepo(isCod: cod);
      final stop = repo.activeStop;
      await _capture(
        tester,
        repo,
        DeliveryPodScreen(
          orderId: stop.orderId,
          stopId: stop.stopId,
          routeStop: stop,
        ),
        name,
      );
    });
  }

  testWidgets('rider_pickup_proof', (tester) async {
    final repo = _RiderStopShotRepo(isPickup: true);
    final stop = repo.activeStop;
    await _capture(
      tester,
      repo,
      PickupProofScreen(
        orderId: stop.orderId,
        stopId: stop.stopId,
        routeStop: stop,
      ),
      'rider_pickup_proof',
    );
  });
}
