import 'dart:math' as math;

import 'package:flutter/services.dart';

enum WeightUnit { kg, g }

double? weightKgFrom(String text, WeightUnit unit) {
  final value = Validators.parseDecimal(text);
  if (value == null) return null;
  final kg = unit == WeightUnit.g ? value / 1000 : value;
  return double.parse(kg.toStringAsFixed(3));
}

/// One place for what counts as valid user input.
///
/// Every screen used to state its own rules, or none: the booking form checked
/// a phone number against `^09\d{9}$` while the admin's order form accepted any
/// non-empty string, and "Sender name" accepted `   ` on both because the
/// required check ran on the raw value rather than the trimmed one. The rules
/// here mirror `backend/src/common/validation/input-rules.ts` so a field that
/// passes in the app is a field the API accepts; the server still validates
/// independently, because a form is one client of the API, not its gate.
class InputRules {
  const InputRules._();

  /// `09XXXXXXXXX` — the only mobile format Philippine carriers issue.
  static final RegExp philippineMobile = RegExp(r'^09\d{9}$');

  /// Matches RegisterDto.fullName exactly: ASCII letters, with a single
  /// separator between letter groups. The DTO has no length bounds.
  static final RegExp registrationName = RegExp(
    r"^[A-Za-z]+(?:[ '-][A-Za-z]+)*$",
  );

  /// Starts with a letter; then letters, digits, spaces and the punctuation a
  /// name actually carries. Enough for "Ma. Cristina O'Brien-Santos" and for
  /// the unit and branch numbers recipients really are identified by
  /// ("Store 5", "Rm 302 Maria"), not enough for a URL or a script tag.
  static final RegExp personName = RegExp(
    r"^[A-Za-zÑñ][A-Za-zÑñ0-9 .,'#-]*[A-Za-zÑñ0-9.]$",
  );

  /// A name is letters with things attached, not digits with a letter
  /// attached. Digits are allowed in the body, so this is what still catches
  /// a phone number typed into the name field, and it rejects a "name" that
  /// is only punctuation and spacing.
  static final RegExp hasTwoLetters = RegExp(r'[A-Za-zÑñ].*[A-Za-zÑñ]');

  static const int personNameMinLength = 2;
  static const int personNameMaxLength = 100;

  static const int addressMinLength = 5;
  static const int addressMaxLength = 250;

  static const int itemDescriptionMinLength = 3;
  static const int itemDescriptionMaxLength = 500;

  static const int notesMaxLength = 300;

  /// Mirrors `REJECTION_REASON_MAX_LENGTH`. The reason is required: the
  /// applicant reads it on the rejected screen and fixes their registration
  /// from it.
  static const int rejectionReasonMaxLength = 500;

  /// Mirrors the `IsStrongPassword({minLength: 8})` on `RegisterDto` and
  /// `ResetPasswordDto`. Change-password still accepts 6 server-side; the app
  /// holds every *new* password to the one rule, because a form that lets an
  /// account settle on a weaker password than registration would is a way
  /// around registration.
  static const int passwordMinLength = 8;

  /// The RFC-permitted ceiling. Not a rule a real address runs into, which is
  /// exactly why it belongs in a formatter rather than an error message.
  static const int emailMaxLength = 254;

  /// High enough not to get in a real sender's way, low enough that a stray
  /// keypress is caught here rather than by a rider holding an impossible
  /// amount of cash.
  static const double codAmountMax = 1000000;

  static const double dimensionMaxCm = 100;
  static const double weightMaxKg = 2;

  static final RegExp email = RegExp(
    r"^[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$",
  );
}

/// Input formatters that keep impossible characters out of a field entirely,
/// so the validator is a second line rather than the only one.
class InputFormatters {
  const InputFormatters._();

  static List<TextInputFormatter> phone() => [
    FilteringTextInputFormatter.digitsOnly,
    LengthLimitingTextInputFormatter(11),
  ];

  /// Blocks the symbols a name cannot contain. Typing is where a wrong
  /// character is cheapest to reject: no error message has to appear at all.
  /// Digits pass the filter because real recipients carry them ("Store 5");
  /// a value that is *only* digits is caught by the validator, which can say
  /// why.
  static List<TextInputFormatter> personName() => [
    FilteringTextInputFormatter.allow(RegExp(r"[A-Za-zÑñ0-9 .,'#-]")),
    LengthLimitingTextInputFormatter(InputRules.personNameMaxLength),
  ];

