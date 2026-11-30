import '../utils/coverage_zone.dart';

enum UserRole { admin, member, rider }

enum RegistrationStatus { pending, approved, rejected }

enum TimeWindowPreference { morning, afternoon, evening }

UserRole userRoleFromJson(String value) {
  switch (value) {
    case 'admin':
      return UserRole.admin;
    case 'rider':
      return UserRole.rider;
    case 'member':
    default:
      return UserRole.member;
  }
}

RegistrationStatus registrationStatusFromJson(String value) {
  switch (value) {
    case 'approved':
      return RegistrationStatus.approved;
    case 'rejected':
      return RegistrationStatus.rejected;
    case 'pending':
    default:
      return RegistrationStatus.pending;
  }
}

TimeWindowPreference? timeWindowPreferenceFromJson(String? value) {
  switch (value) {
    case 'morning':
      return TimeWindowPreference.morning;
    case 'afternoon':
      return TimeWindowPreference.afternoon;
    case 'evening':
      return TimeWindowPreference.evening;
    default:
      return null;
  }
}

String timeWindowPreferenceToJson(TimeWindowPreference? value) {
  switch (value) {
    case TimeWindowPreference.morning:
      return 'morning';
    case TimeWindowPreference.afternoon:
      return 'afternoon';
    case TimeWindowPreference.evening:
      return 'evening';
    case null:
      return '';
  }
}

class SessionUser {
  const SessionUser({
    required this.id,
    required this.email,
    required this.fullName,
    required this.role,
    required this.registrationStatus,
    required this.isActive,
    this.contactNumber,
    this.accessToken,
    this.refreshToken,
    this.expiresAt,
    this.createdAt,
    this.rejectionReason,
    this.emailVerifiedAt,
    this.pendingEmail,
    this.onboardingCompletedAt,
    this.termsAcceptanceRequired = false,
    this.currentTermsVersion,
  });

  factory SessionUser.fromProfileJson(
    Map<String, dynamic> json, {
    String? accessToken,
    String? refreshToken,
    int? expiresAt,
  }) {
    return SessionUser(
      id: json['id'] as String,
      email: json['email'] as String,
      fullName: json['fullName'] as String,
      role: userRoleFromJson(json['role'] as String),
      registrationStatus: registrationStatusFromJson(
        json['registrationStatus'] as String,
      ),
      isActive: json['isActive'] as bool? ?? true,
      contactNumber: json['contactNumber'] as String?,
      accessToken: accessToken,
      refreshToken: refreshToken,
      expiresAt: expiresAt,
      createdAt: json['createdAt'] as String?,
      rejectionReason: json['rejectionReason'] as String?,
      emailVerifiedAt: json['emailVerifiedAt'] as String?,
      pendingEmail: json['pendingEmail'] as String?,
      onboardingCompletedAt: json['onboardingCompletedAt'] as String?,
      termsAcceptanceRequired:
          json['termsAcceptanceRequired'] as bool? ?? false,
      currentTermsVersion: json['currentTermsVersion'] as String?,
    );
  }

  factory SessionUser.fromStoredJson(Map<String, dynamic> json) {
    return SessionUser(
      id: json['id'] as String,
      email: json['email'] as String,
      fullName: json['fullName'] as String,
      role: userRoleFromJson(json['role'] as String),
      registrationStatus: registrationStatusFromJson(
        json['registrationStatus'] as String,
      ),
      isActive: json['isActive'] as bool? ?? true,
      contactNumber: json['contactNumber'] as String?,
      accessToken: json['accessToken'] as String?,
      refreshToken: json['refreshToken'] as String?,
      expiresAt: json['expiresAt'] as int?,
      createdAt: json['createdAt'] as String?,
      rejectionReason: json['rejectionReason'] as String?,
      emailVerifiedAt: json['emailVerifiedAt'] as String?,
      pendingEmail: json['pendingEmail'] as String?,
      onboardingCompletedAt: json['onboardingCompletedAt'] as String?,
      termsAcceptanceRequired:
          json['termsAcceptanceRequired'] as bool? ?? false,
      currentTermsVersion: json['currentTermsVersion'] as String?,
    );
  }

  final String id;
  final String email;
  final String fullName;
  final UserRole role;
  final RegistrationStatus registrationStatus;
  final bool isActive;
  final String? contactNumber;
  final String? accessToken;
  final String? refreshToken;
  final int? expiresAt;
  final String? createdAt;
  final String? rejectionReason;

  /// When the account proved control of [email] by entering a mailed code.
  /// Null means unproven, which the app prompts about but never blocks on.
  final String? emailVerifiedAt;

  /// An address waiting on its confirmation code. [email] is still the one
  /// that signs in until that code comes back.
  final String? pendingEmail;

  /// The account's first completion; absent in sessions stored by older apps.
  final String? onboardingCompletedAt;
  final bool termsAcceptanceRequired;
  final String? currentTermsVersion;

  bool get emailVerified => emailVerifiedAt != null;

  SessionUser copyWith({
    String? id,
    String? email,
    String? fullName,
    UserRole? role,
    RegistrationStatus? registrationStatus,
    bool? isActive,
    String? contactNumber,
    String? accessToken,
    String? refreshToken,
    int? expiresAt,
    String? createdAt,
    String? rejectionReason,
    String? emailVerifiedAt,
    String? pendingEmail,
    String? onboardingCompletedAt,
    bool? termsAcceptanceRequired,
    String? currentTermsVersion,
    // `?? this.x` cannot express "back to null", and both of these genuinely
    // go back to null -- pendingEmail once a change lands or is abandoned.
    bool clearPendingEmail = false,
  }) {
    return SessionUser(
      id: id ?? this.id,
      email: email ?? this.email,
      fullName: fullName ?? this.fullName,
      role: role ?? this.role,
      registrationStatus: registrationStatus ?? this.registrationStatus,
      isActive: isActive ?? this.isActive,
      contactNumber: contactNumber ?? this.contactNumber,
      accessToken: accessToken ?? this.accessToken,
      refreshToken: refreshToken ?? this.refreshToken,
      expiresAt: expiresAt ?? this.expiresAt,
      createdAt: createdAt ?? this.createdAt,
      rejectionReason: rejectionReason ?? this.rejectionReason,
      emailVerifiedAt: emailVerifiedAt ?? this.emailVerifiedAt,
      onboardingCompletedAt:
          onboardingCompletedAt ?? this.onboardingCompletedAt,
      termsAcceptanceRequired:
          termsAcceptanceRequired ?? this.termsAcceptanceRequired,
      currentTermsVersion: currentTermsVersion ?? this.currentTermsVersion,
      pendingEmail: clearPendingEmail
          ? null
          : (pendingEmail ?? this.pendingEmail),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'email': email,
      'fullName': fullName,
      'role': switch (role) {
        UserRole.admin => 'admin',
        UserRole.member => 'member',
        UserRole.rider => 'rider',
      },
      'registrationStatus': switch (registrationStatus) {
        RegistrationStatus.pending => 'pending',
        RegistrationStatus.approved => 'approved',
        RegistrationStatus.rejected => 'rejected',
      },
      'isActive': isActive,
      'contactNumber': contactNumber,
      'accessToken': accessToken,
      'refreshToken': refreshToken,
      'expiresAt': expiresAt,
      'createdAt': createdAt,
      'rejectionReason': rejectionReason,
      'emailVerifiedAt': emailVerifiedAt,
      'pendingEmail': pendingEmail,
      'onboardingCompletedAt': onboardingCompletedAt,
      'termsAcceptanceRequired': termsAcceptanceRequired,
      'currentTermsVersion': currentTermsVersion,
    };
  }
}

class BookingSummary {
  const BookingSummary({
    required this.id,
    required this.referenceCode,
    required this.recipientName,
    required this.pickupDate,
    required this.deliveryDate,
    required this.status,
    this.senderName,
    this.pickupAddress,
    this.dropoffAddress,
    this.batchId,
    this.assignedHub,
    this.intradayExpiresAt,
    this.estimatedDeliveryMinutes,
    this.etaComputedAt,
  });

  factory BookingSummary.fromJson(Map<String, dynamic> json) {
    return BookingSummary(
      id: json['id'] as String,
      referenceCode: json['referenceCode'] as String,
      recipientName: json['recipientName'] as String,
      pickupDate: json['preferredPickupDate'] as String,
      deliveryDate: json['preferredDeliveryDate'] as String,
      status: json['currentStatus'] as String,
      senderName: json['senderName'] as String?,
      pickupAddress: json['pickupAddress'] as String?,
      dropoffAddress: json['dropoffAddress'] as String?,
      batchId: json['batchId'] as String?,
      assignedHub: json['assignedHub'] as String?,
      intradayExpiresAt: json['intradayExpiresAt'] as String?,
      estimatedDeliveryMinutes: (json['estimatedDeliveryMinutes'] as num?)
          ?.toDouble(),
      etaComputedAt: json['etaComputedAt'] as String?,
    );
  }

  final String id;
  final String referenceCode;
  final String recipientName;
  final String pickupDate;
  final String deliveryDate;
  final String status;
  final String? senderName;
  final String? pickupAddress;
  final String? dropoffAddress;
  final String? batchId;
  final String? assignedHub;
  final String? intradayExpiresAt;
  final double? estimatedDeliveryMinutes;
  final String? etaComputedAt;
}

class BookingHistoryEntry {
  const BookingHistoryEntry({
    required this.id,
    required this.toStatus,
    required this.createdAt,
    this.fromStatus,
    this.remarks,
  });

  factory BookingHistoryEntry.fromJson(Map<String, dynamic> json) {
    return BookingHistoryEntry(
      id: json['id'] as String,
      fromStatus: json['fromStatus'] as String?,
      toStatus: json['toStatus'] as String? ?? '',
      remarks: json['remarks'] as String?,
      createdAt: json['createdAt'] as String? ?? '',
    );
  }

  final String id;
  final String? fromStatus;
  final String toStatus;
  final String? remarks;
  final String createdAt;
}

class PodSummary {
  const PodSummary({
    required this.id,
    required this.photoPath,
    required this.signaturePath,
    required this.paymentStatus,
    required this.capturedAt,
    this.remarks,
    this.amountCollected,
    this.photoUrl,
    this.signatureUrl,
    this.latitude,
    this.longitude,
  });

  factory PodSummary.fromJson(Map<String, dynamic> json) {
    return PodSummary(
      id: json['id'] as String,
      photoPath: json['photoPath'] as String? ?? '',
      signaturePath: json['signaturePath'] as String? ?? '',
      paymentStatus: json['paymentStatus'] as String? ?? '',
      capturedAt: json['capturedAt'] as String? ?? '',
      remarks: json['remarks'] as String?,
      amountCollected: (json['amountCollected'] as num?)?.toDouble(),
      photoUrl: json['photoUrl'] as String?,
      signatureUrl: json['signatureUrl'] as String?,
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
    );
  }

  final String id;
  final String photoPath;
  final String signaturePath;
  final String paymentStatus;
  final String capturedAt;
  final String? remarks;
  final double? amountCollected;
  final String? photoUrl;
  final String? signatureUrl;
  final double? latitude;
  final double? longitude;

  bool get hasLocation =>
      latitude != null &&
      longitude != null &&
      (latitude!.abs() > 0.0001 || longitude!.abs() > 0.0001);
}

class PickupProofSummary {
  const PickupProofSummary({
    required this.id,
    required this.photoPath,
    required this.capturedAt,
    this.remarks,
    this.photoUrl,
  });

  factory PickupProofSummary.fromJson(Map<String, dynamic> json) {
    return PickupProofSummary(
      id: json['id'] as String,
      photoPath: json['photoPath'] as String? ?? '',
      capturedAt: json['capturedAt'] as String? ?? '',
      remarks: json['remarks'] as String?,
      photoUrl: json['photoUrl'] as String?,
    );
  }

  final String id;
  final String photoPath;
  final String capturedAt;
  final String? remarks;
  final String? photoUrl;
}

class AccountProfile {
  const AccountProfile({
    required this.id,
    required this.fullName,
    required this.email,
    required this.contactNumber,
    this.avatarUrl,
    this.avatarPath,
    this.emailVerifiedAt,
    this.pendingEmail,
    this.onboardingCompletedAt,
    this.termsAcceptanceRequired = false,
    this.currentTermsVersion,
  });

  factory AccountProfile.fromJson(Map<String, dynamic> json) {
    return AccountProfile(
      id: json['id'] as String? ?? '',
      fullName: json['fullName'] as String? ?? '',
      email: json['email'] as String? ?? '',
      contactNumber: json['contactNumber'] as String? ?? '',
      avatarUrl: json['avatarUrl'] as String?,
      avatarPath: json['avatarPath'] as String?,
      emailVerifiedAt: json['emailVerifiedAt'] as String?,
      pendingEmail: json['pendingEmail'] as String?,
      onboardingCompletedAt: json['onboardingCompletedAt'] as String?,
      termsAcceptanceRequired:
          json['termsAcceptanceRequired'] as bool? ?? false,
      currentTermsVersion: json['currentTermsVersion'] as String?,
    );
  }

