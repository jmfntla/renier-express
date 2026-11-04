// Visual harness for the reskin: renders screens with the real theme and
// fonts into test_visual/shots/*.png. Run with --update-goldens; see
// docs/design/VISUAL-REFRESH.md. Lives outside test/ so the default suite
// never runs it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renier_express/config/app_theme.dart';
import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/screens/admin/admin_home_screen.dart';
import 'package:renier_express/screens/admin/admin_ai_insights_screen.dart';
import 'package:renier_express/screens/admin/admin_analytics_screen.dart';
import 'package:renier_express/screens/admin/admin_invite_codes_screen.dart';
import 'package:renier_express/screens/admin/admin_profile_screen.dart';
import 'package:renier_express/screens/auth/account_status_screen.dart';
import 'package:renier_express/screens/auth/forgot_password_screen.dart';
import 'package:renier_express/screens/auth/pending_approval_screen.dart';
import 'package:renier_express/screens/common/notification_preferences_screen.dart';
import 'package:renier_express/screens/common/support_screens.dart';
import 'package:renier_express/screens/common/terms_of_service_screen.dart';
import 'package:renier_express/screens/member/member_onboarding_screen.dart';
import 'package:renier_express/screens/rider/rider_delivery_history_screen.dart';
import 'package:renier_express/screens/rider/rider_earnings_screen.dart';
import 'package:renier_express/screens/rider/rider_profile_screen.dart';
import 'package:renier_express/screens/admin/admin_orders_screen.dart';
import 'package:renier_express/screens/auth/login_screen.dart';
import 'package:renier_express/screens/auth/register_screen.dart';
import 'package:renier_express/screens/common/notifications_screen.dart';
import 'package:renier_express/screens/member/member_orders_screen.dart';
import 'package:renier_express/screens/member/member_profile_screen.dart';
import 'package:renier_express/screens/member/saved_addresses_screen.dart';
import 'package:renier_express/screens/member/create_booking_screen.dart';
import 'package:renier_express/screens/member/member_home_screen.dart';
import 'package:renier_express/screens/rider/rider_home_screen.dart';
import 'package:renier_express/screens/rider/rider_route_screen.dart';
import '../test/booking_test_support.dart';

import 'shot_support.dart';

