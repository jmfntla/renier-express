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
    this.accessToken,
  });

  factory SessionUser.fromProfileJson(
    Map<String, dynamic> json, {
    String? accessToken,
  }) {
    return SessionUser(
      id: json['id'] as String,
      email: json['email'] as String,
      fullName: json['fullName'] as String,
      role: userRoleFromJson(json['role'] as String),
      registrationStatus: registrationStatusFromJson(
        json['registrationStatus'] as String,
      ),
      accessToken: accessToken,
    );
  }

  final String id;
  final String email;
  final String fullName;
  final UserRole role;
  final RegistrationStatus registrationStatus;
  final String? accessToken;
}

class BookingSummary {
  const BookingSummary({
    required this.id,
    required this.referenceCode,
    required this.recipientName,
    required this.pickupDate,
    required this.deliveryDate,
    required this.status,
  });

  factory BookingSummary.fromJson(Map<String, dynamic> json) {
    return BookingSummary(
      id: json['id'] as String,
      referenceCode: json['referenceCode'] as String,
      recipientName: json['recipientName'] as String,
      pickupDate: json['preferredPickupDate'] as String,
      deliveryDate: json['preferredDeliveryDate'] as String,
      status: json['currentStatus'] as String,
    );
  }

  final String id;
  final String referenceCode;
  final String recipientName;
  final String pickupDate;
  final String deliveryDate;
  final String status;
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
  });

  factory BatchSummary.fromJson(Map<String, dynamic> json) {
    final isConfirmed = json['isConfirmed'] as bool? ?? false;
    final isRouteOptimized = json['isRouteOptimized'] as bool? ?? false;
    final status = isRouteOptimized
        ? 'Optimized'
        : isConfirmed
        ? 'Confirmed'
        : 'Generated';

    return BatchSummary(
      id: json['id'] as String,
      hub: json['assignedHub'] as String,
      stopCount: json['stopCount'] as int? ?? 0,
      status: status,
      batchDate: json['batchDate'] as String,
    );
  }

  final String id;
  final String hub;
  final int stopCount;
  final String status;
  final String batchDate;
}

class RouteStop {
  const RouteStop({
    required this.sequence,
    required this.type,
    required this.contactName,
    required this.address,
    required this.status,
    required this.batchId,
    required this.scheduledDate,
  });

  factory RouteStop.fromJson(
    Map<String, dynamic> json, {
    required String batchId,
  }) {
    return RouteStop(
      sequence: (json['routeSequenceIndex'] as int? ?? 0) + 1,
      type: ((json['type'] as String?) ?? 'stop').toUpperCase(),
      contactName: json['contactName'] as String? ?? '',
      address: json['address'] as String? ?? '',
      status: json['isCompleted'] as bool? ?? false ? 'Completed' : 'Pending',
      batchId: batchId,
      scheduledDate: json['scheduledDate'] as String? ?? '',
    );
  }

  final int sequence;
  final String type;
  final String contactName;
  final String address;
  final String status;
  final String batchId;
  final String scheduledDate;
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
    this.timeWindowPreference,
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
  final TimeWindowPreference? timeWindowPreference;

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
      if (timeWindowPreference != null)
        'timeWindowPreference': timeWindowPreferenceToJson(
          timeWindowPreference,
        ),
    };
  }
}