  final String id;
  final String fullName;
  final String email;
  final String contactNumber;
  final String? avatarUrl;
  final String? avatarPath;
  final String? emailVerifiedAt;
  final String? pendingEmail;

  /// The account's first completion; absent in sessions stored by older apps.
  final String? onboardingCompletedAt;
  final bool termsAcceptanceRequired;
  final String? currentTermsVersion;

  bool get emailVerified => emailVerifiedAt != null;
}

class BookingRating {
  const BookingRating({required this.stars, this.comment, this.createdAt});

  factory BookingRating.fromJson(Map<String, dynamic> json) {
    return BookingRating(
      stars: (json['stars'] as num?)?.toInt() ?? 0,
      comment: json['comment'] as String?,
      createdAt: json['createdAt'] as String?,
    );
  }

  final int stars;
  final String? comment;
  final String? createdAt;
}

/// What the sender declared about the parcel itself, as opposed to where it is
/// going. Kept as one value type rather than eight loose fields because every
/// screen that shows handling shows all of it: a rider deciding how to stack a
/// bag needs the size, the weight and the flags together or not at all.
///
/// Every field is nullable or false by default. An absent dimension means "not
/// declared", which is a different fact from zero, and no screen should render
/// an undeclared parcel as a parcel measuring nothing.
class ItemHandling {
  const ItemHandling({
    this.lengthCm,
    this.widthCm,
    this.heightCm,
    this.weightKg,
    this.isFragile = false,
    this.isPerishable = false,
    this.keepUpright = false,
    this.notes,
  });

  factory ItemHandling.fromJson(Map<String, dynamic> json) {
    return ItemHandling(
      lengthCm: (json['itemLengthCm'] as num?)?.toDouble(),
      widthCm: (json['itemWidthCm'] as num?)?.toDouble(),
      heightCm: (json['itemHeightCm'] as num?)?.toDouble(),
      weightKg: (json['itemWeightKg'] as num?)?.toDouble(),
      isFragile: json['isFragile'] as bool? ?? false,
      isPerishable: json['isPerishable'] as bool? ?? false,
      keepUpright: json['keepUpright'] as bool? ?? false,
      notes: (json['handlingNotes'] as String?)?.trim().isNotEmpty == true
          ? (json['handlingNotes'] as String).trim()
          : null,
    );
  }

  static const ItemHandling none = ItemHandling();

  final double? lengthCm;
  final double? widthCm;
  final double? heightCm;
  final double? weightKg;
  final bool isFragile;
  final bool isPerishable;
  final bool keepUpright;
  final String? notes;

  bool get hasDimensions =>
      lengthCm != null && widthCm != null && heightCm != null;

  bool get hasAnyFlag => isFragile || isPerishable || keepUpright;

  /// Whether the sender declared anything at all. Screens use this to decide
  /// between showing a handling card and showing nothing, rather than showing
  /// an empty card with three dashes in it.
  bool get isDeclared =>
      hasDimensions || weightKg != null || hasAnyFlag || notes != null;

  /// `30 x 20 x 15 cm`, or null when the dimensions were not declared.
  String? get dimensionsLabel {
    if (!hasDimensions) {
      return null;
    }
    String trim(double value) {
      final rounded = value.toStringAsFixed(1);
      return rounded.endsWith('.0')
          ? rounded.substring(0, rounded.length - 2)
          : rounded;
    }

    return '${trim(lengthCm!)} x ${trim(widthCm!)} x ${trim(heightCm!)} cm';
  }

  String? get weightLabel {
    final kg = weightKg;
    if (kg == null) {
      return null;
    }
    if (kg < 1) return '${(kg * 1000).round()} g';
    final rounded = kg.toStringAsFixed(3);
    final trimmed = rounded
        .replaceAll(RegExp(r'0+$'), '')
        .replaceAll(RegExp(r'\.$'), '');
    return '$trimmed kg';
  }

  /// The declared flags as short labels, in the order a rider would act on
  /// them. Empty when nothing was flagged.
  List<String> get flagLabels => [
    if (isFragile) 'Fragile',
    if (isPerishable) 'Perishable',
    if (keepUpright) 'Keep upright',
  ];

  /// Only the fields the API accepts, and only the ones actually declared.
  /// Sending explicit nulls would be indistinguishable from clearing a value
  /// the member never set.
  Map<String, dynamic> toJson() {
    return {
      if (lengthCm != null) 'itemLengthCm': lengthCm,
      if (widthCm != null) 'itemWidthCm': widthCm,
      if (heightCm != null) 'itemHeightCm': heightCm,
      if (weightKg != null) 'itemWeightKg': weightKg,
      'isFragile': isFragile,
      'isPerishable': isPerishable,
      'keepUpright': keepUpright,
      if (notes != null && notes!.isNotEmpty) 'handlingNotes': notes,
    };
  }
}

class BookingLegEditability {
  const BookingLegEditability({this.locked = true, this.reason});

  factory BookingLegEditability.fromJson(Map<String, dynamic>? json) =>
      BookingLegEditability(
        locked: json?['locked'] != false,
        reason: json?['reason'] as String?,
      );

  final bool locked;
  final String? reason;

  String? lockedMessage(String leg) {
    if (!locked) return null;
    if (reason == 'batched') {
      return "A rider is already scheduled for this $leg, so it can't be changed.";
    }
    if (reason == 'completed') {
      return 'This $leg is already done.';
    }
    return null;
  }
}

class BookingEditability {
  const BookingEditability({
    this.pickup = const BookingLegEditability(),
    this.delivery = const BookingLegEditability(),
  });

  factory BookingEditability.fromJson(Map<String, dynamic>? json) =>
      BookingEditability(
        pickup: BookingLegEditability.fromJson(
          json?['pickup'] as Map<String, dynamic>?,
        ),
        delivery: BookingLegEditability.fromJson(
          json?['delivery'] as Map<String, dynamic>?,
        ),
      );

  final BookingLegEditability pickup;
  final BookingLegEditability delivery;
  bool get canEdit => !pickup.locked || !delivery.locked;
}

class BookingDetail {
  const BookingDetail({
    required this.id,
    required this.referenceCode,
    required this.recipientName,
    required this.recipientContact,
    required this.pickupAddress,
    required this.pickupLatitude,
    required this.pickupLongitude,
    required this.dropoffAddress,
    required this.dropoffLatitude,
    required this.dropoffLongitude,
    required this.pickupDate,
    required this.deliveryDate,
    required this.status,
    required this.itemDescription,
    required this.history,
    this.handling = ItemHandling.none,
    this.timeWindowPreference,
    this.pickupStopId,
    this.deliveryStopId,
    this.paymentOnDelivery = false,
    this.codAmount,
    this.deliveryFeeAmount,
    this.totalCollectionAmount,
    this.paymentStatus,
    this.pickupProof,
    this.pod,
    this.hasAssignedRider = false,
    this.orderedByName,
    this.orderedByContact,
    this.pickupContactName,
    this.pickupContactNumber,
    this.deliveryContactName,
    this.deliveryContactNumber,
    this.rating,
    this.canRate = false,
    this.estimatedDeliveryMinutes,
    this.etaComputedAt,
    this.etaSource,
    this.editability = const BookingEditability(),
    this.anonymizedAt,
    this.hasArchive = false,
  });

  factory BookingDetail.fromJson(Map<String, dynamic> json) {
    return BookingDetail(
      editability: BookingEditability.fromJson(
        json['editability'] as Map<String, dynamic>?,
      ),
      id: json['id'] as String,
      referenceCode: json['referenceCode'] as String? ?? '',
      recipientName: json['recipientName'] as String? ?? '',
      recipientContact: json['recipientContact'] as String? ?? '',
      pickupAddress: json['pickupAddress'] as String? ?? '',
      pickupLatitude: (json['pickupLatitude'] as num?)?.toDouble() ?? 0,
      pickupLongitude: (json['pickupLongitude'] as num?)?.toDouble() ?? 0,
      dropoffAddress: json['dropoffAddress'] as String? ?? '',
      dropoffLatitude: (json['dropoffLatitude'] as num?)?.toDouble() ?? 0,
      dropoffLongitude: (json['dropoffLongitude'] as num?)?.toDouble() ?? 0,
      pickupDate: json['preferredPickupDate'] as String? ?? '',
      deliveryDate: json['preferredDeliveryDate'] as String? ?? '',
      status: json['currentStatus'] as String? ?? '',
      itemDescription: json['itemDescription'] as String? ?? '',
      handling: ItemHandling.fromJson(json),
      timeWindowPreference: json['timeWindowPreference'] as String?,
      pickupStopId:
          (json['pickupStop'] as Map<String, dynamic>?)?['id'] as String?,
      deliveryStopId:
          (json['deliveryStop'] as Map<String, dynamic>?)?['id'] as String?,
      pickupContactName:
          (json['pickupStop'] as Map<String, dynamic>?)?['contactName']
              as String?,
      pickupContactNumber:
          (json['pickupStop'] as Map<String, dynamic>?)?['contactNumber']
              as String?,
      deliveryContactName:
          (json['deliveryStop'] as Map<String, dynamic>?)?['contactName']
              as String?,
      deliveryContactNumber:
          (json['deliveryStop'] as Map<String, dynamic>?)?['contactNumber']
              as String?,
      paymentOnDelivery: json['paymentOnDelivery'] as bool? ?? false,
      codAmount: (json['codAmount'] as num?)?.toDouble(),
      deliveryFeeAmount: (json['deliveryFeeAmount'] as num?)?.toDouble(),
      totalCollectionAmount: (json['totalCollectionAmount'] as num?)
          ?.toDouble(),
      paymentStatus: json['paymentStatus'] as String?,
      pickupProof: json['pickupProof'] is Map<String, dynamic>
          ? PickupProofSummary.fromJson(
              json['pickupProof'] as Map<String, dynamic>,
            )
          : null,
      history: ((json['history'] as List<dynamic>?) ?? const [])
          .map(
            (item) =>
                BookingHistoryEntry.fromJson(item as Map<String, dynamic>),
          )
          .toList(),
      pod: json['pod'] is Map<String, dynamic>
          ? PodSummary.fromJson(json['pod'] as Map<String, dynamic>)
          : null,
      hasAssignedRider: json['hasAssignedRider'] as bool? ?? false,
      orderedByName: json['orderedByName'] as String?,
      orderedByContact: json['orderedByContact'] as String?,
      rating: json['rating'] is Map<String, dynamic>
          ? BookingRating.fromJson(json['rating'] as Map<String, dynamic>)
          : null,
      canRate: json['canRate'] as bool? ?? false,
      estimatedDeliveryMinutes: (json['estimatedDeliveryMinutes'] as num?)
          ?.toDouble(),
      etaComputedAt: json['etaComputedAt'] as String?,
      etaSource: json['etaSource'] as String?,
      anonymizedAt: json['anonymizedAt'] as String?,
      hasArchive: json['hasArchive'] as bool? ?? false,
    );
  }

  final BookingEditability editability;

  final String id;
  final String referenceCode;
  final String recipientName;
  final String recipientContact;
  final String pickupAddress;
  final double pickupLatitude;
  final double pickupLongitude;
  final String dropoffAddress;
  final double dropoffLatitude;
  final double dropoffLongitude;
  final String pickupDate;
  final String deliveryDate;
  final String status;
  final String itemDescription;

  /// Declared size, weight and handling flags for the parcel.
  final ItemHandling handling;
  final String? timeWindowPreference;
  final String? pickupStopId;
  final String? deliveryStopId;
  final bool paymentOnDelivery;
  final double? codAmount;
  final double? deliveryFeeAmount;
  final double? totalCollectionAmount;
  final String? paymentStatus;
  final PickupProofSummary? pickupProof;
  final List<BookingHistoryEntry> history;
  final PodSummary? pod;

  /// Whether a rider is assigned. Their identity comes from the per-booking
  /// tracking call, which resolves it server-side.
  final bool hasAssignedRider;
  final String? orderedByName;
  final String? orderedByContact;
  final String? pickupContactName;
  final String? pickupContactNumber;
  final String? deliveryContactName;
  final String? deliveryContactNumber;
  final BookingRating? rating;
  final bool canRate;

  /// Cached XGBoost delivery ETA in minutes (set once the order is dispatched).
  final double? estimatedDeliveryMinutes;

  /// Timestamp anchoring the cached delivery ETA.
  final String? etaComputedAt;

  /// 'xgboost' when model-derived, 'rule_based' for the static fallback.
  final String? etaSource;

  /// When retention removed the personal text from this booking. Admin
  /// callers only; members, riders and older backends leave it null.
  final String? anonymizedAt;

  /// Whether the removed text was sealed in the encrypted archive. Admin
  /// callers only.
  final bool hasArchive;
}

/// One page of a list endpoint.
///
/// List endpoints used to return whole tables and the admin screen paged what
/// it had already downloaded; `total` is what makes a real "load more" and an
/// honest remaining count possible.
class ResultPage<T> {
  const ResultPage({
    required this.items,
    required this.total,
    required this.limit,
    required this.offset,
    required this.hasMore,
  });

