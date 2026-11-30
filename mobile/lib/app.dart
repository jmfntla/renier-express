import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'config/app_theme.dart';
import 'models/app_models.dart';
import 'providers/session_provider.dart';
import 'screens/admin/admin_ai_insights_screen.dart';
import 'screens/admin/admin_analytics_screen.dart';
import 'screens/admin/admin_batch_detail_screen.dart';
import 'screens/admin/admin_coverage_screen.dart';
import 'screens/admin/admin_create_order_screen.dart';
import 'screens/admin/admin_deletion_requests_screen.dart';
import 'screens/admin/admin_generate_batches_flow_screen.dart';
import 'screens/admin/admin_home_screen.dart';
import 'screens/admin/admin_invite_codes_screen.dart';
import 'screens/admin/admin_orders_screen.dart';
import 'screens/admin/admin_profile_screen.dart';
import 'screens/admin/admin_data_retention_screen.dart';
import 'screens/admin/admin_rider_detail_screen.dart';
import 'screens/admin/admin_shell_screen.dart';
import 'screens/auth/account_status_screen.dart';
import 'screens/auth/forgot_password_screen.dart';
import 'screens/auth/verify_email_screen.dart';
import 'screens/auth/login_screen.dart';
import 'screens/auth/pending_approval_screen.dart';
import 'screens/auth/register_screen.dart';
import 'screens/common/account_deletion_screen.dart';
import 'screens/common/account_settings_screens.dart';
import 'screens/common/notification_preferences_screen.dart';
import 'screens/common/notifications_screen.dart';
import 'screens/common/terms_of_service_screen.dart';
import 'screens/common/terms_update_screen.dart';
import 'screens/member/booking_detail_screen.dart';
import 'screens/member/create_booking_screen.dart';
import 'screens/member/member_home_screen.dart';
import 'screens/member/member_onboarding_screen.dart';
import 'screens/member/member_orders_screen.dart';
import 'screens/common/support_screens.dart';
import 'screens/member/member_profile_screen.dart';
import 'screens/member/saved_addresses_screen.dart';
import 'screens/member/member_shell_screen.dart';
import 'screens/rider/delivery_execution_screen.dart';
import 'screens/rider/delivery_pod_screen.dart';
import 'screens/rider/pickup_proof_screen.dart';
import 'screens/rider/rider_delivery_history_screen.dart';
import 'screens/rider/rider_earnings_screen.dart';
import 'screens/rider/rider_home_screen.dart';
import 'screens/rider/rider_profile_screen.dart';
import 'screens/rider/rider_route_screen.dart';
import 'screens/rider/rider_shell_screen.dart';
import 'services/notification_routes.dart';
import 'services/push_notifications.dart';
import 'widgets/app_root_back_guard.dart';
import 'widgets/foreground_notification_snack_bar.dart';

/// Routes any signed-in member, rider or admin may open from their profile.
/// They intentionally have no role prefix, so the role guard in the router's
/// redirect has to let them through explicitly.
const sharedAuthenticatedRoutes = <String>{
  '/account/delete-account',
  '/account/terms-update',
  '/account/edit-profile',
  '/account/change-email',
  '/account/change-password',
  '/account/verify-email',
  '/notification-preferences',
  '/help-faqs',
  '/delivery-guidelines',
  '/contact-support',
  '/privacy-policy',
};

bool isSharedAuthenticatedRoute(String path) =>
    sharedAuthenticatedRoutes.contains(path);

String? _systemBackFallback(SessionUser? session, bool onboardingSeen) {
  if (session == null) return '/login';

  if (session.termsAcceptanceRequired ||
      _mustStayOnStatusScreen(session) ||
      _mustFinishOnboarding(session, onboardingSeen)) {
    return null;
  }

  if (session.registrationStatus == RegistrationStatus.pending) {
    return '/member';
  }
  return switch (session.role) {
    UserRole.member => '/member',
    UserRole.rider => '/rider',
    UserRole.admin => '/admin',
  };
}

// A suspended or rejected account has no reachable role home until its status
// changes, so system back must not route around the status screen.
bool _mustStayOnStatusScreen(SessionUser session) =>
    !session.isActive ||
    session.registrationStatus == RegistrationStatus.rejected;

