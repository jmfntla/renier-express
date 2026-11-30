import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:renier_express/app.dart';
import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/screens/rider/rider_earnings_screen.dart';
import 'package:renier_express/screens/rider/rider_home_screen.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';

import 'support/form_test_fonts.dart';

class _Repository extends BackendRepository {
  _Repository() : super(ApiClient());

  int earningsCalls = 0;

  @override
  Future<AccountProfile> me(String accessToken) async => const AccountProfile(
    id: 'rider-1',
    fullName: 'Dino Rider',
    email: 'rider@example.com',
    contactNumber: '09171234567',
  );

  @override
  Future<List<RouteStop>> riderTodayRoute(
    String accessToken, {
    bool forceRefresh = false,
  }) async => const [];

  @override
  Future<RiderEarningsSummary> riderEarnings(
    String accessToken, {
    bool forceRefresh = false,
  }) async {
    earningsCalls++;
    return const RiderEarningsSummary(
      totalCompleted: 36,
      totalEarningsPhp: 1800,
      todayCompleted: 0,
      todayEarningsPhp: 0,
      history: [],
    );
  }

  @override
  Future<RiderDeliveryHistory> riderDeliveries(
    String accessToken, {
    bool forceRefresh = false,
  }) async => throw StateError('History not needed here');

  @override
  Future<List<NotificationItem>> notifications(
    String accessToken, {
    bool forceRefresh = false,
    int? limit,
    int? offset,
  }) async => const [];
}

class _Session extends SessionNotifier {
  _Session(super.repository, super.ref) {
    state = const SessionUser(
      id: 'rider-1',
      email: 'rider@example.com',
      fullName: 'Dino Rider',
      role: UserRole.rider,
      registrationStatus: RegistrationStatus.approved,
      isActive: true,
      accessToken: 'fake-token',
    );
  }
}

// Mounts the whole app so the tap goes through the real GoRouter and the
// rider ShellRoute, which is where the wrong destination lived.
Future<void> _pumpApp(WidgetTester tester, _Repository repository) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        backendRepositoryProvider.overrideWithValue(repository),
        onboardingSeenProvider.overrideWith((ref) => true),
        sessionProvider.overrideWith((ref) => _Session(repository, ref)),
      ],
      child: const RenierExpressApp(),
    ),
  );
  await _settle(tester);
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

Future<void> _tapEarningsCard(WidgetTester tester) async {
  final card = find.byKey(TestKeys.riderHomeEarningsCard);
  await tester.ensureVisible(card);
  await tester.tap(card);
  await _settle(tester);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(installFormTestFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  // Assert on the mounted screen: after a push, currentConfiguration.uri still
  // reads the base path, so it cannot tell us where the tap went.
  testWidgets('earnings card opens the Earnings screen', (tester) async {
    await _pumpApp(tester, _Repository());
    expect(find.byType(RiderHomeScreen), findsOneWidget);

    await _tapEarningsCard(tester);

    expect(find.byType(RiderEarningsScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('back from Earnings returns to Rider Home', (tester) async {
    final repository = _Repository();
    await _pumpApp(tester, repository);
    await _tapEarningsCard(tester);
    expect(find.byType(RiderEarningsScreen), findsOneWidget);
    final callsBeforeBack = repository.earningsCalls;

    // The back button calls Navigator.pop, which only works if the screen was
    // pushed on top of the shell rather than reached with go.
    await tester.tap(find.byKey(TestKeys.riderEarningsBack));
    await _settle(tester);

    expect(find.byType(RiderEarningsScreen), findsNothing);
    expect(find.byType(RiderHomeScreen), findsOneWidget);
    expect(find.byKey(TestKeys.riderHomeEarningsCard), findsOneWidget);
    // Home refreshes on return so today's figure is current.
    expect(repository.earningsCalls, greaterThan(callsBeforeBack));
    expect(tester.takeException(), isNull);
  });
}
