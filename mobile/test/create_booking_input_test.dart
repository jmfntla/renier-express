import 'package:flutter_test/flutter_test.dart';
import 'package:renier_express/models/app_models.dart';

void main() {
  test(
    'intraday payload includes the independently selected delivery date',
    () {
      final deliveryDate = DateTime(2026, 9, 10);
      final input = CreateBookingInput(
        pickupAddress: 'Pickup',
        pickupLat: 14.55,
        pickupLng: 121.045,
        dropoffAddress: 'Delivery',
        dropoffLat: 14.56,
        dropoffLng: 121.05,
        recipientName: 'Ana',
        recipientContact: '09170000009',
        preferredPickupDate: DateTime(2026, 9, 8),
        preferredDeliveryDate: deliveryDate,
        itemDescription: 'Box',
      );

      expect(
        input.toIntradayJson()['preferredDeliveryDate'],
        deliveryDate.toIso8601String(),
      );
    },
  );
}
