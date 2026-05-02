import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'config/app_theme.dart';
import 'models/app_models.dart';
import 'providers/session_provider.dart';
import 'screens/admin/admin_home_screen.dart';
import 'screens/admin/admin_orders_screen.dart';
import 'screens/auth/account_status_screen.dart';
import 'screens/auth/login_screen.dart';
import 'screens/auth/pending_approval_screen.dart';
import 'screens/auth/register_screen.dart';
import 'screens/common/notifications_screen.dart';
import 'screens/member/booking_detail_screen.dart';
import 'screens/member/create_booking_screen.dart';
import 'screens/member/member_home_screen.dart';
import 'screens/member/member_notifications_screen.dart';
import 'screens/member/member_orders_screen.dart';
import 'screens/member/member_profile_screen.dart';
import 'screens/member/member_shell_screen.dart';
import 'screens/rider/delivery_execution_screen.dart';
import 'screens/rider/delivery_pod_screen.dart';
import 'screens/rider/rider_delivery_history_screen.dart';
import 'screens/rider/rider_earnings_screen.dart';
import 'screens/rider/rider_home_screen.dart';
import 'screens/rider/rider_route_screen.dart';
import 'services/notification_routes.dart';

class RenierExpressApp extends ConsumerStatefulWidget {
  const RenierExpressApp({super.key});

  @override
  ConsumerState<RenierExpressApp> createState() => _RenierExpressAppState();
}

class _RenierExpressAppState extends ConsumerState<RenierExpressApp> {
  final _scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();
  late final GoRouter _router;
  StreamSubscription<RemoteMessage>? _openedAppSubscription;
  StreamSubscription<RemoteMessage>? _foregroundMessageSubscription;

  @override
  void initState() {
    super.initState();
    _router = GoRouter(
      refreshListenable: RouterRefreshStream(
        ref.read(sessionProvider.notifier).routeRefreshStream,
      ),
      redirect: (context, state) {
        final session = ref.read(sessionProvider);
        final authPath =
            state.uri.path == '/login' || state.uri.path == '/register';

        if (session == null) {
          return authPath ? null : '/login';
        }

        if (!session.isActive) {
          return state.uri.path == '/account-status/suspended'
              ? null
              : '/account-status/suspended';
        }

        if (session.registrationStatus == RegistrationStatus.pending) {
          return state.uri.path == '/pending' ? null : '/pending';
        }

        if (session.registrationStatus == RegistrationStatus.rejected) {
          return state.uri.path == '/account-status/rejected'
              ? null
              : '/account-status/rejected';
        }

        switch (session.role) {
          case UserRole.admin:
            return state.uri.path.startsWith('/admin') ? null : '/admin';
          case UserRole.rider:
            return state.uri.path.startsWith('/rider') ? null : '/rider';
          case UserRole.member:
            return state.uri.path.startsWith('/member') ? null : '/member';
        }
      },
      routes: [
        GoRoute(
          path: '/login',
          builder: (context, state) => const LoginScreen(),
        ),
        GoRoute(
          path: '/register',
          builder: (context, state) => const RegisterScreen(),
        ),
        GoRoute(
          path: '/pending',
          builder: (context, state) => const PendingApprovalScreen(),
        ),
        GoRoute(
          path: '/account-status/:mode',
          builder: (context, state) => AccountStatusScreen(
            mode: state.pathParameters['mode'] ?? 'rejected',
          ),
        ),
        ShellRoute(
          builder: (context, state, child) => MemberShellScreen(
            currentLocation: state.uri.path,
            child: child,
          ),
          routes: [
            GoRoute(
              path: '/member',
              pageBuilder: (context, state) => const NoTransitionPage(
                child: MemberHomeScreen(),
              ),
            ),
            GoRoute(
              path: '/member/orders',
              pageBuilder: (context, state) => const NoTransitionPage(
                child: MemberOrdersScreen(),
              ),
            ),
            GoRoute(
              path: '/member/notifications',
              pageBuilder: (context, state) => const NoTransitionPage(
                child: MemberNotificationsScreen(),
              ),
            ),
            GoRoute(
              path: '/member/profile',
              pageBuilder: (context, state) => const NoTransitionPage(
                child: MemberProfileScreen(),
              ),
            ),
          ],
        ),
        GoRoute(
          path: '/member/bookings/new',
          builder: (context, state) => const CreateBookingScreen(),
        ),
        GoRoute(
          path: '/member/bookings/:id',
          builder: (context, state) =>
              BookingDetailScreen(bookingId: state.pathParameters['id']!),
        ),
        GoRoute(
          path: '/admin',
          builder: (context, state) => const AdminHomeScreen(),
          routes: [
            GoRoute(
              path: 'orders',
              builder: (context, state) => AdminOrdersScreen(
                initialTab: state.uri.queryParameters['tab'] ?? 'batches',
              ),
            ),
            GoRoute(
              path: 'bookings/:id',
              builder: (context, state) =>
                  BookingDetailScreen(bookingId: state.pathParameters['id']!),
            ),
            GoRoute(
              path: 'notifications',
              builder: (context, state) =>
                  const NotificationsScreen(title: 'Admin Notifications'),
            ),
          ],
        ),
        GoRoute(
          path: '/rider',
          builder: (context, state) => const RiderHomeScreen(),
          routes: [
            GoRoute(
              path: 'route',
              builder: (context, state) => const RiderRouteScreen(),
            ),
            GoRoute(
              path: 'execute/:orderId/:stopId',
              builder: (context, state) => DeliveryExecutionScreen(
                orderId: state.pathParameters['orderId']!,
                stopId: state.pathParameters['stopId']!,
                routeStop: state.extra is RouteStop
                    ? state.extra! as RouteStop
                    : null,
              ),
            ),
            GoRoute(
              path: 'earnings',
              builder: (context, state) => const RiderEarningsScreen(),
            ),
            GoRoute(
              path: 'history',
              builder: (context, state) => const RiderDeliveryHistoryScreen(),
            ),
            GoRoute(
              path: 'bookings/:id',
              builder: (context, state) =>
                  BookingDetailScreen(bookingId: state.pathParameters['id']!),
            ),
            GoRoute(
              path: 'pod/:orderId/:stopId',
              builder: (context, state) => DeliveryPodScreen(
                orderId: state.pathParameters['orderId']!,
                stopId: state.pathParameters['stopId']!,
                routeStop: state.extra is RouteStop
                    ? state.extra! as RouteStop
                    : null,
              ),
            ),
            GoRoute(
              path: 'notifications',
              builder: (context, state) =>
                  const NotificationsScreen(title: 'Rider Notifications'),
            ),
          ],
        ),
      ],
    );
    _bindNotificationRouting();
  }

