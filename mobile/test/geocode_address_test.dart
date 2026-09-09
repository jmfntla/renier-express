import 'package:flutter_test/flutter_test.dart';
import 'package:renier_express/services/places_service.dart';

/// Regression tests for QA F33/F34: the map picker used to hand back the pin's
/// raw coordinates, and reverse geocoding used to answer with a Plus Code and
/// Tagalog place names - both of which were saved onto real bookings.
///
/// The Maps key is restricted by package name + signing SHA-1, so the live
/// geocode call cannot run here. These cover the parsing and selection logic
/// the response goes through.

Map<String, dynamic> _result(String address, List<String> types) {
  return <String, dynamic>{'formatted_address': address, 'types': types};
}

void main() {
  group('startsWithPlusCode', () {
    test('detects the Plus Codes the sweep saw', () {
      expect(startsWithPlusCode('H25F+F8R, Valero, Makati'), isTrue);
      expect(startsWithPlusCode('CW5G+WJC, Imus, Cavite'), isTrue);
      expect(startsWithPlusCode('  H25F+F8R Valero, Makati'), isTrue);
      expect(startsWithPlusCode('7Q63+2C Manila'), isTrue);
    });

    test('leaves ordinary addresses alone', () {
      expect(
        startsWithPlusCode('123 Valero St, Makati, Metro Manila'),
        isFalse,
      );
      expect(startsWithPlusCode('Governor Halili Ave, Bulacan'), isFalse);
      expect(startsWithPlusCode('Unit 4+5 Valero St, Makati'), isFalse);
      expect(startsWithPlusCode(''), isFalse);
    });

    test('only matches a Plus Code at the start of the address', () {
      expect(startsWithPlusCode('Valero, Makati H25F+F8R'), isFalse);
    });
  });

  group('looksLikeCoordinatePair', () {
    test('recognises the fallback pin the picker opens on', () {
      expect(looksLikeCoordinatePair('14.40810, 121.04150'), isTrue);
      expect(looksLikeCoordinatePair('14.4081,121.0415'), isTrue);
      expect(looksLikeCoordinatePair(' -14.4, -121.04 '), isTrue);
    });

    test('does not swallow a real address', () {
      expect(looksLikeCoordinatePair('14 Valero St, Makati'), isFalse);
      expect(looksLikeCoordinatePair('Imus, Cavite'), isFalse);
      expect(looksLikeCoordinatePair('14.40810, 121.04150, Makati'), isFalse);
    });
  });

  group('normalizePlaceNames', () {
    test('names the city the way the search path names it', () {
      expect(
        normalizePlaceNames('Valero, Makati, Kalakhang Maynila'),
        'Valero, Makati, Metro Manila',
      );
      expect(
        normalizePlaceNames('Taft Ave, Maynila, Kalakhang Maynila, Pilipinas'),
        'Taft Ave, Manila, Metro Manila, Philippines',
      );
      expect(
        normalizePlaceNames('Commonwealth Ave, Lungsod Quezon'),
        'Commonwealth Ave, Quezon City',
      );
      expect(
        normalizePlaceNames('Imus, Lalawigan ng Cavite, Timog Katagalugan'),
        'Imus, Cavite, Calabarzon',
      );
    });

    test('passes through an address that is already English', () {
      expect(
        normalizePlaceNames('Valero, Makati, Metro Manila'),
        'Valero, Makati, Metro Manila',
      );
    });

    test('does not rewrite a name that merely contains an alias', () {
      expect(
        normalizePlaceNames('Maynila Bay Cafe, Pasay'),
        'Maynila Bay Cafe, Pasay',
      );
    });
  });

  group('stripLeadingPlusCode', () {
    test('keeps what names the place', () {
      expect(
        stripLeadingPlusCode('H25F+F8R, Valero, Makati, Kalakhang Maynila'),
        'Valero, Makati, Kalakhang Maynila',
      );
      expect(stripLeadingPlusCode('CW5G+WJC, Imus, Cavite'), 'Imus, Cavite');
      expect(
        stripLeadingPlusCode('H25F+F8R Valero, Makati, Metro Manila'),
        'Valero, Makati, Metro Manila',
      );
    });

    test('gives up when nothing usable is left', () {
      expect(stripLeadingPlusCode('CW5G+WJC, Philippines'), isNull);
      expect(stripLeadingPlusCode('CW5G+WJC'), isNull);
    });

    test('returns null for an address that is not a Plus Code', () {
      expect(stripLeadingPlusCode('Valero, Makati'), isNull);
    });
  });

  group('selectGeocodedAddress', () {
    test('prefers a street address over an earlier Plus Code result', () {
      final address = selectGeocodedAddress([
        _result('H25F+F8R, Valero, Makati, Kalakhang Maynila', ['plus_code']),
        _result('123 Valero St, Makati, Kalakhang Maynila', ['street_address']),
      ]);
      expect(address, '123 Valero St, Makati, Metro Manila');
    });

    test('walks the type preference rather than taking results.first', () {
      final address = selectGeocodedAddress([
        _result('Valero St, Makati, Metro Manila', ['route']),
        _result('Alpha Tower, Makati, Metro Manila', ['premise']),
      ]);
      expect(address, 'Alpha Tower, Makati, Metro Manila');
    });

    test('falls back to a named result of an unlisted type', () {
      final address = selectGeocodedAddress([
        _result('CW5G+WJC, Imus, Cavite', ['plus_code']),
        _result('Imus, Cavite', ['locality']),
      ]);
      expect(address, 'Imus, Cavite');
    });

    test('drops the Plus Code when every candidate is one', () {
      final address = selectGeocodedAddress([
        _result('CW5G+WJC, Imus, Cavite', ['plus_code']),
      ]);
      expect(address, 'Imus, Cavite');
    });

    test('returns null when no candidate names a place', () {
      expect(
        selectGeocodedAddress([
          _result('CW5G+WJC, Philippines', ['plus_code']),
        ]),
        isNull,
      );
      expect(selectGeocodedAddress(const []), isNull);
      expect(
        selectGeocodedAddress([
          <String, dynamic>{
            'types': <String>['street_address'],
          },
        ]),
        isNull,
      );
    });
  });
}