  factory ResultPage.fromJson(
    Map<String, dynamic> json,
    T Function(Map<String, dynamic>) parse,
  ) {
    final rawItems = (json['items'] as List<dynamic>? ?? const []);
    return ResultPage(
      items: rawItems
          .map((item) => parse(item as Map<String, dynamic>))
          .toList(),
      total: (json['total'] as num?)?.toInt() ?? rawItems.length,
      limit: (json['limit'] as num?)?.toInt() ?? rawItems.length,
      offset: (json['offset'] as num?)?.toInt() ?? 0,
      hasMore: json['hasMore'] as bool? ?? false,
    );
  }

  const ResultPage.empty()
    : items = const [],
      total = 0,
      limit = 0,
      offset = 0,
      hasMore = false;

  final List<T> items;
  final int total;
  final int limit;
  final int offset;
  final bool hasMore;
}

/// Who is delivering an order, and where they are right now.
///
/// Replaces the bare `assignedRiderId` the booking detail used to expose: the
/// customer now sees a named person instead of a moving dot, and the rider id
/// never leaves the server, so it cannot be replayed against the fleet
/// tracking endpoint.
class DeliveryTracking {
  const DeliveryTracking({
    required this.available,
    required this.status,
    this.rider,
    this.location,
  });

  factory DeliveryTracking.fromJson(Map<String, dynamic> json) {
    final rider = json['rider'];
    final location = json['location'];
    return DeliveryTracking(
      available: json['available'] as bool? ?? false,
      status: json['status'] as String? ?? '',
      rider: rider is Map<String, dynamic>
          ? TrackedRider.fromJson(rider)
          : null,
      location: location is Map<String, dynamic>
          ? RiderLocationSnapshot.fromJson(location)
          : null,
    );
  }

  final bool available;
  final String status;
  final TrackedRider? rider;
  final RiderLocationSnapshot? location;
}

class TrackedRider {
  const TrackedRider({
    required this.firstName,
    required this.fullName,
    this.contactNumber,
    this.vehiclePlate,
    this.photoUrl,
    this.ratingAverage,
    this.ratingCount = 0,
  });

  factory TrackedRider.fromJson(Map<String, dynamic> json) {
    return TrackedRider(
      firstName: json['firstName'] as String? ?? '',
      fullName: json['fullName'] as String? ?? '',
      contactNumber: json['contactNumber'] as String?,
      vehiclePlate: json['vehiclePlate'] as String?,
      photoUrl: json['photoUrl'] as String?,
      ratingAverage: (json['ratingAverage'] as num?)?.toDouble(),
      ratingCount: (json['ratingCount'] as num?)?.toInt() ?? 0,
    );
  }

  final String firstName;
  final String fullName;
  final String? contactNumber;
  final String? vehiclePlate;
  final String? photoUrl;
  final double? ratingAverage;
  final int ratingCount;
}

class RiderLocationSnapshot {
  const RiderLocationSnapshot({
    required this.id,
    required this.riderId,
    required this.latitude,
    required this.longitude,
    required this.recordedAt,
    this.accuracy,
    this.heading,
    this.speed,
  });

  factory RiderLocationSnapshot.fromJson(Map<String, dynamic> json) {
    return RiderLocationSnapshot(
      id: json['id'] as String? ?? '',
      riderId: json['riderId'] as String? ?? '',
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0,
      recordedAt: json['recordedAt'] as String? ?? '',
      accuracy: (json['accuracy'] as num?)?.toDouble(),
      heading: (json['heading'] as num?)?.toDouble(),
      speed: (json['speed'] as num?)?.toDouble(),
    );
  }

  final String id;
  final String riderId;
  final double latitude;
  final double longitude;
  final String recordedAt;
  final double? accuracy;
  final double? heading;
  final double? speed;
}

class PendingMember {
  const PendingMember({
    required this.id,
    required this.fullName,
    required this.email,
    required this.contactNumber,
  });

  factory PendingMember.fromJson(Map<String, dynamic> json) {
    return PendingMember(
      id: json['id'] as String,
      fullName: json['fullName'] as String,
      email: json['email'] as String,
      contactNumber: json['contactNumber'] as String? ?? '',
    );
  }

  final String id;
  final String fullName;
  final String email;
  final String contactNumber;
}

class BatchSummary {
  const BatchSummary({
    required this.id,
    required this.hub,
    required this.stopCount,
    required this.status,
    required this.batchDate,
    required this.isConfirmed,
    required this.isRouteOptimized,
    this.statusLabel,
    this.batchCode,
    this.assignedRiderId,
    this.assignedRiderName,
    this.totalDistanceKm,
    this.estimatedDurationHours,
    this.pickupCount = 0,
    this.deliveryCount = 0,
    this.orderCount = 0,
    this.centroidLat,
    this.centroidLng,
  });

  factory BatchSummary.fromJson(Map<String, dynamic> json) {
    return BatchSummary(
      id: json['id'] as String,
      hub: json['assignedHub'] as String,
      stopCount: json['stopCount'] as int? ?? 0,
      status: _batchStatusFrom(json),
      statusLabel: _batchStatusLabelFrom(json),
      batchDate: json['batchDate'] as String,
      isConfirmed: json['isConfirmed'] as bool? ?? false,
      isRouteOptimized: json['isRouteOptimized'] as bool? ?? false,
      batchCode: json['batchCode'] as String?,
      assignedRiderId: json['assignedRiderId'] as String?,
      assignedRiderName: json['assignedRiderName'] as String?,
      totalDistanceKm: (json['totalDistanceKm'] as num?)?.toDouble(),
      estimatedDurationHours: (json['estimatedDurationHours'] as num?)
          ?.toDouble(),
      pickupCount: json['pickupCount'] as int? ?? 0,
      deliveryCount: json['deliveryCount'] as int? ?? 0,
      orderCount: json['orderCount'] as int? ?? 0,
      centroidLat: (json['centroidLat'] as num?)?.toDouble(),
      centroidLng: (json['centroidLng'] as num?)?.toDouble(),
    );
  }

  final String id;
  final String hub;
  final int stopCount;
  // The machine value ('draft' | 'assigned' | 'active' | 'completed') to switch
  // on; statusLabel is the one string every screen shows the user.
  final String status;
  final String? statusLabel;
  final String batchDate;
  final bool isConfirmed;
  final bool isRouteOptimized;
  final String? batchCode;
  final String? assignedRiderId;
  final String? assignedRiderName;
  final double? totalDistanceKm;
  final double? estimatedDurationHours;
  final int pickupCount;
  final int deliveryCount;
  final int orderCount;
  final double? centroidLat;
  final double? centroidLng;

  String get displayCode => batchCode ?? id;
  String get displayStatus =>
      formatStatusLabel(statusLabel ?? _batchStatusLabelFor(status));
}

class BatchGenerationResult {
  const BatchGenerationResult({
    required this.date,
    required this.batches,
    required this.unassignedStops,
  });

