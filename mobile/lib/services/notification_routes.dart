import '../models/app_models.dart';

// Notification deep links arrive via go with no page underneath. Their back
// action needs a role home (or login if the session has ended) to return to.
String homeRouteFor(SessionUser? session) {
  return switch (session?.role) {
    UserRole.admin => '/admin',
    UserRole.rider => '/rider',
    UserRole.member => '/member',
    null => '/login',
  };
}

String notificationsRouteFor(SessionUser session) {
  return switch (session.role) {
    UserRole.admin => '/admin/notifications',
    UserRole.rider => '/rider/notifications',
    UserRole.member => '/member/notifications',
  };
}

/// Whether a push belongs to the account signed in on this phone.
///
/// A phone has one FCM token whoever is signed in, so a push sent to an
/// account that used to be signed in here can still arrive after someone else
/// signs in (SQA BUG-007). The server names the recipient in
/// `recipientProfileId`; a push naming anyone else must not be shown or
/// followed. A push without the field comes from a server older than it and
/// is accepted, as before.
bool isPushForSession(SessionUser? session, Map<String, dynamic>? data) {
  final recipient = _stringValue(data?['recipientProfileId']);
  final namesNoRecipient = recipient == null || recipient.isEmpty;
  if (namesNoRecipient) return true;
  return session != null && session.id == recipient;
}

String? resolveNotificationRoute(
  SessionUser? session,
  Map<String, dynamic>? data,
) {
  if (session == null) {
    return null;
  }

  final deletionRequestId = _stringValue(data?['deletionRequestId']);
  if (deletionRequestId != null && deletionRequestId.isNotEmpty) {
    if (data?['audience'] == 'requester') {
      return '/account/delete-account';
    }
    return session.role == UserRole.admin
        ? '/admin/deletion-requests'
        : '/account/delete-account';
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
      UserRole.member => '/member',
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
