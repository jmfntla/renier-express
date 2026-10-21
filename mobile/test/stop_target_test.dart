import 'package:flutter_test/flutter_test.dart';
import 'package:renier_express/models/app_models.dart';

/// Regression tests for QA F41/F42/F43/F68: a stop used to be rendered from the
/// order's endpoints, so both stops of one order looked identical, the pickup
/// leg offered delivery actions, and the cash badge appeared twice.

RouteStop _routeStop({
  required String type,
  required String orderStatus,
  bool paymentOnDelivery = false,
}) {
  return RouteStop(
    stopId: 'stop-$type',
    orderId: 'order-1',
    sequence: 1,
    type: type,
    contactName: type == 'PICKUP' ? 'Isabel Navarro' : 'Liza Mendoza',
    address: type == 'PICKUP' ? 'Imus, Cavite' : 'Makati City',
    status: 'Pending',
    orderStatus: orderStatus,
    referenceCode: 'RE-20260908-0008',
    batchId: 'batch-1',
    scheduledDate: '2026-09-08',
    isCompleted: false,
    latitude: 14.4,
    longitude: 120.9,
    senderName: 'Isabel Navarro',
    recipientName: 'Liza Mendoza',
    paymentOnDelivery: paymentOnDelivery,
    totalCollectionAmount: paymentOnDelivery ? 3580 : null,
  );
}

BatchStopDetail _batchStop({required String type}) {
  return BatchStopDetail(
    id: 'stop-$type',
    orderId: 'order-1',
    type: type,
    scheduledDate: '2026-09-08',
    address: type == 'pickup' ? 'Imus, Cavite' : 'Makati City',
    latitude: 14.4,
    longitude: 120.9,
    contactName: type == 'pickup' ? 'Isabel Navarro' : 'Liza Mendoza',
    contactNumber: '09170000001',
    assignedHub: 'cavite',
    isCompleted: false,
    createdAt: '2026-09-08T00:00:00Z',
    senderName: 'Isabel Navarro',
    recipientName: 'Liza Mendoza',
    pickupAddress: 'Imus, Cavite',
    dropoffAddress: 'Makati City',
  );
}

