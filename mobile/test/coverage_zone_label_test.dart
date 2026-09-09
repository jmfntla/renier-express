import 'package:flutter_test/flutter_test.dart';
import 'package:renier_express/utils/coverage_zone.dart';

/// Regression test for QA F48: the rider profile rendered the raw zone ids
/// stored in `rider_profiles.coverage_zone` ("makati", "bulacan") straight into
/// the coverage chips.

void main() {
  group('coverageZoneLabel', () {
    test('maps the hub ids the seed writes', () {
      expect(coverageZoneLabel('makati'), 'Makati');
      expect(coverageZoneLabel('bulacan'), 'Bulacan');
    });

    test('maps the multi-word area-anchor ids', () {
      expect(coverageZoneLabel('makati_bgc'), 'Makati / BGC');
      expect(coverageZoneLabel('north_metro'), 'North Metro');
      expect(coverageZoneLabel('central_metro'), 'Central Metro');
      expect(coverageZoneLabel('south_metro'), 'South Metro');
    });

    test('normalizes case, hyphens and surrounding whitespace', () {
      expect(coverageZoneLabel('  Makati  '), 'Makati');
      expect(coverageZoneLabel('NORTH-METRO'), 'North Metro');
    });

    test('title-cases an id it does not know rather than showing it raw', () {
      expect(coverageZoneLabel('rizal'), 'Rizal');
      expect(coverageZoneLabel('west_metro'), 'West Metro');
    });

    test('leaves an empty id alone', () {
      expect(coverageZoneLabel(''), '');
    });
  });
}
