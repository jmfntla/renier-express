import '../models/app_models.dart';

String notificationsRouteFor(SessionUser session) {
  return switch (session.role) {
    UserRole.admin => '/admin/notifications',
    UserRole.rider => '/rider/notifications',
    UserRole.member => '/member/notifications',
  };
}

String? resolveNotificationRoute(
  SessionUser? session,
  Map<String, dynamic>? data,
) {
  if (session == null) {
    return null;
  }

  final orderId = _stringValue(data?['orderId']);
  if (orderId != null && orderId.isNotEmpty) {
    return switch (session.role) {
      UserRole.admin => '/admin/bookings/$orderId',
      UserRole.rider => '/rider/bookings/$orderId',
      UserRole.member => '/member/bookings/$orderId',
    };
  }

  final batchId = _stringValue(data?['batchId']);
  if (batchId != null && batchId.isNotEmpty) {
    return switch (session.role) {
      UserRole.admin => '/admin/orders?tab=batches',
      UserRole.rider => '/rider/route',
      UserRole.member => '/member/orders',
    };
  }

  final profileId = _stringValue(data?['profileId']);
  if (profileId != null && profileId.isNotEmpty) {
    return switch (session.role) {
      UserRole.admin => '/admin/orders?tab=members',
      UserRole.rider => '/rider/notifications',
      UserRole.member => session.registrationStatus == RegistrationStatus.approved
          ? '/member'
          : '/pending',
    };
  }

  return notificationsRouteFor(session);
}

String? _stringValue(Object? value) {
  if (value == null) {
    return null;
  }
  return value is String ? value : value.toString();
}