// A newly approved member must finish or explicitly skip onboarding before
// the router permits the member home route.
bool _mustFinishOnboarding(SessionUser session, bool onboardingSeen) =>
    session.role == UserRole.member &&
    session.registrationStatus == RegistrationStatus.approved &&
    !onboardingSeen;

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
        final isTermsRoute = state.uri.path == '/terms-of-service';
        // Signed-out paths. /forgot-password is one of them because a locked
        // out user has no session to reach it with (F65), and /privacy-policy
        // because registration's consent label links it (F29) — it is in
        // sharedAuthenticatedRoutes, which only covers the signed-in branch
        // below, so without this line a signed-out reader bounces to /login.
        final authPath =
            state.uri.path == '/login' ||
            state.uri.path == '/register' ||
            state.uri.path == '/forgot-password' ||
            state.uri.path == '/privacy-policy' ||
            isTermsRoute;

        if (session == null) {
          return authPath ? null : '/login';
        }

        if (isTermsRoute) {
          return null;
        }

        if (!session.isActive) {
          return state.uri.path == '/account-status/suspended'
              ? null
              : '/account-status/suspended';
        }

        if (session.termsAcceptanceRequired &&
            state.uri.path != '/account/terms-update' &&
            state.uri.path != '/privacy-policy') {
          return '/account/terms-update';
        }

        // Account and support pages are reachable from every role's profile,
        // so they sit outside the /member, /rider and /admin prefixes the role
        // guard below matches on. Without this they redirect straight back to
        // the role's home and the profile links look broken.
        if (isSharedAuthenticatedRoute(state.uri.path)) {
          return null;
        }

        if (session.registrationStatus == RegistrationStatus.pending) {
          final isAllowedPendingPath =
              state.uri.path == '/member' ||
              state.uri.path == '/member/profile';
          return isAllowedPendingPath ? null : '/member';
        }

        if (session.registrationStatus == RegistrationStatus.rejected) {
          return state.uri.path == '/account-status/rejected'
              ? null
              : '/account-status/rejected';
        }

        if (session.role == UserRole.member &&
            session.registrationStatus == RegistrationStatus.approved) {
          final onboardingSeen = ref.read(onboardingSeenProvider);
          if (!onboardingSeen) {
            return state.uri.path == '/member/onboarding'
                ? null
                : '/member/onboarding';
          }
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
        ShellRoute(
          builder: (context, state, child) => AppRootBackGuard(
            currentLocation: state.uri.path,
            fallbackPath: _systemBackFallback(
              ref.read(sessionProvider),
              ref.read(onboardingSeenProvider),
            ),
            child: child,
          ),
          routes: [
            GoRoute(
              path: '/login',
              builder: (context, state) => const LoginScreen(),
            ),
            GoRoute(
              path: '/register',
              builder: (context, state) => RegisterScreen(
                initialInviteCode:
                    state.uri.queryParameters['code'] ??
                    state.uri.queryParameters['token'],
              ),
            ),
            GoRoute(
              path: '/forgot-password',
              builder: (context, state) => ForgotPasswordScreen(
                // Carried in `extra` rather than the query string so the address
                // never holds the user's email.
                initialEmail: state.extra is String
                    ? state.extra! as String
                    : null,
              ),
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
                  pageBuilder: (context, state) {
                    final registrationStatus = ref
                        .read(sessionProvider)
                        ?.registrationStatus;
                    return NoTransitionPage(
                      child: registrationStatus == RegistrationStatus.pending
                          ? const PendingApprovalScreen(embeddedInShell: true)
                          : const MemberHomeScreen(),
                    );
                  },
                ),
                GoRoute(
                  path: '/member/orders',
                  pageBuilder: (context, state) =>
                      const NoTransitionPage(child: MemberOrdersScreen()),
                ),
                GoRoute(
                  path: '/member/notifications',
                  pageBuilder: (context, state) => const NoTransitionPage(
                    child: NotificationsScreen(
                      title: 'Notifications',
                      embeddedInShell: true,
                      markAllReadLabel: 'Mark all as read',
                    ),
                  ),
                ),
                GoRoute(
                  path: '/member/profile',
                  pageBuilder: (context, state) =>
                      const NoTransitionPage(child: MemberProfileScreen()),
                ),
              ],
            ),
            GoRoute(
              path: '/member/onboarding',
              builder: (context, state) => const MemberOnboardingScreen(),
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
              path: '/account/terms-update',
              builder: (context, state) => const TermsUpdateScreen(),
            ),
            GoRoute(
              path: '/terms-of-service',
              builder: (context, state) => const TermsOfServiceScreen(),
            ),
            GoRoute(
              path: '/member/saved-addresses',
              builder: (context, state) => const SavedAddressesScreen(),
            ),
            GoRoute(
              path: '/help-faqs',
              builder: (context, state) => const HelpFaqsScreen(),
            ),
            GoRoute(
              path: '/delivery-guidelines',
              builder: (context, state) => const DeliveryGuidelinesScreen(),
            ),
            GoRoute(
              path: '/privacy-policy',
              builder: (context, state) => const PrivacyPolicyScreen(),
            ),
            GoRoute(
              path: '/contact-support',
              builder: (context, state) => const ContactSupportScreen(),
            ),
            GoRoute(
              path: '/notification-preferences',
              builder: (context, state) =>
                  const NotificationPreferencesScreen(),
            ),
            GoRoute(
              path: '/account/delete-account',
              builder: (context, state) => const AccountDeletionScreen(),
            ),
            GoRoute(
              path: '/admin/deletion-requests',
              builder: (context, state) => const AdminDeletionRequestsScreen(),
            ),
            GoRoute(
              path: '/account/edit-profile',
              builder: (context, state) => const EditProfileScreen(),
            ),
            GoRoute(
              path: '/account/change-email',
              builder: (context, state) => const ChangeEmailScreen(),
            ),
            GoRoute(
              path: '/account/verify-email',
              builder: (context, state) => const VerifyEmailScreen(),
            ),
            GoRoute(
              path: '/account/change-password',
              builder: (context, state) => const ChangePasswordScreen(),
            ),
            GoRoute(
              path: '/admin/orders/new',
              builder: (context, state) => const AdminCreateOrderScreen(),
            ),
            GoRoute(
              path: '/admin/batches/generate',
              pageBuilder: (context, state) => const NoTransitionPage(
                child: AdminGenerateBatchesFlowScreen(),
              ),
            ),
            GoRoute(
              path: '/admin/batches/:id/edit',
              pageBuilder: (context, state) => NoTransitionPage(
                child: AdminBatchDetailScreen(
                  batchId: state.pathParameters['id']!,
                  startInEditMode: true,
                ),
              ),
            ),
            GoRoute(
              path: '/admin/analytics',
              builder: (context, state) => const AdminAnalyticsScreen(),
            ),
            GoRoute(
              path: '/admin/ai-insights',
              builder: (context, state) => const AdminAiInsightsScreen(),
            ),
            GoRoute(
              path: '/admin/data-retention',
              builder: (context, state) => const AdminDataRetentionScreen(),
            ),
            GoRoute(
              path: '/admin/coverage',
              builder: (context, state) => const AdminCoverageScreen(),
            ),
            GoRoute(
              path: '/admin/invite-codes',
              builder: (context, state) => const AdminInviteCodesScreen(),
            ),
            GoRoute(
              path: '/admin/analytics/riders/:id',
              builder: (context, state) {
                final extra = state.extra as Map<String, dynamic>?;
                return AdminRiderDetailScreen(
                  riderId: state.pathParameters['id']!,
                  from: extra?['from'] as String?,
                  to: extra?['to'] as String?,
                  riderName: extra?['name'] as String?,
                );
              },
            ),
            ShellRoute(
              builder: (context, state, child) => AdminShellScreen(
                currentLocation: state.uri.path,
                child: child,
              ),
              routes: [
                GoRoute(
                  path: '/admin',
                  pageBuilder: (context, state) =>
                      const NoTransitionPage(child: AdminHomeScreen()),
                ),
                GoRoute(
                  path: '/admin/orders',
                  pageBuilder: (context, state) => NoTransitionPage(
                    child: AdminOrdersScreen(
                      initialTab: state.uri.queryParameters['tab'] ?? 'batches',
                    ),
                  ),
                ),
                GoRoute(
                  path: '/admin/batches/:id',
                  pageBuilder: (context, state) => NoTransitionPage(
                    child: AdminBatchDetailScreen(
                      batchId: state.pathParameters['id']!,
                      embeddedInShell: true,
                    ),
                  ),
                ),
                GoRoute(
                  path: '/admin/notifications',
                  pageBuilder: (context, state) => const NoTransitionPage(
                    child: NotificationsScreen(
                      title: 'Notifications',
                      embeddedInShell: true,
                      markAllReadLabel: 'Mark all as read',
                    ),
                  ),
                ),
                GoRoute(
                  path: '/admin/profile',
                  pageBuilder: (context, state) =>
                      const NoTransitionPage(child: AdminProfileScreen()),
                ),
              ],
            ),
            GoRoute(
              path: '/admin/bookings/:id',
              builder: (context, state) =>
                  BookingDetailScreen(bookingId: state.pathParameters['id']!),
            ),
            ShellRoute(
              builder: (context, state, child) => RiderShellScreen(
                currentLocation: state.uri.path,
                child: child,
              ),
              routes: [
                GoRoute(
                  path: '/rider',
                  pageBuilder: (context, state) =>
                      const NoTransitionPage(child: RiderHomeScreen()),
                ),
                GoRoute(
                  path: '/rider/history',
                  pageBuilder: (context, state) => const NoTransitionPage(
                    child: RiderDeliveryHistoryScreen(),
                  ),
                ),
                GoRoute(
                  path: '/rider/notifications',
                  pageBuilder: (context, state) => const NoTransitionPage(
                    child: NotificationsScreen(
                      title: 'Notifications',
                      embeddedInShell: true,
                      markAllReadLabel: 'Mark all as read',
                    ),
                  ),
                ),
                GoRoute(
                  path: '/rider/profile',
                  pageBuilder: (context, state) =>
                      const NoTransitionPage(child: RiderProfileScreen()),
                ),
              ],
            ),
            GoRoute(
              path: '/rider/route',
              builder: (context, state) => RiderRouteScreen(
                initialBatchId: state.uri.queryParameters['batchId'],
              ),
            ),
            GoRoute(
              path: '/rider/execute/:orderId/:stopId',
              builder: (context, state) => DeliveryExecutionScreen(
                orderId: state.pathParameters['orderId']!,
                stopId: state.pathParameters['stopId']!,
                routeStop: state.extra is RouteStop
                    ? state.extra! as RouteStop
                    : null,
              ),
            ),
            GoRoute(
              path: '/rider/earnings',
              builder: (context, state) => const RiderEarningsScreen(),
            ),
            GoRoute(
              path: '/rider/bookings/:id',
              builder: (context, state) =>
                  BookingDetailScreen(bookingId: state.pathParameters['id']!),
            ),
            GoRoute(
              path: '/rider/pod/:orderId/:stopId',
              builder: (context, state) => DeliveryPodScreen(
                orderId: state.pathParameters['orderId']!,
                stopId: state.pathParameters['stopId']!,
                routeStop: state.extra is RouteStop
                    ? state.extra! as RouteStop
                    : null,
              ),
            ),
            GoRoute(
              path: '/rider/pickup-proof/:orderId/:stopId',
              builder: (context, state) => PickupProofScreen(
                orderId: state.pathParameters['orderId']!,
                stopId: state.pathParameters['stopId']!,
                routeStop: state.extra is RouteStop
                    ? state.extra! as RouteStop
                    : null,
              ),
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
    _router.dispose();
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
    PushNotifications.onSelected = _openLocalNotification;
    unawaited(PushNotifications.initialise());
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
    final session = ref.read(sessionProvider);
    final data = Map<String, dynamic>.from(message.data);
    if (!isPushForSession(session, data)) return;
    final route = resolveNotificationRoute(session, data);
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
    final data = Map<String, dynamic>.from(message.data);
    // Neither the SnackBar nor the tray copy for someone else's push.
    if (!isPushForSession(session, data)) return;

    // Post it to the phone's notification shade too. Android suppresses the
    // tray entry for messages that arrive while the app is in the foreground,
    // so without this the update only ever existed inside the app.
    unawaited(PushNotifications.showForeground(message));

    final route = resolveNotificationRoute(session, data);
    _scaffoldMessengerKey.currentState?.showSnackBar(
      buildForegroundNotificationSnackBar(
        title: notification.title ?? notification.body ?? 'New update',
        onOpen: route == null ? null : () => _router.go(route),
      ),
    );
  }

  /// Routes a tap on a notification this app posted itself, matching what
  /// [FirebaseMessaging.onMessageOpenedApp] does for tray messages.
  void _openLocalNotification(Map<String, dynamic> data) {
    final session = ref.read(sessionProvider);
    if (!isPushForSession(session, data)) return;
    final route = resolveNotificationRoute(session, data);
    if (route != null && route.isNotEmpty) {
      _router.go(route);
    }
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
