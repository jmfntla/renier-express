import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/utils/philippine_time.dart';
import 'package:renier_express/utils/simulated_clock.dart';

/// The simulated clock in the staging control panel used to do nothing a
/// tester could see.
///
/// Every date in the app came from the handset: the admin dashboard's "Today",
/// every date filter, every picker default, the rider's route day. An admin
/// could jump the server three days forward, watch the panel report the new
/// date, and still see the real one on every screen.
///
/// These tests pin the two halves of the fix — the offset the backend states
/// on every response, and `philippineNow` reading it instead of
/// `DateTime.now()`.
void main() {
  tearDown(SimulatedClock.reset);

  group('SimulatedClock', () {
    test('is the device clock until a backend says otherwise', () {
      expect(SimulatedClock.isSimulated, isFalse);
      expect(SimulatedClock.label, isNull);
      expect(
        SimulatedClock.now().difference(DateTime.now()).inSeconds.abs(),
        lessThan(2),
      );
    });

    test('shifts "now" by the offset the backend reported', () {
      SimulatedClock.adoptFromHeader('259200000'); // +3 days
      expect(SimulatedClock.isSimulated, isTrue);
      expect(
        SimulatedClock.now().difference(DateTime.now()).inHours,
        inInclusiveRange(71, 72),
      );
    });

    test('reads a missing header as no drift, so a reset actually resets', () {
      // A null header means the host is not running a simulation at all. If
      // that were treated as "no information" instead, the offset would
      // survive a reset — or follow the app onto a production host.
      SimulatedClock.adoptFromHeader('86400000');
      SimulatedClock.adoptFromHeader(null);
      expect(SimulatedClock.isSimulated, isFalse);
    });

    test('ignores a header it cannot parse', () {
      SimulatedClock.adoptFromHeader('not-a-number');
      expect(SimulatedClock.offset, Duration.zero);
    });

    test('handles a clock moved backwards', () {
      SimulatedClock.adoptFromHeader('-3600000');
      expect(SimulatedClock.offset, const Duration(hours: -1));
      expect(SimulatedClock.label, '-01:00');
    });

    test('labels the drift the way the control panel does', () {
      SimulatedClock.adoptFromHeader('273600000'); // 3d 04:00
      expect(SimulatedClock.label, '+3d 04:00');
      SimulatedClock.adoptFromHeader('9000000'); // 02:30
      expect(SimulatedClock.label, '+02:30');
    });
  });

  group('philippineNow', () {
    test('follows the simulated clock, which is what the screens read', () {
      // The whole point: philippineToday feeds the admin dashboard's "Today",
      // the order and batch date filters, and every date picker's default.
      final real = philippineToday();
      SimulatedClock.adoptFromHeader('${3 * 86400000}');
      final simulated = philippineToday();

      expect(simulated.difference(real).inDays, 3);
    });
  });

  group('the header contract', () {
    test('matches the name the backend middleware sets', () {
      // Lower-case because Dio normalises header names, and matched against
      // SIMULATED_CLOCK_HEADER in
      // backend/src/common/simulation-request.middleware.ts. A rename on
      // either side silently turns the clock back into device time.
      expect(
        ApiClient.simulatedClockHeader,
        'X-Simulated-Clock-Offset-Ms'.toLowerCase(),
      );
    });

    test('is the name Dio looks up on a real response', () {
      final headers = Headers.fromMap({
        'X-Simulated-Clock-Offset-Ms': ['604800000'],
      });
      SimulatedClock.adoptFromHeader(
        headers.value(ApiClient.simulatedClockHeader),
      );
      expect(SimulatedClock.offset, const Duration(days: 7));
    });
  });
}
