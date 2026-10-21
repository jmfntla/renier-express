import 'package:flutter_test/flutter_test.dart';
import 'package:renier_express/models/app_models.dart';

void main() {
  test('all booking statuses use sentence case', () {
    const labels = {
      'order_placed': 'Order placed',
      'confirmed': 'Confirmed',
      'batched': 'Batched',
      'assigned': 'Assigned',
      'out_for_pickup': 'Out for pickup',
      'picked_up': 'Picked up',
      'in_transit': 'In transit',
      'arrived_at_hub': 'Arrived at hub',
      'out_for_delivery': 'Out for delivery',
      'failed_attempt': 'Failed attempt',
      'delivered': 'Delivered',
      'cancelled': 'Cancelled',
      'returned_to_sender': 'Returned to sender',
    };
    for (final entry in labels.entries) {
      expect(formatStatusLabel(entry.key), entry.value);
    }
  });

  test('served and fallback batch status labels use sentence case', () {
    for (final label in <String?>['In Progress', null]) {
      final payload = {
        'id': 'batch-1',
        'assignedHub': 'makati',
        'batchDate': '2026-10-02',
        'status': 'active',
        'statusLabel': label,
      };
      expect(BatchSummary.fromJson(payload).displayStatus, 'In progress');
      expect(BatchDetail.fromJson(payload).displayStatus, 'In progress');
    }
  });

  test('status formatting handles empty, mixed-case, and unknown values', () {
    expect(formatStatusLabel(''), '');
    expect(formatStatusLabel('___'), '');
    expect(formatStatusLabel('OUT_FOR_DELIVERY'), 'Out for delivery');
    expect(formatStatusLabel('Awaiting_Review'), 'Awaiting review');
    expect(formatStatusLabel('partially_collected'), 'Partially collected');
  });
}
