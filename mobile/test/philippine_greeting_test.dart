import 'package:flutter_test/flutter_test.dart';

import 'package:renier_express/utils/philippine_time.dart';

void main() {
  group('philippineGreeting', () {
    // The cut-offs the helper documents: 00:00-11:59 morning,
    // 12:00-17:59 afternoon, 18:00-23:59 evening. Both edges of each band are
    // asserted so a future tweak has to move the test with it.
    test('greets the morning from midnight to 11:59', () {
      expect(philippineGreeting(DateTime(2026, 9, 9, 0, 0)), 'Good morning');
      expect(philippineGreeting(DateTime(2026, 9, 9, 7, 34)), 'Good morning');
      expect(philippineGreeting(DateTime(2026, 9, 9, 8, 11)), 'Good morning');
      expect(philippineGreeting(DateTime(2026, 9, 9, 11, 59)), 'Good morning');
    });

    test('greets the afternoon from noon to 17:59', () {
      expect(philippineGreeting(DateTime(2026, 9, 9, 12, 0)), 'Good afternoon');
      expect(philippineGreeting(DateTime(2026, 9, 9, 15, 30)), 'Good afternoon');
      expect(philippineGreeting(DateTime(2026, 9, 9, 17, 59)), 'Good afternoon');
    });

    test('greets the evening from 18:00 to 23:59', () {
      expect(philippineGreeting(DateTime(2026, 9, 9, 18, 0)), 'Good evening');
      expect(philippineGreeting(DateTime(2026, 9, 9, 21, 5)), 'Good evening');
      expect(philippineGreeting(DateTime(2026, 9, 9, 23, 59)), 'Good evening');
    });

    test('defaults to the Philippine wall clock, not the device clock', () {
      // The screens call it with no argument, so the default has to agree with
      // the same clock the rest of the app renders ("8:21 AM PHT").
      expect(philippineGreeting(), philippineGreeting(philippineNow()));
    });
  });
}
