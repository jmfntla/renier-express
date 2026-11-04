import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:renier_express/config/app_theme.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/screens/admin/admin_analytics_screen.dart';
import 'package:renier_express/screens/admin/admin_rider_detail_screen.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';

import 'support/form_test_fonts.dart';

class _Repository extends BackendRepository {
  _Repository() : super(ApiClient());

  @override
  Future<AdminDashboardSummary> adminDashboard(
    String accessToken, {
    bool forceRefresh = false,
    String? from,
    String? to,
  }) async => const AdminDashboardSummary(
    totalDeliveriesToday: 12,
    activeBatches: 2,
    availableRiders: 3,
    pendingBookings: 5,
    totalOrders: 120,
    completedOrders: 100,
    inTransitOrders: 8,
    failedOrders: 4,
    ordersToday: 12,
    completedToday: 9,
    inTransitToday: 2,
    failedToday: 1,
    completionRatePercent: 83,
    trainingDataCount: 6806,
    weeklyVolume: [WeeklyVolumePoint(date: '2026-10-26', orderCount: 14)],
    riderLeaderboard: [
      RiderLeaderboardEntry(
        riderProfileId: 'rider-1',
        riderName: 'Pedro Penduko',
        completedDeliveries: 42,
      ),
    ],
  );

  @override
  Future<RiderAnalyticsSummary> riderAnalytics(
    String accessToken,
    String riderId, {
    String? from,
    String? to,
    bool forceRefresh = false,
  }) async => RiderAnalyticsSummary(
    riderProfileId: riderId,
    riderName: 'Pedro Penduko',
    completedDeliveries: 42,
    failedAttempts: 2,
    completionRate: 95,
    batchesAssigned: 6,
    deliveriesByDate: const [RiderDailyDelivery(date: '2026-10-26', count: 7)],
    dateRangeFrom: '2026-10-26',
    dateRangeTo: '2026-11-01',
  );
}

class _Session extends SessionNotifier {
  _Session(super.repo, super.ref) {
    state = const SessionUser(
      id: 'admin-1',
      fullName: 'Renier Admin',
      email: 'admin@example.test',
      contactNumber: '09171234567',
      role: UserRole.admin,
      registrationStatus: RegistrationStatus.approved,
      isActive: true,
      accessToken: 'admin-token',
    );
  }
}

void main() {
  setUpAll(installFormTestFonts);
  setUp(() {
    dotenv.loadFromString(
      envString: 'API_BASE_URL=https://renier-api-staging.up.railway.app',
    );
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  for (final scale in [1.0, 1.15, 1.3]) {
    for (final riderDetail in [false, true]) {
      final screenName = riderDetail ? 'rider detail' : 'analytics';
      testWidgets('$screenName at 390x850 with real fonts and scale $scale', (
        tester,
      ) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 850);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final theme = buildAppTheme();
        await tester.runAsync(() => GoogleFonts.pendingFonts());
        final repo = _Repository();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              backendRepositoryProvider.overrideWithValue(repo),
              sessionProvider.overrideWith((ref) => _Session(repo, ref)),
            ],
            child: MaterialApp(
              theme: theme,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
              home: riderDetail
                  ? const AdminRiderDetailScreen(
                      riderId: 'rider-1',
                      riderName: 'Pedro Penduko',
                    )
                  : const AdminAnalyticsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text(riderDetail ? 'Completion rate' : 'Completion rate'),
          findsOneWidget,
        );
        expect(find.text(riderDetail ? '95%' : '83%'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