  /// At most two decimal places and no sign — money and measurements both.
  static List<TextInputFormatter> decimal({int decimalPlaces = 2}) => [
    FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
    _DecimalTextInputFormatter(decimalPlaces: decimalPlaces),
  ];

  static List<TextInputFormatter> maxLength(int max) => [
    LengthLimitingTextInputFormatter(max),
  ];
}

/// Rejects an edit that would leave the field not parseable as a positive
/// decimal — a second dot, or a third decimal place. `FilteringTextInputFormatter`
/// alone allows "1.2.3" because it judges characters, not the value.
class _DecimalTextInputFormatter extends TextInputFormatter {
  _DecimalTextInputFormatter({required this.decimalPlaces});

  final int decimalPlaces;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text;
    if (text.isEmpty) {
      return newValue;
    }
    final pattern = RegExp(
      r'^\d*(\.\d{0,'
      '$decimalPlaces'
      r'})?$',
    );
    return pattern.hasMatch(text) ? newValue : oldValue;
  }
}

/// The five checks shared by new-password validation and its live checklist.
enum PasswordRule {
  minimumLength,
  uppercase,
  lowercase,
  number,
  symbol;

  String get label => switch (this) {
    minimumLength => 'At least ${InputRules.passwordMinLength} characters',
    uppercase => 'One uppercase letter',
    lowercase => 'One lowercase letter',
    number => 'One number',
    symbol => 'One special character',
  };

  String get errorMessage => switch (this) {
    minimumLength => label,
    uppercase => 'Add an uppercase letter',
    lowercase => 'Add a lowercase letter',
    number => 'Add a number',
    symbol => 'Add a special character',
  };

  bool isMetBy(String password) => switch (this) {
    minimumLength => password.length >= InputRules.passwordMinLength,
    uppercase => RegExp(r'[A-Z]').hasMatch(password),
    lowercase => RegExp(r'[a-z]').hasMatch(password),
    number => RegExp(r'\d').hasMatch(password),
    symbol => RegExp(r'[^A-Za-z0-9]').hasMatch(password),
  };
}

/// The validators themselves. Each returns `null` when the value is acceptable
/// and a sentence the user can act on when it is not — never a rule restated
/// ("invalid format"), always the thing to change.
class Validators {
  const Validators._();

  static String? required(String? value, {required String label}) {
    if ((value ?? '').trim().isEmpty) {
      return '$label is required';
    }
    return null;
  }

