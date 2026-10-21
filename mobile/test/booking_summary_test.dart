import 'package:flutter_test/flutter_test.dart';
import 'package:renier_express/models/app_models.dart';

const _payload = {
  'id': 'booking-1',
  'referenceCode': 'REF-1',
  'recipientName': 'Recipient',
  'preferredPickupDate': '2026-10-02',
  'preferredDeliveryDate': '2026-10-02',
  'currentStatus': 'order_placed',
};

void main() {
  test('booking summary reads the same-day deadline and cached ETA', () {
    final booking = BookingSummary.fromJson({
      ..._payload,
      'intradayExpiresAt': '2026-10-02T02:30:00Z',
      'estimatedDeliveryMinutes': 40,
      'etaComputedAt': '2026-10-02T01:45:00Z',
    });
    expect(booking.intradayExpiresAt, '2026-10-02T02:30:00Z');
    expect(booking.estimatedDeliveryMinutes, 40.0);
    expect(booking.etaComputedAt, '2026-10-02T01:45:00Z');
  });

  test('booking summary preserves fractional ETA minutes', () {
    final booking = BookingSummary.fromJson({
      ..._payload,
      'estimatedDeliveryMinutes': 40.5,
    });
    expect(booking.estimatedDeliveryMinutes, 40.5);
  });

  for (final includeNulls in [false, true]) {
    test(
      'booking summary tolerates ${includeNulls ? 'null' : 'absent'} fields',
      () {
        final booking = BookingSummary.fromJson({
          ..._payload,
          if (includeNulls) ...{
            'intradayExpiresAt': null,
            'estimatedDeliveryMinutes': null,
            'etaComputedAt': null,
          },
        });
        expect(booking.intradayExpiresAt, isNull);
        expect(booking.estimatedDeliveryMinutes, isNull);
        expect(booking.etaComputedAt, isNull);
      },
    );
  }
}