void main() {
  group('StopKind', () {
    test('parses both the wire form and the route payload form', () {
      expect(StopKind.parse('pickup'), StopKind.pickup);
      expect(StopKind.parse('PICKUP'), StopKind.pickup);
      expect(StopKind.parse('delivery'), StopKind.delivery);
      expect(StopKind.parse(null), StopKind.delivery);
    });

    test('only the delivery leg collects cash', () {
      expect(StopKind.pickup.collectsCash, isFalse);
      expect(StopKind.delivery.collectsCash, isTrue);
    });
  });

  group('a stop names its own target, not the order endpoints', () {
    test('the two stops of one order do not render identically', () {
      final pickup = _batchStop(type: 'pickup').target;
      final delivery = _batchStop(type: 'delivery').target;

      expect(pickup.targetLine, 'Pick up from: Isabel Navarro');
      expect(pickup.address, 'Imus, Cavite');
      expect(delivery.targetLine, 'Deliver to: Liza Mendoza');
      expect(delivery.address, 'Makati City');
      expect(pickup.targetLine, isNot(delivery.targetLine));
    });

    test('the counterpart is context, and points the other way', () {
      expect(
        _batchStop(type: 'pickup').target.counterpartLine,
        'Then deliver to: Liza Mendoza',
      );
      expect(
        _batchStop(type: 'delivery').target.counterpartLine,
        'Picked up from: Isabel Navarro',
      );
    });

    test('a route stop reads its own contact and address', () {
      final pickup = _routeStop(
        type: 'PICKUP',
        orderStatus: 'out_for_delivery',
      ).target;
      expect(pickup.isPickup, isTrue);
      expect(pickup.name, 'Isabel Navarro');
      expect(pickup.role, 'Sender');
      expect(pickup.counterpartName, 'Liza Mendoza');
    });

    test('a rider history row falls back when the stop fields are absent', () {
      const item = RiderDeliveryItem(
        orderId: 'order-1',
        stopId: 'stop-1',
        referenceCode: 'RE-20260908-0008',
        stopType: 'pickup',
        batchDate: '2026-09-08',
        pickupAddress: 'Imus, Cavite',
        dropoffAddress: 'Makati City',
        recipientName: 'Liza Mendoza',
        status: 'out_for_delivery',
        isCompleted: true,
        earningsPhp: 50,
        senderName: 'Isabel Navarro',
      );
      expect(item.target.name, 'Isabel Navarro');
      expect(item.target.address, 'Imus, Cavite');
      expect(item.target.role, 'Sender');
    });
  });

  group('the rider action offered at a stop', () {
    test(
      'rider action captions use sentence case and preserve POD acronym',
      () {
        const labels = {
          'out_for_pickup': 'Mark out for pickup',
          'submit_pop': 'Capture proof of pickup',
          'picked_up': 'Mark picked up',
          'arrived_at_hub': 'Mark as arrived at hub',
          'out_for_delivery': 'Mark out for delivery',
          'failed_attempt': 'Mark failed attempt',
          'rescheduled': 'Reschedule delivery',
          'submit_pod': 'Capture POD & complete',
        };
        for (final entry in labels.entries) {
          expect(riderActionLabel(entry.key), entry.value);
        }
      },
    );

    test('a pickup stop never offers POD, whatever the order has done', () {
      final action = riderPrimaryAction(StopKind.pickup, 'out_for_delivery');
      expect(action, isNot('submit_pod'));
      expect(action, isNull);
    });

    test('a pickup stop out for pickup reaches the pickup-proof screen', () {
      expect(
        riderPrimaryAction(StopKind.pickup, 'out_for_pickup'),
        'submit_pop',
      );
      expect(riderActionLabel('submit_pop'), 'Capture proof of pickup');
    });

    test('a delivery stop out for delivery captures POD', () {
      expect(
        riderPrimaryAction(StopKind.delivery, 'out_for_delivery'),
        'submit_pod',
      );
      expect(riderActionLabel('submit_pod'), 'Capture POD & complete');
    });

    test('only a delivery stop offers the failed-attempt fallback', () {
      expect(
        riderSecondaryAction(StopKind.delivery, 'out_for_delivery'),
        'failed_attempt',
      );
      expect(riderSecondaryAction(StopKind.pickup, 'out_for_delivery'), isNull);
    });
  });

  group('cash to collect', () {
    test('shows on the delivery leg and not on the pickup leg', () {
      final pickup = _routeStop(
        type: 'PICKUP',
        orderStatus: 'out_for_delivery',
        paymentOnDelivery: true,
      );
      final delivery = _routeStop(
        type: 'DELIVERY',
        orderStatus: 'out_for_delivery',
        paymentOnDelivery: true,
      );
      expect(pickup.kind.collectsCash, isFalse);
      expect(delivery.kind.collectsCash, isTrue);
    });
  });
  // F40: a pickup stop whose order had already moved past pickup offered no
  // action and said only "No further rider action is available right now",
  // which read as a dead end. The four idle situations are now distinct.
  group('why a stop has no action', () {
    test('is null while an action is available', () {
      expect(
        riderStopIdleReason(
          kind: StopKind.delivery,
          orderStatus: 'out_for_delivery',
          isStopCompleted: false,
        ),
        isNull,
      );
    });

    test('a pickup whose order has moved on reads as overtaken, not idle', () {
      final reason = riderStopIdleReason(
        kind: StopKind.pickup,
        orderStatus: 'out_for_delivery',
        isStopCompleted: false,
      );
      expect(reason, RiderStopIdleReason.legOvertaken);
      expect(
        riderStopIdleMessage(reason!, StopKind.pickup, 'out_for_delivery'),
        contains('already moved past pickup'),
      );
    });

    test('a completed stop says so before anything else', () {
      expect(
        riderStopIdleReason(
          kind: StopKind.pickup,
          orderStatus: 'out_for_delivery',
          isStopCompleted: true,
        ),
        RiderStopIdleReason.stopCompleted,
      );
    });

    test('a closed order is reported as closed', () {
      expect(
        riderStopIdleReason(
          kind: StopKind.delivery,
          orderStatus: 'cancelled',
          isStopCompleted: false,
        ),
        RiderStopIdleReason.orderClosed,
      );
      expect(
        riderStopIdleReason(
          kind: StopKind.delivery,
          orderStatus: 'delivered',
          isStopCompleted: false,
        ),
        RiderStopIdleReason.orderClosed,
      );
    });

    test('a leg the order has not reached yet is waiting, not done', () {
      expect(
        riderStopIdleReason(
          kind: StopKind.delivery,
          orderStatus: 'batched',
          isStopCompleted: false,
        ),
        RiderStopIdleReason.notYetReached,
      );
    });
  });
}
