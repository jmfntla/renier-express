import 'package:flutter_test/flutter_test.dart';
import 'package:renier_express/models/app_models.dart';

/// Regression tests for QA F45/F47 on the rider delivery history screen.
///
/// F45: the header read "66 Total / 46 Completed / 12 Failed" -- laid out as a
/// partition of the list but leaving every cancelled and still-moving row in
/// no bucket at all. F47: a row printed both of the order's endpoints on one
/// ellipsised line, so the destination was the half that got cut.

/// Every status `rider.service.getDeliveries()` can put on a history row: it
/// serves `order.currentStatus`, so the full order state machine from
/// `backend/src/common/constants/status-transitions.ts` is in play.
const _allOrderStatuses = <String>[
  'order_placed',
  'confirmed',
  'batched',
  'assigned',
  'out_for_pickup',
  'picked_up',
  'in_transit',
  'arrived_at_hub',
  'out_for_delivery',
  'delivered',
  'failed_attempt',
  'rescheduled',
  'returned_to_sender',
  'cancelled',
];

RiderDeliveryItem _delivery({
  required String status,
  String stopType = 'delivery',
  String? stopAddress,
}) {
  return RiderDeliveryItem.fromJson(<String, dynamic>{
    'orderId': 'order-1',
    'stopId': 'stop-1',
    'referenceCode': 'RE-20260908-0008',
    'stopType': stopType,
    'batchDate': '2026-09-08',
    'pickupAddress': 'Imus, Cavite',
    'dropoffAddress': 'Governor Halili Ave, Bulacan',
    'recipientName': 'Liza Mendoza',
    'senderName': 'Isabel Navarro',
    'stopAddress': stopAddress,
    'status': status,
    'isCompleted': status == 'delivered',
    'earningsPhp': 60,
  });
}

void main() {
  group('RiderStatusBucket', () {
    test('puts every order status in exactly one bucket', () {
      final byBucket = <RiderStatusBucket, List<String>>{};
      for (final status in _allOrderStatuses) {
        byBucket
            .putIfAbsent(RiderStatusBucket.of(status), () => <String>[])
            .add(status);
      }

      expect(byBucket[RiderStatusBucket.completed], ['delivered']);
      expect(byBucket[RiderStatusBucket.failed], [
        'failed_attempt',
        'returned_to_sender',
      ]);
      expect(byBucket[RiderStatusBucket.cancelled], ['cancelled']);
      expect(byBucket[RiderStatusBucket.inProgress], hasLength(10));
      expect(
        byBucket.values.fold<int>(0, (sum, list) => sum + list.length),
        _allOrderStatuses.length,
      );
    });

    test('an unknown status still lands somewhere', () {
      expect(RiderStatusBucket.of(''), RiderStatusBucket.inProgress);
      expect(
        RiderStatusBucket.of('some_future_status'),
        RiderStatusBucket.inProgress,
      );
    });

    test('archived is the complement of the Current filter', () {
      expect(RiderStatusBucket.of('delivered').isArchived, isTrue);
      expect(RiderStatusBucket.of('failed_attempt').isArchived, isTrue);
      expect(RiderStatusBucket.of('cancelled').isArchived, isTrue);
      expect(RiderStatusBucket.of('out_for_delivery').isArchived, isFalse);
    });
  });

  group('RiderHistoryTally', () {
    test('the four counts add up to the total (F45)', () {
      final deliveries = <RiderDeliveryItem>[
        for (var i = 0; i < 46; i++) _delivery(status: 'delivered'),
        for (var i = 0; i < 9; i++) _delivery(status: 'failed_attempt'),
        for (var i = 0; i < 3; i++) _delivery(status: 'returned_to_sender'),
        for (var i = 0; i < 2; i++) _delivery(status: 'cancelled'),
        for (var i = 0; i < 4; i++) _delivery(status: 'out_for_delivery'),
        for (var i = 0; i < 2; i++) _delivery(status: 'assigned'),
      ];

      final tally = RiderHistoryTally.fromDeliveries(deliveries);

      expect(tally.completed, 46);
      expect(tally.failed, 12);
      expect(tally.cancelled, 2);
      expect(tally.inProgress, 6);
      // The bug: 46 + 12 = 58 against 66 rows on screen.
      expect(tally.total, deliveries.length);
      expect(
        tally.completed + tally.failed + tally.cancelled + tally.inProgress,
        tally.total,
      );
    });

    test('an empty list tallies to zeroes', () {
      final tally = RiderHistoryTally.fromDeliveries(const []);
      expect(tally.total, 0);
      for (final bucket in RiderStatusBucket.values) {
        expect(tally.countOf(bucket), 0);
      }
    });

    test('countOf agrees with the fields', () {
      final tally = RiderHistoryTally.fromDeliveries([
        _delivery(status: 'delivered'),
        _delivery(status: 'cancelled'),
        _delivery(status: 'in_transit'),
      ]);
      expect(tally.countOf(RiderStatusBucket.completed), 1);
      expect(tally.countOf(RiderStatusBucket.failed), 0);
      expect(tally.countOf(RiderStatusBucket.cancelled), 1);
      expect(tally.countOf(RiderStatusBucket.inProgress), 1);
    });
  });

  group('StopTarget.addressLine (F47)', () {
    test('a delivery row names the dropoff, not the origin', () {
      final line = _delivery(status: 'out_for_delivery').target.addressLine;
      expect(line, 'Deliver to: Governor Halili Ave, Bulacan');
      expect(line, isNot(contains('Imus')));
    });

    test('a pickup row names the pickup address', () {
      final line = _delivery(
        status: 'out_for_pickup',
        stopType: 'pickup',
      ).target.addressLine;
      expect(line, 'Pick up from: Imus, Cavite');
    });

    test('the stop own address wins over the order endpoint', () {
      final line = _delivery(
        status: 'out_for_delivery',
        stopAddress: '12 Rizal St, Malolos',
      ).target.addressLine;
      expect(line, 'Deliver to: 12 Rizal St, Malolos');
    });

    test('a missing address renders a dash rather than a bare verb', () {
      const target = StopTarget(
        kind: StopKind.delivery,
        name: 'Liza Mendoza',
        address: '   ',
      );
      expect(target.addressLine, 'Deliver to: —');
    });
  });
}
