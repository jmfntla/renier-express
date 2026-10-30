import 'package:flutter_test/flutter_test.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/screens/member/booking_detail_screen.dart';

void main() {
  for (final status in ['order_placed', 'confirmed']) {
    test('member can cancel $status', () {
      expect(canCancelBooking(UserRole.member, status), isTrue);
    });
  }

  for (final status in ['batched', 'assigned', 'picked_up']) {
    test('member cannot cancel $status', () {
      expect(canCancelBooking(UserRole.member, status), isFalse);
    });
  }

  for (final role in [UserRole.admin, UserRole.rider, null]) {
    for (final status in ['order_placed', 'confirmed', 'batched', 'assigned']) {
      test('$role retains cancellation for $status', () {
        expect(canCancelBooking(role, status), isTrue);
      });
    }
    test('$role cannot cancel picked_up', () {
      expect(canCancelBooking(role, 'picked_up'), isFalse);
    });
  }
}
