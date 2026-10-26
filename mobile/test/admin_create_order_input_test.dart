import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:renier_express/models/app_models.dart';

void main() {
  for (final measurements in [
    (length: 0.1, width: 0.1, height: 0.1, weight: 0.01),
    (length: 30.25, width: 20.5, height: 15.75, weight: 1.23),
    (length: 100.0, width: 100.0, height: 100.0, weight: 2.0),
  ]) {
    test('admin parcel measurements serialize as member API numbers: '
        '$measurements', () {
      final input = AdminCreateOrderInput(
        senderName: 'Juan Dela Cruz',
        senderContact: '09171234567',
        pickupAddress: 'Pickup',
        pickupLat: 14.55,
        pickupLng: 121.045,
        dropoffAddress: 'Delivery',
        dropoffLat: 14.56,
        dropoffLng: 121.05,
        recipientName: 'Maria Santos',
        recipientContact: '09181234567',
        preferredPickupDate: DateTime(2026, 10, 23),
        preferredDeliveryDate: DateTime(2026, 10, 24),
        itemDescription: 'Boxed cars',
        itemLengthCm: measurements.length,
        itemWidthCm: measurements.width,
        itemHeightCm: measurements.height,
        itemWeightKg: measurements.weight,
      );
      final payload = jsonDecode(jsonEncode(input.toJson())) as Map;
      final memberMeasurements = ItemHandling(
        lengthCm: measurements.length,
        widthCm: measurements.width,
        heightCm: measurements.height,
        weightKg: measurements.weight,
      ).toJson();

      for (final key in [
        'itemLengthCm',
        'itemWidthCm',
        'itemHeightCm',
        'itemWeightKg',
      ]) {
        expect(payload.containsKey(key), isTrue, reason: key);
        expect(payload[key], isA<num>(), reason: key);
        expect(payload[key], memberMeasurements[key], reason: key);
      }
    });
  }
}