  /// Registration has a stricter DTO than booking/address contact names.
  /// Do not apply the contact-name length limits or Unicode allowances here.
  static String? registrationName(String? value, {String label = 'Full name'}) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) {
      return '$label is required';
    }
    if (!InputRules.registrationName.hasMatch(trimmed)) {
      return 'Use letters (A-Z), with single spaces, apostrophes or hyphens between letter groups.';
    }
    return null;
  }

  static String? personName(String? value, {required String label}) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) {
      return '$label is required';
    }
    if (trimmed.length < InputRules.personNameMinLength ||
        !InputRules.hasTwoLetters.hasMatch(trimmed)) {
      return '$label must contain at least ${InputRules.personNameMinLength} letters';
    }
    if (trimmed.length > InputRules.personNameMaxLength) {
      return '$label must be ${InputRules.personNameMaxLength} characters or fewer';
    }
    if (!InputRules.personName.hasMatch(trimmed)) {
      return '$label must start with a letter. Spaces, digits, apostrophes, hyphens and periods are allowed.';
    }
    return null;
  }

  static String? philippineMobile(
    String? value, {
    String label = 'Phone number',
  }) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) {
      return '$label is required';
    }
    if (trimmed.length != 11) {
      return 'Must be exactly 11 digits (e.g. 09171234567)';
    }
    if (!InputRules.philippineMobile.hasMatch(trimmed)) {
      return 'Must start with 09 and contain only numbers';
    }
    return null;
  }

  static String? email(String? value, {String label = 'Email'}) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) {
      return '$label is required';
    }
    if (trimmed.length > 254 || !InputRules.email.hasMatch(trimmed)) {
      return 'Enter a valid email address (e.g. you@example.com)';
    }
    return null;
  }

  static String? address(String? value, {required String label}) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) {
      return '$label is required';
    }
    if (trimmed.length < InputRules.addressMinLength) {
      return '$label is too short to find. Include the street and barangay.';
    }
    if (trimmed.length > InputRules.addressMaxLength) {
      return '$label must be ${InputRules.addressMaxLength} characters or fewer';
    }
    return null;
  }

  static String? itemDescription(String? value) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) {
      return 'Item description is required';
    }
    if (trimmed.length < InputRules.itemDescriptionMinLength) {
      return 'Describe the item in at least ${InputRules.itemDescriptionMinLength} characters so the rider can identify it';
    }
    if (trimmed.length > InputRules.itemDescriptionMaxLength) {
      return 'Keep the description under ${InputRules.itemDescriptionMaxLength} characters';
    }
    return null;
  }

  static String? notes(String? value, {required String label}) {
    final trimmed = (value ?? '').trim();
    if (trimmed.length > InputRules.notesMaxLength) {
      return '$label must be ${InputRules.notesMaxLength} characters or fewer';
    }
    return null;
  }

  /// Mirrors `RejectMemberDto`: present once trimmed, and within the cap.
  static String? rejectionReason(String? value) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) {
      return 'Give the reason for rejecting this registration';
    }
    if (trimmed.length > InputRules.rejectionReasonMaxLength) {
      return 'Reason must be ${InputRules.rejectionReasonMaxLength} characters or fewer';
    }
    return null;
  }

  /// A money amount that must be present and above zero.
  static String? money(
    String? value, {
    required String emptyMessage,
    double max = InputRules.codAmountMax,
  }) {
    final amount = parseDecimal(value);
    if (amount == null) {
      return emptyMessage;
    }
    if (amount <= 0) {
      return 'Amount must be more than zero';
    }
    if (amount > max) {
      return 'Amount cannot exceed ${max.toStringAsFixed(0)}';
    }
    return null;
  }

  /// Creation requires all four measurements; older order models stay nullable.
  static String? parcelMeasurement(
    String? value, {
    required String label,
    bool isWeight = false,
    WeightUnit weightUnit = WeightUnit.kg,
  }) {
    final raw = (value ?? '').trim();
    if (raw.isEmpty) return '$label is required.';
    final parsed = double.tryParse(raw);
    if (parsed == null || !parsed.isFinite) return '$label must be a number.';
    if (isWeight && weightUnit == WeightUnit.g) {
      if (!RegExp(r'^\d+$').hasMatch(raw)) return 'Weight must be a whole number of grams.';
      if (parsed < 10) return 'Weight must be at least 10 g.';
      if (parsed > 2000) return 'Weight can be at most 2000 g.';
      return null;
    }
    if (parsed <= 0) return '$label must be more than zero.';
    final minimum = isWeight ? 0.01 : 0.1;
    final unit = isWeight ? 'kg' : 'cm';
    if (parsed < minimum) return '$label must be at least $minimum $unit.';
    final max = isWeight ? InputRules.weightMaxKg : InputRules.dimensionMaxCm;
    if (parsed > max) {
      return isWeight
          ? 'Weight can be at most 2 kg.'
          : 'Each side can be at most 100 cm.';
    }
    final places = isWeight ? 3 : 2;
    final pattern = isWeight
        ? RegExp(r'^\d*(\.\d{0,3})?$')
        : RegExp(r'^\d*(\.\d{0,2})?$');
    if (!pattern.hasMatch(raw)) {
      return '$label must have at most $places decimal places.';
    }
    return null;
  }

  /// An optional measurement: blank is fine, nonsense is not.
  static String? optionalMeasurement(
    String? value, {
    required String label,
    required double max,
    required String unit,
  }) {
    final raw = (value ?? '').trim();
    if (raw.isEmpty) {
      return null;
    }
    final parsed = parseDecimal(raw);
    if (parsed == null) {
      return '$label must be a number';
    }
    if (parsed <= 0) {
      return '$label must be more than zero';
    }
    if (parsed > max) {
      return '$label cannot exceed ${max.toStringAsFixed(0)} $unit';
    }
    return null;
  }

  /// A password being *set*, not one being typed to sign in.
  ///
  /// Mirrors `RegisterDto` and `ResetPasswordDto`, which both use
  /// `IsStrongPassword({minLength: 8, ...})`. The messages name the one thing
  /// still missing rather than restating the whole rule, so a member who is
  /// three characters short is told that and not read the policy again.
  /// Nothing here trims: a space is a character a password may legitimately
  /// contain, and trimming one off would reject the password the member set.
  static String? password(String? value, {String label = 'Password'}) {
    final password = value ?? '';
    if (password.isEmpty) {
      return '$label is required';
    }
    for (final rule in PasswordRule.values) {
      if (!rule.isMetBy(password)) {
        return rule.errorMessage;
      }
    }
    return null;
  }

  /// The second box on every set-a-password form. Compared untrimmed, for the
  /// same reason [password] is: the two boxes have to hold the same string,
  /// spaces included, or the member is locked out by a space they cannot see.
  static String? confirmPassword(String? value, {required String original}) {
    final confirmation = value ?? '';
    if (confirmation.isEmpty) {
      return 'Confirm your password';
    }
    if (confirmation != original) {
      return 'Passwords do not match';
    }
    return null;
  }

  /// A password typed to sign in or to prove who you are, where the strength
  /// rules do not apply — an account set up before the rules tightened still
  /// has to be able to authenticate.
  static String? passwordPresent(String? value, {String label = 'Password'}) {
    return (value ?? '').isEmpty ? '$label is required' : null;
  }

  /// An item description that may be left blank, as the admin form allows —
  /// it substitutes its own text on submit. Same bounds as
  /// [itemDescription] once something *is* typed, so the two cannot drift.
  static String? optionalItemDescription(String? value) {
    return (value ?? '').trim().isEmpty ? null : itemDescription(value);
  }

  /// Parses a user-typed decimal, tolerating thousands separators and stray
  /// spaces. Returns null for anything that is not a finite number, including
  /// `"1.2.3"`, `"-5"` and `""`.
  static double? parseDecimal(String? value) {
    final normalized = (value ?? '').replaceAll(',', '').replaceAll(' ', '');
    if (normalized.isEmpty) {
      return null;
    }
    final parsed = double.tryParse(normalized);
    if (parsed == null || !parsed.isFinite || parsed < 0) {
      return null;
    }
    return parsed;
  }
}

