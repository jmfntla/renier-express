import 'package:flutter_test/flutter_test.dart';

import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/utils/validators.dart';

void main() {
  group('Validators.philippineMobile', () {
    test('accepts an 11-digit 09 number', () {
      expect(Validators.philippineMobile('09171234567'), isNull);
    });

    test('rejects the wrong length, the wrong prefix, and blanks', () {
      expect(Validators.philippineMobile('0917123456'), isNotNull);
      expect(Validators.philippineMobile('091712345678'), isNotNull);
      expect(Validators.philippineMobile('19171234567'), isNotNull);
      expect(Validators.philippineMobile('   '), isNotNull);
      expect(Validators.philippineMobile(null), isNotNull);
    });
  });

  group('Validators.personName', () {
    test('accepts Filipino names with punctuation', () {
      expect(
        Validators.personName("Ma. Cristina O'Brien-Santos", label: 'Name'),
        isNull,
      );
      expect(Validators.personName('Juan Dela Cruz', label: 'Name'), isNull);
      expect(Validators.personName('Niña Reyes', label: 'Name'), isNull);
    });

    test('rejects whitespace-only input', () {
      // The bug this guards: a required check on the raw value let "   "
      // through as a name.
      expect(Validators.personName('   ', label: 'Name'), isNotNull);
    });

    test('accepts the unit and branch numbers recipients really carry', () {
      // Banning digits outright looked stricter and only cost real recipients
      // their own names.
      expect(Validators.personName('Store 5', label: 'Name'), isNull);
      expect(Validators.personName('Rm 302 Maria', label: 'Name'), isNull);
      expect(
        Validators.personName('Juan Dela Cruz Jr.', label: 'Name'),
        isNull,
      );
    });

    test('rejects symbols, punctuation-only, and all-digit input', () {
      expect(Validators.personName('<script>', label: 'Name'), isNotNull);
      expect(Validators.personName('. - .', label: 'Name'), isNotNull);
      expect(Validators.personName('J', label: 'Name'), isNotNull);
      // The mistake the two-letter rule exists for: a phone number in the
      // name box. Digits are legal inside a name, so the pattern alone would
      // wave this through.
      expect(Validators.personName('09171234567', label: 'Name'), isNotNull);
      expect(Validators.personName('12345', label: 'Name'), isNotNull);
    });
  });

  group('Validators.registrationName', () {
    test('matches the registration DTO, including trimming and separators', () {
      for (final name in [
        'Juan Dela Cruz',
        "Cristina O'Brien-Santos",
        '  Jose Rizal  ',
        'A',
        'A' * 150,
      ]) {
        expect(Validators.registrationName(name), isNull, reason: name);
      }
    });

    test('rejects punctuation, digits, Unicode and repeated separators', () {
      for (final name in [
        'Jose P. Rizal',
        'Store 5',
        'Jose, Rizal',
        'Jose #Rizal',
        'Ni\u00f1a Reyes',
        'Jos\u00e9 Rizal',
        '\u674e',
        'Juan  Cruz',
        'Juan--Cruz',
        'Juan - Cruz',
        '-Juan',
        "Juan'",
        'Juan\nCruz',
        'Juan\tCruz',
      ]) {
        expect(Validators.registrationName(name), isNotNull, reason: name);
      }
      // Registration must tighten without changing booking/address contacts.
      expect(Validators.personName('Jose P. Rizal', label: 'Name'), isNull);
      expect(Validators.personName('Store 5', label: 'Name'), isNull);
    });

    test('requires a name and explains the accepted shape', () {
      expect(Validators.registrationName(null), 'Full name is required');
      expect(Validators.registrationName('   '), 'Full name is required');
      expect(
        Validators.registrationName('Jose P. Rizal'),
        'Use letters (A-Z), with single spaces, apostrophes or hyphens between letter groups.',
      );
    });
  });

  group('PasswordRule and Validators.password', () {
    test('exposes all five individual checks', () {
      expect(PasswordRule.values, hasLength(5));
      expect(PasswordRule.minimumLength.isMetBy('Ab1!'), isFalse);
      expect(PasswordRule.minimumLength.isMetBy('Abcdef1!'), isTrue);
      expect(PasswordRule.uppercase.isMetBy('abc'), isFalse);
      expect(PasswordRule.uppercase.isMetBy('A'), isTrue);
      expect(PasswordRule.lowercase.isMetBy('ABC'), isFalse);
      expect(PasswordRule.lowercase.isMetBy('a'), isTrue);
      expect(PasswordRule.number.isMetBy('abc'), isFalse);
      expect(PasswordRule.number.isMetBy('1'), isTrue);
      expect(PasswordRule.symbol.isMetBy('Abc123'), isFalse);
      expect(PasswordRule.symbol.isMetBy('!'), isTrue);
      expect(PasswordRule.symbol.isMetBy(' '), isTrue);
    });

    test('reports each missing rule and keeps existing password behaviour', () {
      expect(Validators.password(''), 'Password is required');
      expect(Validators.password('Ab1!'), 'At least 8 characters');
      expect(Validators.password('abcdef1!'), 'Add an uppercase letter');
      expect(Validators.password('ABCDEF1!'), 'Add a lowercase letter');
      expect(Validators.password('Abcdefg!'), 'Add a number');
      expect(Validators.password('Abcdefg1'), 'Add a special character');
      expect(Validators.password('Abcdef1!'), isNull);
      expect(Validators.password('Abcdef1 '), isNull);
      expect(Validators.passwordPresent('old'), isNull);
      expect(
        Validators.confirmPassword('Abcdef1 ', original: 'Abcdef1 '),
        isNull,
      );
      expect(
        Validators.confirmPassword('Abcdef1', original: 'Abcdef1 '),
        'Passwords do not match',
      );
    });
  });

  group('Validators.money', () {
    test('accepts a positive amount', () {
      expect(Validators.money('1500.50', emptyMessage: 'required'), isNull);
      expect(Validators.money('1,500', emptyMessage: 'required'), isNull);
    });

    test('rejects zero, blanks, junk, and amounts past the cap', () {
      expect(Validators.money('0', emptyMessage: 'required'), isNotNull);
      expect(Validators.money('', emptyMessage: 'required'), 'required');
      expect(Validators.money('12.3.4', emptyMessage: 'required'), 'required');
      expect(Validators.money('abc', emptyMessage: 'required'), 'required');
      expect(Validators.money('1000001', emptyMessage: 'required'), isNotNull);
    });
  });

  group('Validators.optionalMeasurement', () {
    test('treats a blank as undeclared rather than as an error', () {
      expect(
        Validators.optionalMeasurement(
          '',
          label: 'Length',
          max: InputRules.dimensionMaxCm,
          unit: 'cm',
        ),
        isNull,
      );
    });

    test('rejects zero, negatives and impossible sizes', () {
      String? check(String value) => Validators.optionalMeasurement(
        value,
        label: 'Length',
        max: InputRules.dimensionMaxCm,
        unit: 'cm',
      );

      expect(check('0'), isNotNull);
      expect(check('-5'), isNotNull);
      expect(check('301'), isNotNull);
      expect(check('30'), isNull);
    });
  });

  group('isSameBookingLocation', () {
    test('catches the same address typed twice, however it is spaced', () {
      expect(
        isSameBookingLocation(
          pickupAddress: '12 Rizal St., Bacoor, Cavite',
          pickupLat: 14.45,
          pickupLng: 120.95,
          dropoffAddress: '12  rizal st   Bacoor  Cavite',
          // Pins nudged far enough apart that only the text match can catch it.
          dropoffLat: 14.48,
          dropoffLng: 120.99,
        ),
        isTrue,
      );
    });

    test('catches one building described two ways, by its pin', () {
      expect(
        isSameBookingLocation(
          pickupAddress: 'Unit 4, Elm Tower',
          pickupLat: 14.5547,
          pickupLng: 121.0244,
          dropoffAddress: 'Elm Tower, Unit 4',
          dropoffLat: 14.55472,
          dropoffLng: 121.02442,
        ),
        isTrue,
      );
    });

    test('allows two genuinely different addresses', () {
      expect(
        isSameBookingLocation(
          pickupAddress: '12 Rizal St, Bacoor',
          pickupLat: 14.45,
          pickupLng: 120.95,
          dropoffAddress: '88 Aguinaldo Hwy, Imus',
          dropoffLat: 14.42,
          dropoffLng: 120.94,
        ),
        isFalse,
      );
    });

    test('says nothing while either address is still blank', () {
      expect(
        isSameBookingLocation(
          pickupAddress: '',
          pickupLat: 0,
          pickupLng: 0,
          dropoffAddress: '',
          dropoffLat: 0,
          dropoffLng: 0,
        ),
        isFalse,
      );
    });
  });

  group('ItemHandling', () {
    test('sends only what was declared', () {
      const handling = ItemHandling(isFragile: true);
      final json = handling.toJson();

      expect(json['isFragile'], isTrue);
      expect(json.containsKey('itemLengthCm'), isFalse);
      expect(json.containsKey('handlingNotes'), isFalse);
    });

    test('round-trips through the booking payload', () {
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
        preferredDeliveryDate: DateTime(2026, 9, 10),
        itemDescription: 'Box',
        handling: const ItemHandling(
          lengthCm: 30,
          widthCm: 20,
          heightCm: 15,
          weightKg: 2.5,
          isFragile: true,
          keepUpright: true,
          notes: 'Glass inside',
        ),
      );

      final json = input.toJson();
      expect(json['itemLengthCm'], 30);
      expect(json['itemWeightKg'], 2.5);
      expect(json['isFragile'], isTrue);
      expect(json['isPerishable'], isFalse);
      expect(json['keepUpright'], isTrue);
      expect(json['handlingNotes'], 'Glass inside');

      // The same-day payload carries handling too, or a same-day parcel would
      // reach the rider with none of it.
      expect(input.toIntradayJson()['isFragile'], isTrue);
    });

    test('defaults to declaring nothing', () {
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
        preferredDeliveryDate: DateTime(2026, 9, 10),
        itemDescription: 'Box',
      );

      final json = input.toJson();
      expect(json.containsKey('itemLengthCm'), isFalse);
      expect(json['isFragile'], isFalse);
      expect(ItemHandling.none.isDeclared, isFalse);
    });

    test('formats declared size and weight for display', () {
      const handling = ItemHandling(
        lengthCm: 30,
        widthCm: 20.5,
        heightCm: 15,
        weightKg: 2.50,
      );

      expect(handling.dimensionsLabel, '30 x 20.5 x 15 cm');
      expect(handling.weightLabel, '2.5 kg');
      expect(handling.isDeclared, isTrue);
    });

    test('reports undeclared dimensions as absent, not as zero', () {
      const handling = ItemHandling(lengthCm: 30, widthCm: 20);

      expect(handling.hasDimensions, isFalse);
      expect(handling.dimensionsLabel, isNull);
    });

    test('parses the handling fields off a booking detail payload', () {
      final detail = BookingDetail.fromJson({
        'id': 'order-1',
        'referenceCode': 'RE-20260911-0001',
        'currentStatus': 'confirmed',
        'itemDescription': 'Box',
        'itemLengthCm': 30,
        'itemWidthCm': 20,
        'itemHeightCm': 15,
        'itemWeightKg': 2.5,
        'isFragile': true,
        'handlingNotes': '  Glass inside  ',
        'history': <dynamic>[],
      });

      expect(detail.handling.isFragile, isTrue);
      expect(detail.handling.isPerishable, isFalse);
      expect(detail.handling.notes, 'Glass inside');
      expect(detail.handling.dimensionsLabel, '30 x 20 x 15 cm');
    });
  });
}