void main() {
  testWidgets('member home', (tester) async {
    await setupShot(tester);
    final repo = ShotRepo();
    await tester.pumpWidget(
      routedApp(
        repo,
        shotUser(UserRole.member, 'Justinn Fontanilla'),
        const MemberHomeScreen(),
        '/member',
      ),
    );
    await shot(tester, 'member_home');
  });

  testWidgets('booking flow', (tester) async {
    await setupShot(tester, height: 1500);
    final repo = ShotRepo();
    await tester.pumpWidget(
      ProviderScope(
        overrides: shotOverrides(
          repo,
          shotUser(UserRole.member, 'Juan Dela Cruz'),
        ),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(),
          builder: scaledShotBuilder,
          home: const CreateBookingScreen(),
        ),
      ),
    );
    await shot(tester, 'booking_1_addresses');
    await fillBookingAddresses(tester);
    await shot(tester, 'booking_1b_filled');
    await tapBooking(tester, TestKeys.bookingNext);
    await shot(tester, 'booking_2_parcel');
    await fillBookingParcel(tester);
    await tapBooking(tester, TestKeys.bookingNext);
    await shot(tester, 'booking_3_schedule');
    await tapBooking(tester, TestKeys.bookingNext);
    await shot(tester, 'booking_4_review');
  });

  testWidgets('rider home', (tester) async {
    await setupShot(tester);
    final repo = ShotRepo();
    await tester.pumpWidget(
      routedApp(
        repo,
        shotUser(UserRole.rider, 'Dino Rider'),
        const RiderHomeScreen(),
        '/rider',
      ),
    );
    await shot(tester, 'rider_home');
  });

  testWidgets('admin home', (tester) async {
    await setupShot(tester);
    final repo = ShotRepo();
    await tester.pumpWidget(
      routedApp(
        repo,
        shotUser(UserRole.admin, 'Renier Admin'),
        const AdminHomeScreen(),
        '/admin',
      ),
    );
    await shot(tester, 'admin_home');
  });

  testWidgets('rider route', (tester) async {
    await setupShot(tester, height: 1500);
    final repo = ShotRepo();
    await tester.pumpWidget(
      routedApp(
        repo,
        shotUser(UserRole.rider, 'Dino Rider'),
        const RiderRouteScreen(initialBatchId: 'batch-1'),
        '/rider/route',
      ),
    );
    await shot(tester, 'rider_route');
  });

  // Screens rendered as-is: whatever data the repo above does not stub shows
  // the screen's own empty or error state, which is worth seeing too.
  final simple = <String, (UserRole, Widget)>{
    'login': (UserRole.member, const LoginScreen()),
    'register': (UserRole.member, const RegisterScreen()),
    'member_orders': (UserRole.member, const MemberOrdersScreen()),
    'member_profile': (UserRole.member, const MemberProfileScreen()),
    'saved_addresses': (UserRole.member, const SavedAddressesScreen()),
    'notifications': (
      UserRole.member,
      const NotificationsScreen(title: 'Notifications'),
    ),
    'admin_orders': (UserRole.admin, const AdminOrdersScreen()),
    'admin_analytics': (UserRole.admin, const AdminAnalyticsScreen()),
    'admin_ai_insights': (UserRole.admin, const AdminAiInsightsScreen()),
    'admin_invite_codes': (UserRole.admin, const AdminInviteCodesScreen()),
    'admin_profile': (UserRole.admin, const AdminProfileScreen()),
    'rider_profile': (UserRole.rider, const RiderProfileScreen()),
    'rider_history': (UserRole.rider, const RiderDeliveryHistoryScreen()),
    'rider_earnings': (UserRole.rider, const RiderEarningsScreen()),
    'forgot_password': (UserRole.member, const ForgotPasswordScreen()),
    'pending_approval': (UserRole.member, const PendingApprovalScreen()),
    'account_suspended': (
      UserRole.member,
      const AccountStatusScreen(mode: 'suspended'),
    ),
    'account_rejected': (
      UserRole.member,
      const AccountStatusScreen(mode: 'rejected'),
    ),
    'notification_prefs': (
      UserRole.member,
      const NotificationPreferencesScreen(),
    ),
    'help_faqs': (UserRole.member, const HelpFaqsScreen()),
    'terms': (UserRole.member, const TermsOfServiceScreen()),
    'member_onboarding': (UserRole.member, const MemberOnboardingScreen()),
  };
  for (final entry in simple.entries) {
    testWidgets(entry.key, (tester) async {
      await setupShot(
        tester,
        height: entry.key == 'admin_ai_insights' ? 2400 : 1100,
      );
      final repo = ShotRepo();
      await tester.pumpWidget(
        routedApp(
          repo,
          shotUser(entry.value.$1, 'Justinn Fontanilla'),
          entry.value.$2,
          '/${entry.key}',
        ),
      );
      await shot(tester, entry.key);
      if (entry.key == 'admin_ai_insights') {
        expect(find.text('Booking predictions'), findsOneWidget);
        expect(find.text('Estimated delivery time'), findsOneWidget);
        expect(find.text('2.5 bookings/day'), findsOneWidget);
        expect(find.text('8.5 min'), findsOneWidget);
        expect(find.text('Predicted bookings, next 14 days'), findsOneWidget);
        expect(find.text('Oct 3'), findsOneWidget);
        expect(find.text('Oct 16'), findsOneWidget);
        expect(find.byType(FractionallySizedBox), findsNWidgets(28));
      }
    });
  }
}