  factory BatchGenerationResult.fromJson(Map<String, dynamic> json) {
    return BatchGenerationResult(
      date: json['date'] as String? ?? '',
      batches: ((json['batches'] as List<dynamic>?) ?? const [])
          .map((item) => BatchSummary.fromJson(item as Map<String, dynamic>))
          .toList(),
      unassignedStops: ((json['unassignedStops'] as List<dynamic>?) ?? const [])
          .map((item) => BatchStopDetail.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }

  final String date;
  final List<BatchSummary> batches;
  final List<BatchStopDetail> unassignedStops;
  int get unassignedStopCount => unassignedStops.length;
}

class BatchStopDetail {
  const BatchStopDetail({
    required this.id,
    required this.orderId,
    required this.type,
    required this.scheduledDate,
    required this.address,
    required this.latitude,
    required this.longitude,
    required this.contactName,
    required this.contactNumber,
    required this.assignedHub,
    required this.isCompleted,
    required this.createdAt,
    this.batchId,
    this.routeSequenceIndex,
    this.riderRemarks,
    this.timeWindowPreference,
    this.referenceCode,
    this.recipientName,
    this.senderName,
    this.senderContact,
    this.orderedByName,
    this.currentStatus,
    this.pickupAddress,
    this.dropoffAddress,
    this.itemDescription,
    this.preferredPickupDate,
    this.preferredDeliveryDate,
    this.pickupBatchId,
  });

  factory BatchStopDetail.fromJson(Map<String, dynamic> json) {
    return BatchStopDetail(
      id: json['id'] as String,
      orderId: json['orderId'] as String? ?? '',
      type: json['type'] as String? ?? 'delivery',
      scheduledDate: json['scheduledDate'] as String? ?? '',
      address: json['address'] as String? ?? '',
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0,
      contactName: json['contactName'] as String? ?? '',
      contactNumber: json['contactNumber'] as String? ?? '',
      assignedHub: json['assignedHub'] as String? ?? '',
      isCompleted: json['isCompleted'] as bool? ?? false,
      createdAt: json['createdAt'] as String? ?? '',
      batchId: json['batchId'] as String?,
      routeSequenceIndex: json['routeSequenceIndex'] as int?,
      riderRemarks: json['riderRemarks'] as String?,
      timeWindowPreference: json['timeWindowPreference'] as String?,
      referenceCode: json['referenceCode'] as String?,
      recipientName: json['recipientName'] as String?,
      senderName: json['senderName'] as String?,
      senderContact: json['senderContact'] as String?,
      orderedByName: json['orderedByName'] as String?,
      currentStatus: json['currentStatus'] as String?,
      pickupAddress: json['pickupAddress'] as String?,
      dropoffAddress: json['dropoffAddress'] as String?,
      itemDescription: json['itemDescription'] as String?,
      preferredPickupDate: json['preferredPickupDate'] as String?,
      preferredDeliveryDate: json['preferredDeliveryDate'] as String?,
      pickupBatchId: json['pickupBatchId'] as String?,
    );
  }

  final String id;
  final String orderId;
  final String type;
  final String scheduledDate;
  final String address;
  final double latitude;
  final double longitude;
  final String contactName;
  final String contactNumber;
  final String assignedHub;
  final bool isCompleted;
  final String createdAt;
  final String? batchId;
  final int? routeSequenceIndex;
  final String? riderRemarks;
  final String? timeWindowPreference;
  final String? referenceCode;
  final String? recipientName;
  final String? senderName;
  final String? senderContact;
  final String? orderedByName;
  final String? currentStatus;
  final String? pickupAddress;
  final String? dropoffAddress;
  final String? itemDescription;
  final String? preferredPickupDate;
  final String? preferredDeliveryDate;

  /// For a stop waiting for a batch: the batch its order's pickup is in. Only
  /// sent by the unassigned-stop lists; a same-day delivery can only go there.
  final String? pickupBatchId;

  StopKind get kind => StopKind.parse(type);

  /// Where this stop sends the rider and who they meet there. `contactName`
  /// and `address` are the stop's own columns, so a pickup stop and a delivery
  /// stop on the same order no longer render identically.
  StopTarget get target => StopTarget(
    kind: kind,
    name: contactName,
    address: address,
    contactNumber: contactNumber,
    counterpartName: kind.isPickup ? recipientName : senderName,
    counterpartAddress: kind.isPickup ? dropoffAddress : pickupAddress,
  );
}

class BatchDetail {
  const BatchDetail({
    required this.id,
    required this.hub,
    required this.stopCount,
    required this.batchDate,
    required this.isConfirmed,
    required this.isRouteOptimized,
    required this.canEdit,
    required this.stops,
    required this.status,
    this.statusLabel,
    this.batchCode,
    this.assignedRiderId,
    this.assignedRiderName,
    this.assignedRiderCoverageZone = const [],
    this.totalDistanceKm,
    this.estimatedDurationHours,
  });

  factory BatchDetail.fromJson(Map<String, dynamic> json) {
    return BatchDetail(
      id: json['id'] as String,
      hub: json['assignedHub'] as String? ?? '',
      stopCount: json['stopCount'] as int? ?? 0,
      batchDate: json['batchDate'] as String? ?? '',
      isConfirmed: json['isConfirmed'] as bool? ?? false,
      isRouteOptimized: json['isRouteOptimized'] as bool? ?? false,
      canEdit: json['canEdit'] as bool? ?? false,
      status: _batchStatusFrom(json),
      statusLabel: _batchStatusLabelFrom(json),
      batchCode: json['batchCode'] as String?,
      assignedRiderId: json['assignedRiderId'] as String?,
      assignedRiderName: json['assignedRiderName'] as String?,
      assignedRiderCoverageZone:
          ((json['assignedRiderCoverageZone'] as List<dynamic>?) ?? const [])
              .map((zone) => zone.toString())
              .toList(),
      totalDistanceKm: (json['totalDistanceKm'] as num?)?.toDouble(),
      estimatedDurationHours: (json['estimatedDurationHours'] as num?)
          ?.toDouble(),
      stops: ((json['stops'] as List<dynamic>?) ?? const [])
          .map((item) => BatchStopDetail.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }

  final String id;
  final String hub;
  final int stopCount;
  final String batchDate;
  final bool isConfirmed;
  final bool isRouteOptimized;
  final bool canEdit;
  final List<BatchStopDetail> stops;
  final String status;
  final String? statusLabel;
  final String? batchCode;
  final String? assignedRiderId;
  final String? assignedRiderName;
  final List<String> assignedRiderCoverageZone;
  final double? totalDistanceKm;
  final double? estimatedDurationHours;

  String get displayCode => batchCode ?? id;
  String get displayStatus =>
      formatStatusLabel(statusLabel ?? _batchStatusLabelFor(status));
}

// The backend derives one status per batch and serves both halves of it. The
// flag fallback below only covers payloads from a backend that predates that,
// where the label used the list's own vocabulary and cannot be trusted.
String _batchStatusFrom(Map<String, dynamic> json) {
  final served = json['status'] as String?;
  if (served != null && served.isNotEmpty) {
    return served.toLowerCase();
  }
  if (json['isRouteOptimized'] as bool? ?? false) {
    return 'active';
  }
  if (json['isConfirmed'] as bool? ?? false) {
    return 'assigned';
  }
  return 'draft';
}

String? _batchStatusLabelFrom(Map<String, dynamic> json) {
  if (json['status'] == null) {
    return null;
  }
  // A draft can already have a rider, so the server's 'Unassigned' misleads.
  if ((json['status'] as String).toLowerCase() == 'draft') {
    return null;
  }
  return json['statusLabel'] as String?;
}

String _batchStatusLabelFor(String status) {
  return switch (status.toLowerCase()) {
    'draft' => 'Draft',
    'active' => 'In progress',
    _ => formatStatusLabel(status),
  };
}

class AdminMemberSummary {
  const AdminMemberSummary({
    required this.id,
    required this.fullName,
    required this.email,
    required this.contactNumber,
    required this.registrationStatus,
    required this.isActive,
    required this.bookingCount,
    required this.createdAt,
    this.lastBookingAt,
    this.dcphIdPhotoPath,
    this.verificationMethod,
  });

  factory AdminMemberSummary.fromJson(Map<String, dynamic> json) {
    return AdminMemberSummary(
      id: json['id'] as String,
      fullName: json['fullName'] as String? ?? '',
      email: json['email'] as String? ?? '',
      contactNumber: json['contactNumber'] as String? ?? '',
      registrationStatus: json['registrationStatus'] as String? ?? 'pending',
      isActive: json['isActive'] as bool? ?? true,
      bookingCount: json['bookingCount'] as int? ?? 0,
      createdAt: json['createdAt'] as String? ?? '',
      lastBookingAt: json['lastBookingAt'] as String?,
      dcphIdPhotoPath: json['dcphIdPhotoPath'] as String?,
      verificationMethod: json['verificationMethod'] as String?,
    );
  }

  final String id;
  final String fullName;
  final String email;
  final String contactNumber;
  final String registrationStatus;
  final bool isActive;
  final int bookingCount;
  final String createdAt;
  final String? lastBookingAt;
  final String? dcphIdPhotoPath;
  // 'dcph_id' | 'invite_code' | 'unknown'
  final String? verificationMethod;

  /// Whether the member uploaded a DCPH ID photo. The storage path is the
  /// evidence, not [verificationMethod]: the backend reports an invite code
  /// ahead of a photo, so a member can have both. An empty path is no photo.
  /// The pending queue and the review screen both read this, so they cannot
  /// disagree about whether a photo exists.
  bool get hasDcphIdPhoto => dcphIdPhotoPath?.isNotEmpty ?? false;

  /// Whether the member registered with an admin-issued invite code, which
  /// stands in for the photo. Such a member is not "missing" anything.
  bool get joinedWithInviteCode => verificationMethod == 'invite_code';
}

/// One generated invite code as the admin list shows it. `status` is decided
/// by the backend at read time ('active' | 'used' | 'expired'), so a code that
/// simply ran out its 20 minutes reports as expired without anything having
/// been written to it.
class InviteCodeSummary {
  const InviteCodeSummary({
    required this.id,
    required this.code,
    required this.status,
    required this.createdAt,
    required this.expiresAt,
    this.usedAt,
    this.createdByName,
    this.usedByName,
  });

  factory InviteCodeSummary.fromJson(Map<String, dynamic> json) {
    return InviteCodeSummary(
      id: json['id'] as String? ?? '',
      code: json['code'] as String? ?? json['token'] as String? ?? '',
      status: json['status'] as String? ?? 'active',
      createdAt: json['createdAt'] as String? ?? '',
      expiresAt: json['expiresAt'] as String? ?? '',
      usedAt: json['usedAt'] as String?,
      createdByName: json['createdByName'] as String?,
      usedByName: json['usedByName'] as String?,
    );
  }

  final String id;
  final String code;
  final String status;
  final String createdAt;
  final String expiresAt;
  final String? usedAt;
  final String? createdByName;
  final String? usedByName;

  bool get isUsed => status == 'used';
  bool get isExpired => status == 'expired';
  bool get isActive => status == 'active';
}

class AdminRiderSummary {
  const AdminRiderSummary({
    required this.id,
    required this.profileId,
    required this.fullName,
    required this.email,
    required this.contactNumber,
    required this.coverageZone,
    required this.isAvailable,
    required this.status,
    required this.currentBatchStopCount,
    required this.remainingStops,
    required this.completedToday,
    this.currentBatchId,
    this.isActive = true,
    this.vehiclePlate,
  });

  factory AdminRiderSummary.fromJson(Map<String, dynamic> json) {
    return AdminRiderSummary(
      id: json['id'] as String,
      profileId: json['profileId'] as String? ?? '',
      fullName: json['fullName'] as String? ?? '',
      email: json['email'] as String? ?? '',
      contactNumber: json['contactNumber'] as String? ?? '',
      coverageZone: ((json['coverageZone'] as List<dynamic>?) ?? const [])
          .map((zone) => zone.toString())
          .toList(),
      isAvailable: json['isAvailable'] as bool? ?? true,
      status: json['status'] as String? ?? 'available',
      currentBatchStopCount: json['currentBatchStopCount'] as int? ?? 0,
      remainingStops: json['remainingStops'] as int? ?? 0,
      completedToday: json['completedToday'] as int? ?? 0,
      currentBatchId: json['currentBatchId'] as String?,
      isActive: json['isActive'] as bool? ?? true,
      vehiclePlate: json['vehiclePlate'] as String?,
    );
  }

  /// An offline rider may be selected manually; suspension always blocks dispatch.
  bool get canReceiveBatches => isActive;

  final String id;
  final String profileId;
  final String fullName;
  final String email;
  final String contactNumber;
  final List<String> coverageZone;
  final bool isAvailable;
  final bool isActive;
  final String? vehiclePlate;
  final String status;
  final int currentBatchStopCount;
  final int remainingStops;
  final int completedToday;
  final String? currentBatchId;
}

/// What the rider actually does at one stop, and who they meet there.
///
/// An order has two endpoints, but a stop has exactly one target: at a pickup
/// stop the rider meets the *sender* at the pickup address; at a delivery stop
/// they meet the *recipient* at the dropoff address. Screens that render the
/// order's endpoints instead make every stop of an order look identical, offer
/// delivery actions at pickup stops, and show the cash-to-collect badge twice.
/// Every stop-rendering screen reads a [StopTarget] instead of picking fields
/// off the order.
enum StopKind {
  pickup,
  delivery;

  /// Accepts both the wire form (`pickup`) and the route payload's uppercased
  /// form (`PICKUP`). Anything else is treated as a delivery, which is what
  /// the backend defaults an untyped stop to.
  static StopKind parse(String? raw) =>
      (raw ?? '').trim().toLowerCase() == 'pickup'
      ? StopKind.pickup
      : StopKind.delivery;

  bool get isPickup => this == StopKind.pickup;

  /// Cash is collected from the recipient on the delivery leg only. Showing
  /// the badge on the pickup leg of the same order invites collecting twice.
  bool get collectsCash => this == StopKind.delivery;

  /// Uppercase chip label.
  String get chipLabel => isPickup ? 'PICKUP' : 'DELIVERY';

  /// Title-case name for headings.
  String get title => isPickup ? 'Pickup' : 'Delivery';

  /// Who the rider meets at this stop.
  String get contactRole => isPickup ? 'Sender' : 'Recipient';

  /// Who is at the other end of the same order.
  String get counterpartRole => isPickup ? 'Recipient' : 'Sender';

  /// Leads the stop's own target line.
  String get targetVerb => isPickup ? 'Pick up from' : 'Deliver to';

  /// Leads the counterpart line, which is context rather than a destination.
  String get counterpartVerb => isPickup ? 'Then deliver to' : 'Picked up from';
}

/// Where the rider goes for one stop and who is waiting there, plus the other
/// end of the order for context. Built by the stop models rather than by each
/// screen, so five screens cannot disagree about what a stop is.
class StopTarget {
  const StopTarget({
    required this.kind,
    required this.name,
    required this.address,
    this.contactNumber,
    this.counterpartName,
    this.counterpartAddress,
  });

  final StopKind kind;

  /// The person the rider meets at this stop.
  final String name;

  /// The address the rider travels to for this stop.
  final String address;
  final String? contactNumber;

  /// The person at the other end of the order.
  final String? counterpartName;

  /// The address at the other end of the order.
  final String? counterpartAddress;

  bool get isPickup => kind.isPickup;
  String get role => kind.contactRole;
  String get counterpartRole => kind.counterpartRole;

  /// `Deliver to: Liza Mendoza` / `Pick up from: Isabel Navarro`
  String get targetLine => '${kind.targetVerb}: ${_orDash(name)}';

  /// `Deliver to: 12 Governor Halili Ave, Bulacan` -- the one address this
  /// stop sends the rider to. A row that prints both of the order's endpoints
  /// on a single ellipsised line drops the destination, which is the half the
  /// rider is travelling to (F47).
  String get addressLine => '${kind.targetVerb}: ${_orDash(address)}';

  /// `Then deliver to: Liza Mendoza` / `Picked up from: Isabel Navarro`
  String? get counterpartLine {
    final other = counterpartName?.trim();
    if (other == null || other.isEmpty) {
      return null;
    }
    return '${kind.counterpartVerb}: $other';
  }

  static String _orDash(String value) =>
      value.trim().isEmpty ? '—' : value.trim();
}

/// The rider's next action at a stop, decided in one place from the stop's own
/// kind and the order's current status. The route card and the stop screen
/// both read this, so a card can never advertise an action ("Capture POD &
/// Complete" on a pickup stop) that the stop screen would not offer.
String? riderPrimaryAction(StopKind kind, String orderStatus) {
  if (kind.isPickup) {
    switch (orderStatus) {
      case 'assigned':
        return 'out_for_pickup';
      case 'out_for_pickup':
        return 'submit_pop';
      case 'picked_up':
      case 'in_transit':
        return 'arrived_at_hub';
    }
    return null;
  }

  switch (orderStatus) {
    case 'assigned':
    case 'in_transit':
    case 'arrived_at_hub':
      return 'out_for_delivery';
    case 'out_for_delivery':
      return 'submit_pod';
    case 'failed_attempt':
      return 'rescheduled';
  }
  return null;
}

/// The rider's optional fallback action at a stop.
String? riderSecondaryAction(StopKind kind, String orderStatus) {
  if (!kind.isPickup && orderStatus == 'out_for_delivery') {
    return 'failed_attempt';
  }
  return null;
}

/// Order statuses that mean the parcel is already in the rider's hands.
///
/// Mirrors `POST_PICKUP_STATUSES` in
/// `backend/src/common/constants/status-transitions.ts`. The backend closes an
/// outstanding pickup stop as soon as an order reaches one of these, so a
/// pickup stop that is still open while its order sits here is stale data
/// rather than work waiting to be done.
const Set<String> postPickupOrderStatuses = {
  'picked_up',
  'in_transit',
  'arrived_at_hub',
  'out_for_delivery',
  'delivered',
  'failed_attempt',
  'returned_to_sender',
};

/// Order statuses after which nothing else happens at either stop.
const Set<String> closedOrderStatuses = {
  'delivered',
  'cancelled',
  'returned_to_sender',
};

/// Why a stop offers the rider no action.
///
/// [riderPrimaryAction] returning null is not one situation but four, and the
/// stop screen used to render all of them as the same sentence ("No further
/// rider action is available right now"), which is how a completed pickup on
/// an order that had already moved on read as a dead end (F40).
enum RiderStopIdleReason {
  /// This stop's own work is done.
  stopCompleted,

  /// The order is delivered, cancelled or returned; this stop is history.
  orderClosed,

  /// The order has moved past this leg while the stop stayed open. The
  /// backend closes these on transition, so seeing one means the route has
  /// not caught up yet.
  legOvertaken,

  /// Nothing to do here yet -- the order has not reached this leg.
  notYetReached,
}

/// Explains a stop with no available action, or null when one is available.
RiderStopIdleReason? riderStopIdleReason({
  required StopKind kind,
  required String orderStatus,
  required bool isStopCompleted,
}) {
  if (riderPrimaryAction(kind, orderStatus) != null) {
    return null;
  }
  if (isStopCompleted) {
    return RiderStopIdleReason.stopCompleted;
  }
  if (closedOrderStatuses.contains(orderStatus)) {
    return RiderStopIdleReason.orderClosed;
  }
  if (kind.isPickup && postPickupOrderStatuses.contains(orderStatus)) {
    return RiderStopIdleReason.legOvertaken;
  }
  return RiderStopIdleReason.notYetReached;
}

/// One sentence a rider can act on for each [RiderStopIdleReason].
String riderStopIdleMessage(
  RiderStopIdleReason reason,
  StopKind kind,
  String orderStatus,
) {
  final status = orderStatus.trim().isEmpty
      ? 'not started'
      : formatStatusLabel(orderStatus).toLowerCase();
  switch (reason) {
    case RiderStopIdleReason.stopCompleted:
      return 'This ${kind.title.toLowerCase()} is complete. The order is $status.';
    case RiderStopIdleReason.orderClosed:
      return 'This order is $status. Nothing further is needed at this stop.';
    case RiderStopIdleReason.legOvertaken:
      return 'The order has already moved past pickup and is $status, so this '
          'pickup is done. Pull down to refresh your route.';
    case RiderStopIdleReason.notYetReached:
      return 'No action is available while this order is $status. It opens up '
          'once the earlier steps are finished.';
  }
}

/// Button copy for the actions returned by [riderPrimaryAction] and
/// [riderSecondaryAction].
String riderActionLabel(String action) {
  switch (action) {
    case 'out_for_pickup':
      return 'Mark out for pickup';
    case 'submit_pop':
      return 'Capture proof of pickup';
    case 'picked_up':
      return 'Mark picked up';
    case 'arrived_at_hub':
      return 'Mark as arrived at hub';
    case 'out_for_delivery':
      return 'Mark out for delivery';
    case 'failed_attempt':
      return 'Mark failed attempt';
    case 'rescheduled':
      return 'Reschedule delivery';
    case 'submit_pod':
      return 'Capture POD & complete';
    default:
      return formatStatusLabel(action);
  }
}

class RouteStop {
  const RouteStop({
    required this.stopId,
    required this.orderId,
    required this.sequence,
    required this.type,
    required this.contactName,
    required this.address,
    required this.status,
    required this.orderStatus,
    required this.referenceCode,
    required this.batchId,
    required this.scheduledDate,
    required this.isCompleted,
    required this.latitude,
    required this.longitude,
    this.hub,
    this.batchCode,
    this.batchDate,
    this.batchDistanceKm,
    this.batchDurationHours,
    this.contactNumber,
    this.senderName,
    this.recipientName,
    this.paymentOnDelivery = false,
    this.codAmount,
    this.deliveryFeeAmount,
    this.totalCollectionAmount,
    this.paymentStatus,
  });

  factory RouteStop.fromJson(
    Map<String, dynamic> json, {
    required String batchId,
    String? hub,
    String? batchCode,
    String? batchDate,
    double? batchDistanceKm,
    double? batchDurationHours,
  }) {
    final isCompleted = json['isCompleted'] as bool? ?? false;
    final orderStatus = json['orderStatus'] as String? ?? '';
    return RouteStop(
      stopId: json['id'] as String? ?? '',
      orderId: json['orderId'] as String? ?? '',
      sequence: (json['routeSequenceIndex'] as int? ?? 0) + 1,
      type: ((json['type'] as String?) ?? 'stop').toUpperCase(),
      contactName: json['contactName'] as String? ?? '',
      address: json['address'] as String? ?? '',
      status: isCompleted
          ? 'Completed'
          : orderStatus.isEmpty
          ? 'Pending'
          : formatStatusLabel(orderStatus),
      orderStatus: orderStatus,
      referenceCode: json['referenceCode'] as String? ?? '',
      batchId: batchId,
      scheduledDate: json['scheduledDate'] as String? ?? '',
      isCompleted: isCompleted,
      latitude: (json['latitude'] as num?)?.toDouble() ?? 0,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 0,
      hub: hub,
      batchCode: batchCode,
      batchDate: batchDate,
      batchDistanceKm: batchDistanceKm,
      batchDurationHours: batchDurationHours,
      contactNumber: json['contactNumber'] as String?,
      senderName: json['senderName'] as String?,
      recipientName: json['recipientName'] as String?,
      paymentOnDelivery: json['paymentOnDelivery'] as bool? ?? false,
      codAmount: (json['codAmount'] as num?)?.toDouble(),
      deliveryFeeAmount: (json['deliveryFeeAmount'] as num?)?.toDouble(),
      totalCollectionAmount: (json['totalCollectionAmount'] as num?)
          ?.toDouble(),
      paymentStatus: json['paymentStatus'] as String?,
    );
  }

  final String stopId;
  final String orderId;
  final int sequence;
  final String type;
  final String contactName;
  final String address;
  final String status;
  final String orderStatus;
  final String referenceCode;
  final String batchId;
  final String scheduledDate;
  final bool isCompleted;
  final double latitude;
  final double longitude;
  final String? hub;
  final String? batchCode;
  final String? batchDate;
  final double? batchDistanceKm;
  final double? batchDurationHours;

  /// The stop's own contact number: the sender's on a pickup stop, the
  /// recipient's on a delivery stop.
  final String? contactNumber;

  /// The order's sender, for context on a delivery stop.
  final String? senderName;

  /// The order's recipient, for context on a pickup stop.
  final String? recipientName;
  final bool paymentOnDelivery;
  final double? codAmount;
  final double? deliveryFeeAmount;
  final double? totalCollectionAmount;
  final String? paymentStatus;

  StopKind get kind => StopKind.parse(type);

  /// Where this stop sends the rider and who they meet there. `contactName`
  /// and `address` are the stop's own columns, written per leg when the
  /// booking is created, so they already describe the right end of the order.
  StopTarget get target => StopTarget(
    kind: kind,
    name: contactName,
    address: address,
    contactNumber: contactNumber,
    counterpartName: kind.isPickup ? recipientName : senderName,
  );
}

/// A batch's progress as the two different numbers the rider screens need:
/// how many stop rows are done, and which stop the rider is standing on.
///
/// They are not the same number and must not share a label. The route card
/// used to print the current stop's position under a "/ N Stops" heading above
/// a bar bound to the completed count, while the home card called the same
/// batch "0 of 4 completed" — three readings of one batch.
///
/// Completion is read from the stop rows only. An order can advance past
/// pickup while its pickup stop is still open; deriving completion from the
/// order status here would hide that in the UI instead of reporting it.
class RouteProgress {
  const RouteProgress({
    required this.total,
    required this.completed,
    this.currentSequence,
    this.currentKind,
  });

  factory RouteProgress.fromStops(Iterable<RouteStop> stops) {
    final sorted = [...stops]..sort((a, b) => a.sequence.compareTo(b.sequence));
    var completed = 0;
    RouteStop? current;
    for (final stop in sorted) {
      if (stop.isCompleted) {
        completed += 1;
        continue;
      }
      current ??= stop;
    }
    return RouteProgress(
      total: sorted.length,
      completed: completed,
      currentSequence: current?.sequence,
      currentKind: current?.kind,
    );
  }

  final int total;

  /// Stop rows marked completed. Every progress bar binds to this.
  final int completed;

  /// Route position of the first stop that is not done yet. A position, not a
  /// count: on an in-order route it is one higher than [completed].
  final int? currentSequence;

  /// The kind of that stop, for the "Current: Pickup stop" heading.
  final StopKind? currentKind;

  int get remaining => total - completed < 0 ? 0 : total - completed;

  bool get isComplete => total > 0 && completed >= total;

  double get fraction => total <= 0 ? 0 : (completed / total).clamp(0.0, 1.0);
}

class NotificationItem {
  const NotificationItem({
    required this.id,
    required this.title,
    required this.body,
    required this.isRead,
    required this.createdAt,
    this.data,
  });

  factory NotificationItem.fromJson(Map<String, dynamic> json) {
    return NotificationItem(
      id: json['id'] as String,
      title: json['title'] as String? ?? '',
      body: json['body'] as String? ?? '',
      isRead: json['isRead'] as bool? ?? false,
      createdAt: json['createdAt'] as String? ?? '',
      data: json['data'] is Map<String, dynamic>
          ? json['data'] as Map<String, dynamic>
          : null,
    );
  }

  final String id;
  final String title;
  final String body;
  final bool isRead;
  final String createdAt;
  final Map<String, dynamic>? data;

  NotificationItem copyWith({bool? isRead}) {
    return NotificationItem(
      id: id,
      title: title,
      body: body,
      isRead: isRead ?? this.isRead,
      createdAt: createdAt,
      data: data,
    );
  }
}

class RiderEarningsDay {
  const RiderEarningsDay({
    required this.date,
    required this.completed,
    required this.earningsPhp,
  });

  factory RiderEarningsDay.fromJson(Map<String, dynamic> json) {
    return RiderEarningsDay(
      date: json['date'] as String? ?? '',
      completed: json['completed'] as int? ?? 0,
      earningsPhp: json['earnings_php'] as int? ?? 0,
    );
  }

  final String date;
  final int completed;
  final int earningsPhp;
}

class RiderProfileSummary {
  const RiderProfileSummary({
    required this.id,
    required this.profileId,
    required this.coverageZone,
    required this.isAvailable,
    this.vehiclePlate,
    this.ratingAverage = 0,
    this.ratingCount = 0,
  });

  factory RiderProfileSummary.fromJson(Map<String, dynamic> json) {
    return RiderProfileSummary(
      id: json['id'] as String? ?? '',
      profileId: json['profileId'] as String? ?? '',
      coverageZone: ((json['coverageZone'] as List<dynamic>?) ?? const [])
          .map((item) => item.toString())
          .toList(),
      isAvailable: json['isAvailable'] as bool? ?? true,
      vehiclePlate: json['vehiclePlate'] as String?,
      ratingAverage: (json['ratingAverage'] as num?)?.toDouble() ?? 0,
      ratingCount: (json['ratingCount'] as num?)?.toInt() ?? 0,
    );
  }

  final String id;
  final String profileId;
  final List<String> coverageZone;
  final bool isAvailable;
  final String? vehiclePlate;
  final double ratingAverage;
  final int ratingCount;
}

class RiderEarningsSummary {
  const RiderEarningsSummary({
    required this.totalCompleted,
    required this.totalEarningsPhp,
    required this.todayCompleted,
    required this.todayEarningsPhp,
    required this.history,
  });

  factory RiderEarningsSummary.fromJson(Map<String, dynamic> json) {
    return RiderEarningsSummary(
      totalCompleted: json['total_completed'] as int? ?? 0,
      totalEarningsPhp: json['total_earnings_php'] as int? ?? 0,
      todayCompleted: json['today_completed'] as int? ?? 0,
      todayEarningsPhp: json['today_earnings_php'] as int? ?? 0,
      history: ((json['history'] as List<dynamic>?) ?? const [])
          .map(
            (item) => RiderEarningsDay.fromJson(item as Map<String, dynamic>),
          )
          .toList(),
    );
  }

  final int totalCompleted;
  final int totalEarningsPhp;
  final int todayCompleted;
  final int todayEarningsPhp;
  final List<RiderEarningsDay> history;
}

class RiderDeliveryHistory {
  const RiderDeliveryHistory({
    required this.total,
    required this.completed,
    required this.failed,
    required this.deliveries,
  });

  factory RiderDeliveryHistory.fromJson(Map<String, dynamic> json) {
    return RiderDeliveryHistory(
      total: json['total'] as int? ?? 0,
      completed: json['completed'] as int? ?? 0,
      failed: json['failed'] as int? ?? 0,
      deliveries: ((json['deliveries'] as List<dynamic>?) ?? const [])
          .map(
            (item) => RiderDeliveryItem.fromJson(item as Map<String, dynamic>),
          )
          .toList(),
    );
  }

  final int total;
  final int completed;
  final int failed;
  final List<RiderDeliveryItem> deliveries;
}

class RiderDeliveryItem {
  const RiderDeliveryItem({
    required this.orderId,
    required this.stopId,
    required this.referenceCode,
    required this.stopType,
    required this.batchDate,
    required this.pickupAddress,
    required this.dropoffAddress,
    required this.recipientName,
    required this.status,
    required this.isCompleted,
    required this.earningsPhp,
    this.batchId,
    this.batchCode,
    this.completedAt,
    this.scheduledDate,
    this.stopContactName,
    this.stopContactNumber,
    this.stopAddress,
    this.senderName,
    this.paymentOnDelivery = false,
    this.codAmount,
    this.deliveryFeeAmount,
    this.totalCollectionAmount,
    this.paymentStatus,
  });

  factory RiderDeliveryItem.fromJson(Map<String, dynamic> json) {
    return RiderDeliveryItem(
      orderId: json['orderId'] as String? ?? '',
      stopId: json['stopId'] as String? ?? '',
      batchId: json['batchId'] as String?,
      batchCode: json['batchCode'] as String?,
      referenceCode: json['referenceCode'] as String? ?? '',
      stopType: json['stopType'] as String? ?? 'delivery',
      batchDate: json['batchDate'] as String? ?? '',
      pickupAddress: json['pickupAddress'] as String? ?? '',
      dropoffAddress: json['dropoffAddress'] as String? ?? '',
      recipientName: json['recipientName'] as String? ?? '',
      status: json['status'] as String? ?? '',
      isCompleted: json['isCompleted'] as bool? ?? false,
      completedAt: json['completedAt'] as String?,
      scheduledDate: json['scheduledDate'] as String?,
      stopContactName: json['stopContactName'] as String?,
      stopContactNumber: json['stopContactNumber'] as String?,
      stopAddress: json['stopAddress'] as String?,
      senderName: json['senderName'] as String?,
      earningsPhp: json['earningsPhp'] as int? ?? 0,
      paymentOnDelivery: json['paymentOnDelivery'] as bool? ?? false,
      codAmount: (json['codAmount'] as num?)?.toDouble(),
      deliveryFeeAmount: (json['deliveryFeeAmount'] as num?)?.toDouble(),
      totalCollectionAmount: (json['totalCollectionAmount'] as num?)
          ?.toDouble(),
      paymentStatus: json['paymentStatus'] as String?,
    );
  }

  final String orderId;
  final String stopId;
  final String? batchId;
  final String? batchCode;
  final String referenceCode;
  final String stopType;
  final String batchDate;
  final String pickupAddress;
  final String dropoffAddress;
  final String recipientName;
  final String status;
  final bool isCompleted;
  final String? completedAt;
  final String? scheduledDate;

  /// The stop's own contact and address, which is the sender at the pickup
  /// address on a pickup stop and the recipient at the dropoff address on a
  /// delivery stop. Older payloads omit these; [target] falls back to the
  /// order-level fields so the row still renders.
  final String? stopContactName;
  final String? stopContactNumber;
  final String? stopAddress;
  final String? senderName;
  final int earningsPhp;
  final bool paymentOnDelivery;
  final double? codAmount;
  final double? deliveryFeeAmount;
  final double? totalCollectionAmount;
  final String? paymentStatus;

  StopKind get kind => StopKind.parse(stopType);

  StopTarget get target {
    final fallbackName = kind.isPickup ? (senderName ?? '') : recipientName;
    final fallbackAddress = kind.isPickup ? pickupAddress : dropoffAddress;
    return StopTarget(
      kind: kind,
      name: _firstNonEmpty(stopContactName, fallbackName),
      address: _firstNonEmpty(stopAddress, fallbackAddress),
      contactNumber: stopContactNumber,
      counterpartName: kind.isPickup ? recipientName : senderName,
      counterpartAddress: kind.isPickup ? dropoffAddress : pickupAddress,
    );
  }

  static String _firstNonEmpty(String? preferred, String fallback) {
    final value = preferred?.trim();
    return value == null || value.isEmpty ? fallback : value;
  }

  RiderStatusBucket get bucket => RiderStatusBucket.of(status);
}

/// The buckets a rider history row can be in. Every order status the history
/// payload carries lands in exactly one of them, so a card that renders all
/// four is a real partition of the list.
///
/// The history card used to show Total / Completed / Failed, which reads as a
/// partition but left every in-progress and cancelled row in no bucket at all
/// (66 total, 46 + 12 shown).
enum RiderStatusBucket {
  /// `delivered`.
  completed,

  /// `failed_attempt`, `returned_to_sender`.
  failed,

  /// `cancelled`.
  cancelled,

  /// Everything still moving: `order_placed` through `out_for_delivery`, plus
  /// `rescheduled`.
  inProgress;

  static RiderStatusBucket of(String status) {
    switch (status) {
      case 'delivered':
        return RiderStatusBucket.completed;
      case 'failed_attempt':
      case 'returned_to_sender':
        return RiderStatusBucket.failed;
      case 'cancelled':
        return RiderStatusBucket.cancelled;
    }
    return RiderStatusBucket.inProgress;
  }

  /// A row the rider has no further action on. The history screen's "Current"
  /// status filter is the complement of this.
  bool get isArchived => this != RiderStatusBucket.inProgress;
}

/// How many history rows sit in each [RiderStatusBucket]. The counts partition
/// the list, so [total] is their sum by construction.
class RiderHistoryTally {
  const RiderHistoryTally({
    required this.completed,
    required this.failed,
    required this.cancelled,
    required this.inProgress,
  });

  factory RiderHistoryTally.fromDeliveries(
    Iterable<RiderDeliveryItem> deliveries,
  ) {
    var completed = 0;
    var failed = 0;
    var cancelled = 0;
    var inProgress = 0;
    for (final delivery in deliveries) {
      switch (delivery.bucket) {
        case RiderStatusBucket.completed:
          completed += 1;
        case RiderStatusBucket.failed:
          failed += 1;
        case RiderStatusBucket.cancelled:
          cancelled += 1;
        case RiderStatusBucket.inProgress:
          inProgress += 1;
      }
    }
    return RiderHistoryTally(
      completed: completed,
      failed: failed,
      cancelled: cancelled,
      inProgress: inProgress,
    );
  }

  final int completed;
  final int failed;
  final int cancelled;
  final int inProgress;

  int get total => completed + failed + cancelled + inProgress;

  int countOf(RiderStatusBucket bucket) => switch (bucket) {
    RiderStatusBucket.completed => completed,
    RiderStatusBucket.failed => failed,
    RiderStatusBucket.cancelled => cancelled,
    RiderStatusBucket.inProgress => inProgress,
  };
}

class WeeklyVolumePoint {
  const WeeklyVolumePoint({required this.date, required this.orderCount});

  factory WeeklyVolumePoint.fromJson(Map<String, dynamic> json) {
    return WeeklyVolumePoint(
      date: json['date'] as String? ?? '',
      orderCount: json['orderCount'] as int? ?? 0,
    );
  }

  final String date;
  final int orderCount;
}

class RiderLeaderboardEntry {
  const RiderLeaderboardEntry({
    required this.riderProfileId,
    required this.riderName,
    required this.completedDeliveries,
  });

  factory RiderLeaderboardEntry.fromJson(Map<String, dynamic> json) {
    return RiderLeaderboardEntry(
      riderProfileId: json['riderProfileId'] as String? ?? '',
      riderName: json['riderName'] as String? ?? '',
      completedDeliveries: json['completedDeliveries'] as int? ?? 0,
    );
  }

  final String riderProfileId;
  final String riderName;
  final int completedDeliveries;
}

class AdminDashboardSummary {
  const AdminDashboardSummary({
    required this.totalDeliveriesToday,
    required this.activeBatches,
    required this.availableRiders,
    required this.pendingBookings,
    required this.totalOrders,
    required this.completedOrders,
    required this.inTransitOrders,
    required this.failedOrders,
    required this.ordersToday,
    required this.completedToday,
    required this.inTransitToday,
    required this.failedToday,
    required this.completionRatePercent,
    required this.trainingDataCount,
    this.weeklyVolume = const [],
    this.riderLeaderboard = const [],
    this.dateRangeFrom,
    this.dateRangeTo,
  });

  factory AdminDashboardSummary.fromJson(Map<String, dynamic> json) {
    final todaysSummary =
        json['todaysSummary'] as Map<String, dynamic>? ?? const {};
    final dateRange = json['dateRange'] as Map<String, dynamic>?;
    return AdminDashboardSummary(
      totalDeliveriesToday:
          json['totalDeliveriesToday'] as int? ??
          todaysSummary['ordersToday'] as int? ??
          0,
      activeBatches: json['activeBatches'] as int? ?? 0,
      availableRiders: json['availableRiders'] as int? ?? 0,
      pendingBookings: json['pendingBookings'] as int? ?? 0,
      totalOrders: json['totalOrders'] as int? ?? 0,
      completedOrders: json['completedOrders'] as int? ?? 0,
      inTransitOrders: json['inTransitOrders'] as int? ?? 0,
      failedOrders: json['failedOrders'] as int? ?? 0,
      ordersToday: todaysSummary['ordersToday'] as int? ?? 0,
      completedToday: todaysSummary['completedToday'] as int? ?? 0,
      inTransitToday: todaysSummary['inTransitToday'] as int? ?? 0,
      failedToday: todaysSummary['failedToday'] as int? ?? 0,
      completionRatePercent: json['completionRatePercent'] as int? ?? 0,
      trainingDataCount: json['trainingDataCount'] as int? ?? 0,
      weeklyVolume:
          (json['weeklyVolume'] as List<dynamic>?)
              ?.map(
                (e) => WeeklyVolumePoint.fromJson(e as Map<String, dynamic>),
              )
              .toList() ??
          const [],
      riderLeaderboard:
          (json['riderLeaderboard'] as List<dynamic>?)
              ?.map(
                (e) =>
                    RiderLeaderboardEntry.fromJson(e as Map<String, dynamic>),
              )
              .toList() ??
          const [],
      dateRangeFrom: dateRange?['from'] as String?,
      dateRangeTo: dateRange?['to'] as String?,
    );
  }

  final int totalDeliveriesToday;
  final int activeBatches;
  final int availableRiders;
  final int pendingBookings;
  final int totalOrders;
  final int completedOrders;
  final int inTransitOrders;
  final int failedOrders;
  final int ordersToday;
  final int completedToday;
  final int inTransitToday;
  final int failedToday;
  final int completionRatePercent;
  final int trainingDataCount;
  final List<WeeklyVolumePoint> weeklyVolume;
  final List<RiderLeaderboardEntry> riderLeaderboard;
  final String? dateRangeFrom;
  final String? dateRangeTo;
}

class RiderDailyDelivery {
  const RiderDailyDelivery({required this.date, required this.count});

  factory RiderDailyDelivery.fromJson(Map<String, dynamic> json) {
    return RiderDailyDelivery(
      date: json['date'] as String? ?? '',
      count: json['count'] as int? ?? 0,
    );
  }

  final String date;
  final int count;
}

class RiderAnalyticsSummary {
  const RiderAnalyticsSummary({
    required this.riderProfileId,
    required this.riderName,
    required this.completedDeliveries,
    required this.failedAttempts,
    required this.completionRate,
    required this.batchesAssigned,
    required this.deliveriesByDate,
    this.dateRangeFrom,
    this.dateRangeTo,
  });

  factory RiderAnalyticsSummary.fromJson(Map<String, dynamic> json) {
    final dateRange = json['dateRange'] as Map<String, dynamic>?;
    return RiderAnalyticsSummary(
      riderProfileId: json['riderProfileId'] as String? ?? '',
      riderName: json['riderName'] as String? ?? '',
      completedDeliveries: json['completedDeliveries'] as int? ?? 0,
      failedAttempts: json['failedAttempts'] as int? ?? 0,
      completionRate: json['completionRate'] as int? ?? 0,
      batchesAssigned: json['batchesAssigned'] as int? ?? 0,
      deliveriesByDate:
          (json['deliveriesByDate'] as List<dynamic>?)
              ?.map(
                (e) => RiderDailyDelivery.fromJson(e as Map<String, dynamic>),
              )
              .toList() ??
          const [],
      dateRangeFrom: dateRange?['from'] as String?,
      dateRangeTo: dateRange?['to'] as String?,
    );
  }

  final String riderProfileId;
  final String riderName;
  final int completedDeliveries;
  final int failedAttempts;
  final int completionRate;
  final int batchesAssigned;
  final List<RiderDailyDelivery> deliveriesByDate;
  final String? dateRangeFrom;
  final String? dateRangeTo;
}

class AiStatusSummary {
  const AiStatusSummary({
    required this.trainingDataCount,
    required this.daysCollected,
    required this.forecastStatus,
    this.prophetEnabled = false,
    this.prophetPhase = 'training',
    this.prophetDaysCollected = 0,
    this.prophetLastRetrain,
    this.prophetMape,
    this.prophetMae,
    this.xgboostEnabled = false,
    this.xgboostPhase = 'training',
    this.xgboostDeliveriesCollected = 0,
    this.xgboostLastRetrain,
    this.xgboostMae,
    this.xgboostWithin30,
  });

  factory AiStatusSummary.fromJson(Map<String, dynamic> json) {
    final prophet = json['prophet'] as Map<String, dynamic>? ?? {};
    final xgboost = json['xgboost'] as Map<String, dynamic>? ?? {};
    return AiStatusSummary(
      trainingDataCount:
          json['trainingDataCount'] as int? ??
          xgboost['deliveries_collected'] as int? ??
          0,
      daysCollected:
          json['daysCollected'] as int? ??
          prophet['days_collected'] as int? ??
          0,
      forecastStatus: json['forecastStatus'] as String? ?? 'training',
      prophetEnabled: prophet['enabled'] as bool? ?? false,
      prophetPhase: prophet['phase'] as String? ?? 'training',
      prophetDaysCollected: prophet['days_collected'] as int? ?? 0,
      prophetLastRetrain: prophet['last_retrain'] as String?,
      prophetMape: (prophet['mape'] as num?)?.toDouble(),
      prophetMae: (prophet['mae'] as num?)?.toDouble(),
      xgboostEnabled: xgboost['enabled'] as bool? ?? false,
      xgboostPhase: xgboost['phase'] as String? ?? 'training',
      xgboostDeliveriesCollected: xgboost['deliveries_collected'] as int? ?? 0,
      xgboostLastRetrain: xgboost['last_retrain'] as String?,
      xgboostMae: (xgboost['mae'] as num?)?.toDouble(),
      xgboostWithin30: (xgboost['within_30min_pct'] as num?)?.toDouble(),
    );
  }

  final int trainingDataCount;
  final int daysCollected;

  /// 'active' once the model is serving, 'training' while a run is genuinely
  /// under way, 'disabled' if an admin turned it off, and 'unavailable' when
  /// there is no model and nothing is building one.
  final String forecastStatus;
  final bool prophetEnabled;
  final String prophetPhase;
  final int prophetDaysCollected;
  final String? prophetLastRetrain;
  final double? prophetMape;

  /// Average forecast error in bookings per day.
  final double? prophetMae;
  final bool xgboostEnabled;
  final String xgboostPhase;
  final int xgboostDeliveriesCollected;
  final String? xgboostLastRetrain;
  final double? xgboostMae;
  final double? xgboostWithin30;
}

class CapacitySummary {
  const CapacitySummary({
    required this.date,
    required this.remainingCapacity,
    required this.totalCapacity,
    required this.usedCapacity,
  });

  factory CapacitySummary.fromJson(Map<String, dynamic> json) {
    return CapacitySummary(
      date: json['date'] as String? ?? '',
      remainingCapacity: json['remainingCapacity'] as int? ?? 0,
      totalCapacity: json['totalCapacity'] as int? ?? 0,
      usedCapacity: json['usedCapacity'] as int? ?? 0,
    );
  }

  final String date;
  final int remainingCapacity;
  final int totalCapacity;
  final int usedCapacity;
}

class ForecastDay {
  const ForecastDay({
    required this.date,
    required this.predictedBookings,
    required this.lower,
    required this.upper,
  });

  factory ForecastDay.fromJson(Map<String, dynamic> json) {
    return ForecastDay(
      date: json['date'] as String? ?? '',
      predictedBookings: (json['predicted_bookings'] as num?)?.toDouble() ?? 0,
      lower: (json['lower'] as num?)?.toDouble() ?? 0,
      upper: (json['upper'] as num?)?.toDouble() ?? 0,
    );
  }

  final String date;
  final double predictedBookings;
  final double lower;
  final double upper;
}

class ForecastSummary {
  const ForecastSummary({
    required this.available,
    required this.days,
    this.generatedAt,
    this.daysCollected,
    this.threshold,
    this.stale = false,
  });

  factory ForecastSummary.fromJson(Map<String, dynamic> json) {
    final rawDays = json['forecast'] as List<dynamic>? ?? const [];
    return ForecastSummary(
      available: json['available'] as bool? ?? false,
      days: rawDays
          .map((d) => ForecastDay.fromJson(d as Map<String, dynamic>))
          .toList(),
      generatedAt: json['generatedAt'] as String?,
      daysCollected: json['days_collected'] as int?,
      threshold: json['threshold'] as int?,
      stale: json['stale'] as bool? ?? false,
    );
  }

  final bool available;
  final List<ForecastDay> days;
  final String? generatedAt;
  final int? daysCollected;
  final int? threshold;
  final bool stale;
}

class BatchPreviewSummary {
  const BatchPreviewSummary({
    required this.date,
    required this.stopCount,
    required this.pickupCount,
    required this.deliveryCount,
    required this.orderCount,
  });

  factory BatchPreviewSummary.fromJson(Map<String, dynamic> json) {
    return BatchPreviewSummary(
      date: json['date'] as String? ?? '',
      stopCount: json['stopCount'] as int? ?? 0,
      pickupCount: json['pickupCount'] as int? ?? 0,
      deliveryCount: json['deliveryCount'] as int? ?? 0,
      orderCount: json['orderCount'] as int? ?? 0,
    );
  }

  final String date;
  final int stopCount;
  final int pickupCount;
  final int deliveryCount;
  final int orderCount;
}

String formatStatusLabel(String value) {
  final words = value
      .split('_')
      .where((part) => part.isNotEmpty)
      .join(' ')
      .trim()
      .toLowerCase();
  return words.isEmpty ? '' : '${words[0].toUpperCase()}${words.substring(1)}';
}

class CreateBookingInput {
  const CreateBookingInput({
    required this.pickupAddress,
    required this.pickupLat,
    required this.pickupLng,
    required this.dropoffAddress,
    required this.dropoffLat,
    required this.dropoffLng,
    required this.recipientName,
    required this.recipientContact,
    required this.preferredPickupDate,
    required this.preferredDeliveryDate,
    required this.itemDescription,
    this.handling = ItemHandling.none,
    this.timeWindowPreference,
    this.paymentOnDelivery = false,
    this.codAmount,
    this.deliveryFeeAmount,
  });

  final String pickupAddress;
  final double pickupLat;
  final double pickupLng;
  final String dropoffAddress;
  final double dropoffLat;
  final double dropoffLng;
  final String recipientName;
  final String recipientContact;
  final DateTime preferredPickupDate;
  final DateTime preferredDeliveryDate;
  final String itemDescription;

  /// Declared size, weight and handling flags. Defaults to
  /// [ItemHandling.none], so a caller that collects no handling sends nothing
  /// rather than sending zeros.
  final ItemHandling handling;
  final TimeWindowPreference? timeWindowPreference;
  final bool paymentOnDelivery;
  final double? codAmount;
  final double? deliveryFeeAmount;

  Map<String, dynamic> toJson() {
    return {
      'pickupAddress': pickupAddress,
      'pickupLat': pickupLat,
      'pickupLng': pickupLng,
      'dropoffAddress': dropoffAddress,
      'dropoffLat': dropoffLat,
      'dropoffLng': dropoffLng,
      'recipientName': recipientName,
      'recipientContact': recipientContact,
      'preferredPickupDate': preferredPickupDate.toIso8601String(),
      'preferredDeliveryDate': preferredDeliveryDate.toIso8601String(),
      'itemDescription': itemDescription,
      ...handling.toJson(),
      'paymentOnDelivery': paymentOnDelivery,
      if (codAmount != null) 'codAmount': codAmount,
      if (deliveryFeeAmount != null) 'deliveryFeeAmount': deliveryFeeAmount,
      if (timeWindowPreference != null)
        'timeWindowPreference': timeWindowPreferenceToJson(
          timeWindowPreference,
        ),
    };
  }

  Map<String, dynamic> toIntradayJson() {
    return {
      'pickupAddress': pickupAddress,
      'pickupLatitude': pickupLat,
      'pickupLongitude': pickupLng,
      'dropoffAddress': dropoffAddress,
      'dropoffLatitude': dropoffLat,
      'dropoffLongitude': dropoffLng,
      'recipientName': recipientName,
      'recipientContact': recipientContact,
      'preferredDeliveryDate': preferredDeliveryDate.toIso8601String(),
      'itemDescription': itemDescription,
      ...handling.toJson(),
      'paymentOnDelivery': paymentOnDelivery,
      if (codAmount != null) 'codAmount': codAmount,
      if (deliveryFeeAmount != null) 'deliveryFeeAmount': deliveryFeeAmount,
    };
  }
}

/// Input for admin-created manual deliveries, bypasses member booking flow.
class AdminCreateOrderInput {
  const AdminCreateOrderInput({
    required this.senderName,
    required this.senderContact,
    required this.pickupAddress,
    required this.pickupLat,
    required this.pickupLng,
    required this.dropoffAddress,
    required this.dropoffLat,
    required this.dropoffLng,
    required this.recipientName,
    required this.recipientContact,
    required this.preferredPickupDate,
    required this.preferredDeliveryDate,
    required this.itemDescription,
    required this.itemLengthCm,
    required this.itemWidthCm,
    required this.itemHeightCm,
    required this.itemWeightKg,
    this.timeWindowPreference,
    this.paymentOnDelivery = false,
    this.codAmount,
    this.deliveryFeeAmount,
  });

  final String senderName;
  final String senderContact;
  final String pickupAddress;
  final double pickupLat;
  final double pickupLng;
  final String dropoffAddress;
  final double dropoffLat;
  final double dropoffLng;
  final String recipientName;
  final String recipientContact;
  final DateTime preferredPickupDate;
  final DateTime preferredDeliveryDate;
  final String itemDescription;
  final double itemLengthCm;
  final double itemWidthCm;
  final double itemHeightCm;
  final double itemWeightKg;
  final TimeWindowPreference? timeWindowPreference;
  final bool paymentOnDelivery;
  final double? codAmount;
  final double? deliveryFeeAmount;

  Map<String, dynamic> toJson() {
    return {
      'senderName': senderName,
      'senderContact': senderContact,
      'pickupAddress': pickupAddress,
      'pickupLat': pickupLat,
      'pickupLng': pickupLng,
      'dropoffAddress': dropoffAddress,
      'dropoffLat': dropoffLat,
      'dropoffLng': dropoffLng,
      'recipientName': recipientName,
      'recipientContact': recipientContact,
      'preferredPickupDate': preferredPickupDate.toIso8601String(),
      'preferredDeliveryDate': preferredDeliveryDate.toIso8601String(),
      'itemDescription': itemDescription,
      'itemLengthCm': itemLengthCm,
      'itemWidthCm': itemWidthCm,
      'itemHeightCm': itemHeightCm,
      'itemWeightKg': itemWeightKg,
      'paymentOnDelivery': paymentOnDelivery,
      if (codAmount != null) 'codAmount': codAmount,
      if (deliveryFeeAmount != null) 'deliveryFeeAmount': deliveryFeeAmount,
      if (timeWindowPreference != null)
        'timeWindowPreference': timeWindowPreferenceToJson(
          timeWindowPreference,
        ),
    };
  }
}

/// A locally-stored address with contact info for quick booking fill-in.
class SavedAddress {
  SavedAddress({
    required this.id,
    required this.label,
    required this.personName,
    required this.contactNumber,
    required this.address,
    required this.lat,
    required this.lng,
    this.remarks,
  });

  factory SavedAddress.fromJson(Map<String, dynamic> json) {
    return SavedAddress(
      id: json['id'] as String,
      label: json['label'] as String,
      personName: json['personName'] as String,
      contactNumber: json['contactNumber'] as String,
      address: json['address'] as String,
      lat: (json['lat'] as num).toDouble(),
      lng: (json['lng'] as num).toDouble(),
      remarks: json['remarks'] as String?,
    );
  }

  final String id;
  final String label;
  final String personName;
  final String contactNumber;
  final String address;
  final double lat;
  final double lng;
  final String? remarks;

  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label,
    'personName': personName,
    'contactNumber': contactNumber,
    'address': address,
    'lat': lat,
    'lng': lng,
    if (remarks != null) 'remarks': remarks,
  };

  SavedAddress copyWith({
    String? label,
    String? personName,
    String? contactNumber,
    String? address,
    double? lat,
    double? lng,
    String? remarks,
  }) {
    return SavedAddress(
      id: id,
      label: label ?? this.label,
      personName: personName ?? this.personName,
      contactNumber: contactNumber ?? this.contactNumber,
      address: address ?? this.address,
      lat: lat ?? this.lat,
      lng: lng ?? this.lng,
      remarks: remarks ?? this.remarks,
    );
  }
}

class BusinessSettings {
  const BusinessSettings({
    required this.deliveryFeePhp,
    required this.riderCommissionPhp,
    required this.cutoffTime,
    required this.dailyCapacity,
    this.isPastCutoff = false,
    this.earliestBookablePickupDate,
    this.coverageAreas = const [],
  });

  factory BusinessSettings.fromJson(Map<String, dynamic> json) {
    return BusinessSettings(
      deliveryFeePhp: (json['deliveryFeePhp'] as num).toDouble(),
      riderCommissionPhp: (json['riderCommissionPhp'] as num).toDouble(),
      cutoffTime: json['cutoffTime'] as String,
      dailyCapacity: (json['dailyCapacity'] as num).toInt(),
      isPastCutoff: json['isPastCutoff'] as bool? ?? false,
      earliestBookablePickupDate: json['earliestBookablePickupDate'] as String?,
      coverageAreas: ((json['coverageAreas'] as List<dynamic>?) ?? const [])
          .map((item) => CoverageArea.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }

  final double deliveryFeePhp;
  final double riderCommissionPhp;
  final String cutoffTime;
  final int dailyCapacity;
  final bool isPastCutoff;

  /// Where the business delivers, as served by the backend. The client used to
  /// carry its own hardcoded copy of this list.
  final List<CoverageArea> coverageAreas;

  /// Earliest pickup date bookable right now (cutoff-aware, `YYYY-MM-DD`).
  final String? earliestBookablePickupDate;
}

class NotificationChannelPrefs {
  const NotificationChannelPrefs({required this.inApp, required this.push});

  factory NotificationChannelPrefs.fromJson(Map<String, dynamic> json) {
    return NotificationChannelPrefs(
      inApp: json['inApp'] as bool? ?? true,
      push: json['push'] as bool? ?? true,
    );
  }

  final bool inApp;
  final bool push;

  NotificationChannelPrefs copyWith({bool? inApp, bool? push}) {
    return NotificationChannelPrefs(
      inApp: inApp ?? this.inApp,
      push: push ?? this.push,
    );
  }

  Map<String, dynamic> toJson() => {'inApp': inApp, 'push': push};
}

class NotificationPreferences {
  const NotificationPreferences({
    required this.booking,
    required this.delivery,
    required this.account,
    required this.marketing,
  });

  factory NotificationPreferences.fromJson(Map<String, dynamic> json) {
    NotificationChannelPrefs parse(String key) {
      final value = json[key];
      return value is Map<String, dynamic>
          ? NotificationChannelPrefs.fromJson(value)
          : const NotificationChannelPrefs(inApp: true, push: true);
    }

    return NotificationPreferences(
      booking: parse('booking'),
      delivery: parse('delivery'),
      account: parse('account'),
      marketing: parse('marketing'),
    );
  }

  final NotificationChannelPrefs booking;
  final NotificationChannelPrefs delivery;
  final NotificationChannelPrefs account;
  final NotificationChannelPrefs marketing;

  NotificationPreferences copyWith({
    NotificationChannelPrefs? booking,
    NotificationChannelPrefs? delivery,
    NotificationChannelPrefs? account,
    NotificationChannelPrefs? marketing,
  }) {
    return NotificationPreferences(
      booking: booking ?? this.booking,
      delivery: delivery ?? this.delivery,
      account: account ?? this.account,
      marketing: marketing ?? this.marketing,
    );
  }
}

/// One rider listed against a coverage area in [CoverageReport].
class CoverageAreaRider {
  const CoverageAreaRider({
    required this.id,
    required this.fullName,
    required this.isActive,
    required this.isAvailable,
  });

  factory CoverageAreaRider.fromJson(Map<String, dynamic> json) {
    return CoverageAreaRider(
      id: json['id'] as String? ?? '',
      fullName: json['fullName'] as String? ?? 'Rider',
      isActive: json['isActive'] as bool? ?? false,
      isAvailable: json['isAvailable'] as bool? ?? false,
    );
  }

  final String id;
  final String fullName;
  final bool isActive;
  final bool isAvailable;
}

/// Whether one bookable area has a rider, from `GET /admin/coverage`.
class AreaCoverage {
  const AreaCoverage({
    required this.name,
    required this.status,
    required this.activeRiderCount,
    required this.onlineRiderCount,
    required this.riders,
  });

  factory AreaCoverage.fromJson(Map<String, dynamic> json) {
    return AreaCoverage(
      name: json['name'] as String? ?? '',
      // An unknown status reads as a gap: this screen must never look safer
      // than the data behind it.
      status: json['status'] as String? ?? 'uncovered',
      activeRiderCount: json['activeRiderCount'] as int? ?? 0,
      onlineRiderCount: json['onlineRiderCount'] as int? ?? 0,
      riders: ((json['riders'] as List<dynamic>?) ?? const [])
          .map(
            (item) => CoverageAreaRider.fromJson(item as Map<String, dynamic>),
          )
          .toList(),
    );
  }

  final String name;

  /// `covered`, `no_rider_online` or `uncovered`.
  final String status;
  final int activeRiderCount;
  final int onlineRiderCount;

  /// Includes suspended riders; [activeRiderCount] does not count them.
  final List<CoverageAreaRider> riders;

  bool get isUncovered => status != 'covered' && status != 'no_rider_online';
  bool hasRider(String riderId) => riders.any((rider) => rider.id == riderId);
}

/// A rider holding stored entries that match no bookable area.
class CoverageReviewRider {
  const CoverageReviewRider({
    required this.id,
    required this.fullName,
    required this.unrecognizedZones,
  });

  factory CoverageReviewRider.fromJson(Map<String, dynamic> json) {
    return CoverageReviewRider(
      id: json['id'] as String? ?? '',
      fullName: json['fullName'] as String? ?? 'Rider',
      unrecognizedZones:
          ((json['unrecognizedZones'] as List<dynamic>?) ?? const [])
              .map((zone) => zone.toString())
              .toList(),
    );
  }

  final String id;
  final String fullName;
  final List<String> unrecognizedZones;
}

/// The answer to "does every bookable area have a rider?".
class CoverageReport {
  const CoverageReport({
    required this.isFullyCovered,
    required this.uncoveredAreas,
    required this.noRiderOnlineAreas,
    required this.areas,
    required this.ridersNeedingReview,
  });

  factory CoverageReport.fromJson(Map<String, dynamic> json) {
    List<String> names(String key) => ((json[key] as List<dynamic>?) ?? const [])
        .map((name) => name.toString())
        .toList();
    return CoverageReport(
      isFullyCovered: json['isFullyCovered'] as bool? ?? false,
      uncoveredAreas: names('uncoveredAreas'),
      noRiderOnlineAreas: names('noRiderOnlineAreas'),
      areas: ((json['areas'] as List<dynamic>?) ?? const [])
          .map((item) => AreaCoverage.fromJson(item as Map<String, dynamic>))
          .toList(),
      ridersNeedingReview:
          ((json['ridersNeedingReview'] as List<dynamic>?) ?? const [])
              .map(
                (item) =>
                    CoverageReviewRider.fromJson(item as Map<String, dynamic>),
              )
              .toList(),
    );
  }

  final bool isFullyCovered;
  final List<String> uncoveredAreas;
  final List<String> noRiderOnlineAreas;
  final List<AreaCoverage> areas;
  final List<CoverageReviewRider> ridersNeedingReview;
}

class DeletionBlocker {
  const DeletionBlocker({required this.code, required this.message});
  final String code;
  final String message;
  factory DeletionBlocker.fromJson(Map<String, dynamic> json) =>
      DeletionBlocker(
        code: json['code'] as String,
        message: json['message'] as String,
      );
}

class AccountDeletionRequest {
  const AccountDeletionRequest({
    required this.id,
    required this.status,
    required this.requestedAt,
    this.reason,
    this.decisionNote,
    this.decidedAt,
    this.daysWaiting = 0,
    this.profileId,
    this.fullName,
    this.email,
    this.role,
    this.contactNumber,
    this.blockers = const [],
  });
  final String id;
  final String status;
  final DateTime requestedAt;
  final DateTime? decidedAt;
  final String? reason;
  final String? decisionNote;
  final int daysWaiting;
  final String? profileId;
  final String? fullName;
  final String? email;
  final String? role;
  final String? contactNumber;
  final List<DeletionBlocker> blockers;
  factory AccountDeletionRequest.fromJson(Map<String, dynamic> json) {
    final profile = json['profile'] as Map<String, dynamic>?;
    return AccountDeletionRequest(
      id: json['id'] as String,
      status: json['status'] as String,
      requestedAt: DateTime.parse(json['requestedAt'] as String),
      decidedAt: json['decidedAt'] == null
          ? null
          : DateTime.parse(json['decidedAt'] as String),
      reason: json['reason'] as String?,
      decisionNote: json['decisionNote'] as String?,
      daysWaiting: (json['daysWaiting'] as num?)?.toInt() ?? 0,
      profileId: profile?['id'] as String?,
      fullName: profile?['fullName'] as String?,
      email: profile?['email'] as String?,
      role: profile?['role'] as String?,
      contactNumber: profile?['contactNumber'] as String?,
      blockers: (json['blockers'] as List<dynamic>? ?? [])
          .map((item) => DeletionBlocker.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }
}

/// What one unlock of a booking's encrypted archive returned.
///
/// Decrypted personal data: hold it only in the state of the widget that
/// asked for it, never in a cache, provider or storage.
class BookingArchive {
  const BookingArchive({
    required this.orderId,
    required this.referenceCode,
    required this.unlockedAt,
    required this.stops,
    required this.statusHistory,
    this.order,
    this.proofOfDelivery,
    this.proofOfPickup,
  });

  factory BookingArchive.fromJson(Map<String, dynamic> json) {
    final order = json['order'];
    final delivery = json['proofOfDelivery'];
    final pickup = json['proofOfPickup'];
    return BookingArchive(
      orderId: json['orderId'] as String? ?? '',
      referenceCode: json['referenceCode'] as String? ?? '',
      unlockedAt: json['unlockedAt'] as String? ?? '',
      order: order is Map<String, dynamic>
          ? ArchivedOrder.fromJson(order)
          : null,
      stops: ((json['stops'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ArchivedStop.fromJson)
          .toList(),
      statusHistory: ((json['statusHistory'] as List<dynamic>?) ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ArchivedStatusNote.fromJson)
          .toList(),
      proofOfDelivery: delivery is Map<String, dynamic>
          ? ArchivedProof.fromJson(delivery)
          : null,
      proofOfPickup: pickup is Map<String, dynamic>
          ? ArchivedProof.fromJson(pickup)
          : null,
    );
  }

  final String orderId;
  final String referenceCode;
  final String unlockedAt;
  final ArchivedOrder? order;
  final List<ArchivedStop> stops;
  final List<ArchivedStatusNote> statusHistory;
  final ArchivedProof? proofOfDelivery;
  final ArchivedProof? proofOfPickup;
}

class ArchivedOrder {
  const ArchivedOrder({
    this.recipientName,
    this.recipientContact,
    this.pickupAddress,
    this.dropoffAddress,
    this.itemDescription,
    this.handlingNotes,
    this.cancellationReason,
  });

  factory ArchivedOrder.fromJson(Map<String, dynamic> json) => ArchivedOrder(
    recipientName: json['recipientName'] as String?,
    recipientContact: json['recipientContact'] as String?,
    pickupAddress: json['pickupAddress'] as String?,
    dropoffAddress: json['dropoffAddress'] as String?,
    itemDescription: json['itemDescription'] as String?,
    handlingNotes: json['handlingNotes'] as String?,
    cancellationReason: json['cancellationReason'] as String?,
  );

  final String? recipientName;
  final String? recipientContact;
  final String? pickupAddress;
  final String? dropoffAddress;
  final String? itemDescription;
  final String? handlingNotes;
  final String? cancellationReason;
}

class ArchivedStop {
  const ArchivedStop({
    this.stopId,
    this.stopType,
    this.contactName,
    this.contactNumber,
    this.address,
    this.riderRemarks,
  });

  factory ArchivedStop.fromJson(Map<String, dynamic> json) => ArchivedStop(
    stopId: json['stopId'] as String?,
    stopType: json['stopType'] as String?,
    contactName: json['contactName'] as String?,
    contactNumber: json['contactNumber'] as String?,
    address: json['address'] as String?,
    riderRemarks: json['riderRemarks'] as String?,
  );

  final String? stopId;
  final String? stopType;
  final String? contactName;
  final String? contactNumber;
  final String? address;
  final String? riderRemarks;
}

class ArchivedStatusNote {
  const ArchivedStatusNote({
    this.id,
    this.toStatus,
    this.createdAt,
    this.remarks,
  });

  factory ArchivedStatusNote.fromJson(Map<String, dynamic> json) =>
      ArchivedStatusNote(
        id: json['id'] as String?,
        toStatus: json['toStatus'] as String?,
        createdAt: json['createdAt'] as String?,
        remarks: json['remarks'] as String?,
      );

  final String? id;
  final String? toStatus;
  final String? createdAt;
  final String? remarks;
}

class ArchivedProof {
  const ArchivedProof({this.remarks});

  factory ArchivedProof.fromJson(Map<String, dynamic> json) =>
      ArchivedProof(remarks: json['remarks'] as String?);

  final String? remarks;
}

/// One recorded attempt to open a booking's archive.
class BookingArchiveUnlock {
  const BookingArchiveUnlock({
    required this.id,
    required this.adminName,
    required this.reason,
    required this.outcome,
    required this.createdAt,
    this.adminId,
  });

  factory BookingArchiveUnlock.fromJson(Map<String, dynamic> json) =>
      BookingArchiveUnlock(
        id: json['id'] as String? ?? '',
        adminId: json['adminId'] as String?,
        adminName: json['adminName'] as String? ?? '',
        reason: json['reason'] as String? ?? '',
        outcome: json['outcome'] as String? ?? 'opened',
        createdAt: json['createdAt'] as String? ?? '',
      );

  final String id;
  final String? adminId;
  final String adminName;
  final String reason;

  /// `opened` or `failed`.
  final String outcome;
  final String createdAt;

  bool get failed => outcome == 'failed';
}
