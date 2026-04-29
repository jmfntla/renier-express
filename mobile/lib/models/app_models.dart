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
  });

  factory PodSummary.fromJson(Map<String, dynamic> json) {
    return PodSummary(
      id: json['id'] as String,
      photoPath: json['photoPath'] as String? ?? '',
      signaturePath: json['signaturePath'] as String? ?? '',
      paymentStatus: json['paymentStatus'] as String? ?? '',
      capturedAt: json['capturedAt'] as String? ?? '',
      remarks: json['remarks'] as String?,
    );
  }

  final String id;
  final String photoPath;
  final String signaturePath;
  final String paymentStatus;
  final String capturedAt;
  final String? remarks;
}

class BookingDetail {
  const BookingDetail({
    required this.id,
    required this.referenceCode,
    required this.recipientName,
    required this.pickupAddress,
    required this.dropoffAddress,
    required this.pickupDate,
    required this.deliveryDate,
    required this.status,
    required this.itemDescription,
    required this.history,
    this.pickupStopId,
    this.deliveryStopId,
    this.paymentStatus,
    this.pod,
  });

  factory BookingDetail.fromJson(Map<String, dynamic> json) {
    return BookingDetail(
      id: json['id'] as String,
      referenceCode: json['referenceCode'] as String? ?? '',
      recipientName: json['recipientName'] as String? ?? '',
      pickupAddress: json['pickupAddress'] as String? ?? '',
      dropoffAddress: json['dropoffAddress'] as String? ?? '',
      pickupDate: json['preferredPickupDate'] as String? ?? '',
      deliveryDate: json['preferredDeliveryDate'] as String? ?? '',
      status: json['currentStatus'] as String? ?? '',
      itemDescription: json['itemDescription'] as String? ?? '',
      pickupStopId:
          (json['pickupStop'] as Map<String, dynamic>?)?['id'] as String?,
      deliveryStopId:
          (json['deliveryStop'] as Map<String, dynamic>?)?['id'] as String?,
      paymentStatus: json['paymentStatus'] as String?,
      history: ((json['history'] as List<dynamic>?) ?? const [])
          .map(
            (item) =>
                BookingHistoryEntry.fromJson(item as Map<String, dynamic>),
          )
          .toList(),
      pod: json['pod'] is Map<String, dynamic>
          ? PodSummary.fromJson(json['pod'] as Map<String, dynamic>)
          : null,
    );
  }

  final String id;
  final String referenceCode;
  final String recipientName;
  final String pickupAddress;
  final String dropoffAddress;
  final String pickupDate;
  final String deliveryDate;
  final String status;
  final String itemDescription;
  final String? pickupStopId;
  final String? deliveryStopId;
  final String? paymentStatus;
  final List<BookingHistoryEntry> history;
  final PodSummary? pod;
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
  });

  factory RouteStop.fromJson(
    Map<String, dynamic> json, {
    required String batchId,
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
          .map((item) => RiderEarningsDay.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }

  final int totalCompleted;
  final int totalEarningsPhp;
  final int todayCompleted;
  final int todayEarningsPhp;
  final List<RiderEarningsDay> history;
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
  });

  factory AdminDashboardSummary.fromJson(Map<String, dynamic> json) {
    final todaysSummary =
        json['todaysSummary'] as Map<String, dynamic>? ?? const {};
    return AdminDashboardSummary(
      totalDeliveriesToday: json['totalDeliveriesToday'] as int? ??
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
}

class AiStatusSummary {
  const AiStatusSummary({
    required this.phase,
    required this.trainingDataCount,
    required this.prophetThreshold,
    required this.xgboostThreshold,
    required this.progressPercentage,
    required this.forecastStatus,
  });

  factory AiStatusSummary.fromJson(Map<String, dynamic> json) {
    final prophet = json['prophet'] as Map<String, dynamic>?;
    final xgboost = json['xgboost'] as Map<String, dynamic>?;
    return AiStatusSummary(
      phase: json['phase'] as int? ?? 1,
      trainingDataCount: json['trainingDataCount'] as int? ??
          xgboost?['deliveries_collected'] as int? ??
          0,
      prophetThreshold: json['prophetThreshold'] as int? ??
          prophet?['threshold_days'] as int? ??
          0,
      xgboostThreshold: json['xgboostThreshold'] as int? ??
          xgboost?['threshold_deliveries'] as int? ??
          0,
      progressPercentage: json['progressPercentage'] as int? ?? 0,
      forecastStatus: json['forecastStatus'] as String? ?? 'collecting_data',
    );
  }

  final int phase;
  final int trainingDataCount;
  final int prophetThreshold;
  final int xgboostThreshold;
  final int progressPercentage;
  final String forecastStatus;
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

String formatStatusLabel(String value) {
  return value
      .split('_')
      .where((part) => part.isNotEmpty)
      .map((part) => '${part[0].toUpperCase()}${part.substring(1)}')
      .join(' ');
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
      'itemDescription': itemDescription,
      if (timeWindowPreference != null)
        'timeWindowPreference': timeWindowPreferenceToJson(
          timeWindowPreference,
        ),
    };
  }
}
