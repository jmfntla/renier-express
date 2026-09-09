import 'package:flutter_test/flutter_test.dart';
import 'package:renier_express/models/app_models.dart';

/// Regression cover for F44: the route screen printed the *current stop's*
/// position under a "/ N Stops" heading above a bar bound to the *completed*
/// count, while the home screen called the same batch "0 of 4 completed".
/// `RouteProgress` is the one place those two numbers are now derived, so the
/// two screens cannot disagree again.
RouteStop _stop({
  required int sequence,
  required bool isCompleted,
  String type = 'DELIVERY',
  String orderStatus = 'assigned',
}) {
  return RouteStop(
    stopId: 'stop-$sequence',
    orderId: 'order-$sequence',
    sequence: sequence,
    type: type,
    contactName: 'Liza Mendoza',
    address: 'Makati City',
    status: isCompleted ? 'Completed' : 'Pending',
    orderStatus: orderStatus,
    referenceCode: 'RE-20260908-000$sequence',
    batchId: 'batch-1',
    scheduledDate: '2026-09-08',
    isCompleted: isCompleted,
    latitude: 14.5,
    longitude: 121.0,
  );
}

void main() {
  group('RouteProgress', () {
    test('separates the completed count from the current stop position', () {
      final progress = RouteProgress.fromStops([
        _stop(sequence: 1, isCompleted: true, type: 'PICKUP'),
        _stop(sequence: 2, isCompleted: false),
        _stop(sequence: 3, isCompleted: false),
        _stop(sequence: 4, isCompleted: false),
      ]);

      expect(progress.total, 4);
      expect(progress.completed, 1);
      expect(progress.remaining, 3);
      // The position of the stop the rider is standing on, which is one ahead
      // of the completed count -- the two numbers the old screens conflated.
      expect(progress.currentSequence, 2);
      expect(progress.currentKind, StopKind.delivery);
      expect(progress.fraction, 0.25);
      expect(progress.isComplete, isFalse);
    });

    test('binds the bar to the completed count, not the position', () {
      final progress = RouteProgress.fromStops([
        _stop(sequence: 1, isCompleted: false, type: 'PICKUP'),
        _stop(sequence: 2, isCompleted: false),
        _stop(sequence: 3, isCompleted: false),
        _stop(sequence: 4, isCompleted: false),
      ]);

      // The route screen used to render this as "1 / 4 Stops" over a bar
      // painted 100% full.
      expect(progress.currentSequence, 1);
      expect(progress.completed, 0);
      expect(progress.fraction, 0);
    });

    test('reads completion from the stop rows, ignoring order status', () {
      // F40: an order can advance past pickup while its pickup stop is still
      // open. That is a data defect for the backend to close, not something
      // this counter should paper over.
      final progress = RouteProgress.fromStops([
        _stop(
          sequence: 1,
          isCompleted: false,
          type: 'PICKUP',
          orderStatus: 'out_for_delivery',
        ),
        _stop(sequence: 2, isCompleted: false, orderStatus: 'out_for_delivery'),
      ]);

      expect(progress.completed, 0);
      expect(progress.currentSequence, 1);
    });

    test('orders unsorted stops before picking the current one', () {
      final progress = RouteProgress.fromStops([
        _stop(sequence: 3, isCompleted: false),
        _stop(sequence: 1, isCompleted: true, type: 'PICKUP'),
        _stop(sequence: 2, isCompleted: false, type: 'PICKUP'),
      ]);

      expect(progress.currentSequence, 2);
      expect(progress.currentKind, StopKind.pickup);
    });

    test('a finished batch reports complete with a full bar', () {
      final progress = RouteProgress.fromStops([
        _stop(sequence: 1, isCompleted: true, type: 'PICKUP'),
        _stop(sequence: 2, isCompleted: true),
      ]);

      expect(progress.isComplete, isTrue);
      expect(progress.remaining, 0);
      expect(progress.currentSequence, isNull);
      expect(progress.fraction, 1);
    });

    test('an empty batch is not "complete"', () {
      final progress = RouteProgress.fromStops(const <RouteStop>[]);

      expect(progress.total, 0);
      expect(progress.isComplete, isFalse);
      expect(progress.fraction, 0);
      expect(progress.remaining, 0);
    });
  });
}