/// How close two pinned points have to be before they are the same doorstep
/// rather than two addresses on the same street. Mirrors
/// `SAME_LOCATION_RADIUS_METRES` in the backend.
const double sameLocationRadiusMetres = 40;

const String sameAddressMessage =
    'Pickup and delivery addresses must be different.';

/// Collapses whitespace and punctuation so a pasted address compares the same
/// way the backend compares it.
String normalizeAddressForComparison(String value) {
  return value
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp(r'[.,]+'), '');
}

/// Metres between two WGS84 points. Equirectangular is exact enough at 40 m.
double metresBetween(double latA, double lngA, double latB, double lngB) {
  const earthRadiusM = 6371000.0;
  double toRad(double deg) => deg * math.pi / 180;
  final meanLat = toRad((latA + latB) / 2);
  final dLat = toRad(latB - latA);
  final dLng = toRad(lngB - lngA) * math.cos(meanLat);
  return math.sqrt(dLat * dLat + dLng * dLng) * earthRadiusM;
}

/// Whether a booking's pickup and drop-off name the same place.
///
/// Two independent tests, because either alone is fooled: identical text with
/// nudged pins is one address typed twice, and different text on the same pin
/// is one building described two ways.
bool isSameBookingLocation({
  required String pickupAddress,
  required double pickupLat,
  required double pickupLng,
  required String dropoffAddress,
  required double dropoffLat,
  required double dropoffLng,
}) {
  if (pickupAddress.trim().isEmpty || dropoffAddress.trim().isEmpty) {
    return false;
  }
  if (normalizeAddressForComparison(pickupAddress) ==
      normalizeAddressForComparison(dropoffAddress)) {
    return true;
  }
  return metresBetween(pickupLat, pickupLng, dropoffLat, dropoffLng) <
      sameLocationRadiusMetres;
}
