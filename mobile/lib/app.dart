import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'config/app_theme.dart';
import 'models/app_models.dart';
import 'providers/session_provider.dart';
import 'screens/common/notifications_screen.dart';
import 'screens/admin/admin_home_screen.dart';
import 'screens/admin/admin_orders_screen.dart';
import 'screens/auth/login_screen.dart';
import 'screens/auth/pending_approval_screen.dart';
import 'screens/auth/register_screen.dart';
import 'screens/member/booking_detail_screen.dart';
import 'screens/member/create_booking_screen.dart';
import 'screens/member/member_home_screen.dart';
import 'screens/member/member_orders_screen.dart';
import 'screens/rider/rider_delivery_history_screen.dart';
import 'screens/rider/rider_home_screen.dart';
import 'screens/rider/delivery_execution_screen.dart';
import 'screens/rider/delivery_pod_screen.dart';
import 'screens/rider/rider_earnings_screen.dart';
import 'screens/rider/rider_route_screen.dart';

class RenierExpressApp extends ConsumerWidget {
  const RenierExpressApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = GoRouter(
      refreshListenable: RouterRefreshStream(
        ref.watch(sessionProvider.notifier).routeRefreshStream,
      ),
      redirect: (context, state) {
        final session = ref.read(sessionProvider);
        final loggingIn =
            state.uri.path == '/login' || state.uri.path == '/register';

        if (session == null) {
          return loggingIn ? null : '/login';
        }

        if (session.registrationStatus == RegistrationStatus.pending) {
          return state.uri.path == '/pending' ? null : '/pending';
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
          path: '/member',
          builder: (context, state) => const MemberHomeScreen(),
          routes: [
            GoRoute(
              path: 'bookings/new',
              builder: (context, state) => const CreateBookingScreen(),
            ),
            GoRoute(
              path: 'bookings/:id',
              builder: (context, state) =>
                  BookingDetailScreen(bookingId: state.pathParameters['id']!),
            ),
            GoRoute(
              path: 'orders',
              builder: (context, state) => const MemberOrdersScreen(),
            ),
            GoRoute(
              path: 'notifications',
              builder: (context, state) =>
                  const NotificationsScreen(title: 'Member Notifications'),
            ),
          ],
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

    return MaterialApp.router(
      title: 'Renier Express',
      theme: buildAppTheme(),
      routerConfig: router,
      debugShowCheckedModeBanner: false,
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
