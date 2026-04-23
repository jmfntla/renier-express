enum UserRole { admin, member, rider }

enum RegistrationStatus { pending, approved, rejected }

class SessionUser {
  const SessionUser({
    required this.id,
    required this.email,
    required this.fullName,
    required this.role,
    required this.registrationStatus,
  });

  final String id;
  final String email;
  final String fullName;
  final UserRole role;
  final RegistrationStatus registrationStatus;
}

class BookingSummary {
  const BookingSummary({
    required this.referenceCode,
    required this.recipientName,
    required this.pickupDate,
    required this.deliveryDate,
    required this.status,
  });

  final String referenceCode;
  final String recipientName;
  final String pickupDate;
  final String deliveryDate;
  final String status;
}

class BatchSummary {
  const BatchSummary({
    required this.id,
    required this.hub,
    required this.stopCount,
    required this.status,
  });

  final String id;
  final String hub;
  final int stopCount;
  final String status;
}

class RouteStop {
  const RouteStop({
    required this.sequence,
    required this.type,
    required this.contactName,
    required this.address,
    required this.status,
  });

  final int sequence;
  final String type;
  final String contactName;
  final String address;
  final String status;
}
