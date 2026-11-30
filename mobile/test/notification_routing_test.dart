import 'package:flutter_test/flutter_test.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/services/notification_routes.dart';

/// RX-O5-TC-07 — tap-through. A push carries its routing in the FCM `data`
/// map, and every one of the three entry points into the app (a tapped tray
/// message, a tapped notification the app posted itself while in the
/// foreground, and a cold start from `getInitialMessage`) resolves it through
/// this one function. What a handset can add on top of this is that the tap
/// arrives at all; where it lands is decided here.

SessionUser _session(UserRole role) {
  return SessionUser(
    id: 'profile-1',
    email: 'someone@example.test',
    fullName: 'Someone',
    role: role,
    registrationStatus: RegistrationStatus.approved,
    isActive: true,
  );
}

void main() {
  group('homeRouteFor', () {
    test('returns the home for each session role', () {
      expect(homeRouteFor(_session(UserRole.rider)), '/rider');
      expect(homeRouteFor(_session(UserRole.admin)), '/admin');
      expect(homeRouteFor(_session(UserRole.member)), '/member');
    });

    test('returns login when the session has ended', () {
      expect(homeRouteFor(null), '/login');
    });
  });

  group('resolveNotificationRoute', () {
    test(
      'deletion requests open the queue for admins and own request for other roles',
      () {
        const data = {'deletionRequestId': 'request-1'};
        expect(
          resolveNotificationRoute(_session(UserRole.admin), data),
          '/admin/deletion-requests',
        );
        for (final role in [UserRole.member, UserRole.rider]) {
          expect(
            resolveNotificationRoute(_session(role), data),
            '/account/delete-account',
          );
        }
        expect(resolveNotificationRoute(null, data), isNull);
      },
    );

    test('requester deletion notifications open their own request for every role', () {
      const data = {'deletionRequestId': 'request-1', 'audience': 'requester'};
      for (final role in UserRole.values) {
        expect(resolveNotificationRoute(_session(role), data), '/account/delete-account');
      }
      expect(resolveNotificationRoute(_session(UserRole.admin), {'deletionRequestId': 'request-1'}), '/admin/deletion-requests');
    });

    test('opens the named order, per role', () {
      const data = {'orderId': 'order-42'};

      expect(
        resolveNotificationRoute(_session(UserRole.member), data),
        '/member/bookings/order-42',
      );
      expect(
        resolveNotificationRoute(_session(UserRole.rider), data),
        '/rider/bookings/order-42',
      );
      expect(
        resolveNotificationRoute(_session(UserRole.admin), data),
        '/admin/bookings/order-42',
      );
    });

    test('prefers the order over a batch when the payload carries both', () {
      expect(
        resolveNotificationRoute(_session(UserRole.rider), {
          'orderId': 'order-42',
          'batchId': 'batch-7',
        }),
        '/rider/bookings/order-42',
      );
    });

    test('routes a batch notification to where that role works batches', () {
      const data = {'batchId': 'batch-7'};

      expect(
        resolveNotificationRoute(_session(UserRole.rider), data),
        '/rider/route',
      );
      expect(
        resolveNotificationRoute(_session(UserRole.admin), data),
        '/admin/orders?tab=batches',
      );
    });

    test('falls back to the notifications screen with nothing to route on', () {
      // The backend sends untagged notifications too; a tap on one must still
      // land somewhere deliberate rather than wherever the app happened to be.
      expect(
        resolveNotificationRoute(_session(UserRole.member), const {}),
        '/member/notifications',
      );
      expect(
        resolveNotificationRoute(_session(UserRole.member), null),
        '/member/notifications',
      );
    });

    test('routes nothing when nobody is signed in', () {
      // A cold start from a tapped notification reaches this before the
      // session is restored; routing then would push a screen the app cannot
      // populate.
      expect(
        resolveNotificationRoute(null, const {'orderId': 'order-42'}),
        isNull,
      );
    });

    test('accepts a non-string id, which is what a JSON payload can arrive as', () {
      // FCM data values are strings on the wire, but the same resolver serves
      // in-app notification rows, whose `data` is decoded JSON.
      expect(
        resolveNotificationRoute(_session(UserRole.member), {'orderId': 42}),
        '/member/bookings/42',
      );
    });
  });

  // SQA BUG-007: on a shared phone a push can still arrive for whoever was
  // signed in before. The server names the recipient; the app drops the rest.
  group('isPushForSession', () {
    test('a push addressed to another profile is not for this session', () {
      expect(
        isPushForSession(_session(UserRole.admin), {
          'recipientProfileId': 'someone-else',
          'profileId': 'someone-else',
        }),
        isFalse,
      );
    });

    test('a push addressed to this profile is for this session', () {
      expect(
        isPushForSession(_session(UserRole.member), {
          'recipientProfileId': 'profile-1',
        }),
        isTrue,
      );
    });

    test('a push with no recipient is accepted', () {
      // Sent by a server from before the field existed.
      expect(
        isPushForSession(_session(UserRole.member), {'orderId': 'order-1'}),
        isTrue,
      );
      expect(isPushForSession(_session(UserRole.member), null), isTrue);
    });

    test('a push naming a recipient is not for a signed-out phone', () {
      expect(
        isPushForSession(null, {'recipientProfileId': 'profile-1'}),
        isFalse,
      );
    });
  });
}