  @override
  void dispose() {
    _openedAppSubscription?.cancel();
    _foregroundMessageSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Renier Express',
      theme: buildAppTheme(),
      scaffoldMessengerKey: _scaffoldMessengerKey,
      routerConfig: _router,
      debugShowCheckedModeBanner: false,
    );
  }

  void _bindNotificationRouting() {
    try {
      _openedAppSubscription = FirebaseMessaging.onMessageOpenedApp.listen(
        _openMessage,
      );
      _foregroundMessageSubscription = FirebaseMessaging.onMessage.listen(
        _showForegroundMessage,
      );
      unawaited(_openInitialMessage());
    } catch (_) {
      // Firebase may be unavailable in local/demo environments.
    }
  }

  Future<void> _openInitialMessage() async {
    try {
      final message = await FirebaseMessaging.instance.getInitialMessage();
      if (message != null) {
        _openMessage(message);
      }
    } catch (_) {
      // Ignore Firebase initialization issues in local environments.
    }
  }

  void _openMessage(RemoteMessage message) {
    final route = resolveNotificationRoute(
      ref.read(sessionProvider),
      Map<String, dynamic>.from(message.data),
    );
    if (route != null && route.isNotEmpty) {
      _router.go(route);
    }
  }

  void _showForegroundMessage(RemoteMessage message) {
    final session = ref.read(sessionProvider);
    final notification = message.notification;
    if (session == null || notification == null) {
      return;
    }

    final route = resolveNotificationRoute(
      session,
      Map<String, dynamic>.from(message.data),
    );
    _scaffoldMessengerKey.currentState?.showSnackBar(
      SnackBar(
        content: Text(notification.title ?? notification.body ?? 'New update'),
        action: route == null
            ? null
            : SnackBarAction(
                label: 'Open',
                onPressed: () => _router.go(route),
              ),
      ),
    );
  }
}

class RouterRefreshStream extends ChangeNotifier {
  RouterRefreshStream(Stream<void> stream) {
    _subscription = stream.listen((_) => notifyListeners());
  }

  late final StreamSubscription<void> _subscription;

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}
