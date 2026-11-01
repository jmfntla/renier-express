import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:renier_express/config/app_theme.dart';
import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/screens/rider/rider_home_screen.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';

import 'support/form_test_fonts.dart';

class _Repository extends BackendRepository {
  _Repository() : super(ApiClient());

  bool failRoute = true;
  bool failEarnings = true;
  int routeCalls = 0;
  int earningsCalls = 0;
  int historyCalls = 0;
  int notificationCalls = 0;

  @override
  Future<List<RouteStop>> riderTodayRoute(
    String accessToken, {
    bool forceRefresh = false,
  }) async {
    routeCalls++;
    if (failRoute) throw StateError('Route unavailable');
    return [];
  }

  @override
  Future<RiderEarningsSummary> riderEarnings(
    String accessToken, {
    bool forceRefresh = false,
  }) async {
    earningsCalls++;
    if (failEarnings) throw StateError('Earnings unavailable');
    return const RiderEarningsSummary(
      totalCompleted: 3,
      totalEarningsPhp: 150,
      todayCompleted: 3,
      todayEarningsPhp: 150,
      history: [],
    );
  }

  @override
  Future<RiderDeliveryHistory> riderDeliveries(
    String accessToken, {
    bool forceRefresh = false,
  }) async {
    historyCalls++;
    throw StateError('History unavailable');
  }

  @override
  Future<List<NotificationItem>> notifications(
    String accessToken, {
    bool forceRefresh = false,
    int? limit,
    int? offset,
  }) async {
    notificationCalls++;
    throw StateError('Notifications unavailable');
  }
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

Future<void> _mount(WidgetTester tester, _Repository repository) async {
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
        sessionProvider.overrideWith((ref) => _Session(repository, ref)),
      ],
      child: MaterialApp(
        theme: buildAppTheme(),
        home: const Scaffold(body: RiderHomeScreen()),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
}

Future<void> _refresh(WidgetTester tester) async {
  await tester
      .widget<RefreshIndicator>(find.byType(RefreshIndicator))
      .onRefresh();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
  await tester.pump();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(installFormTestFonts);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('concurrent home and preload failures are handled and recover', (
    tester,
  ) async {
    final repository = _Repository();
    await _mount(tester, repository);

    expect(find.byKey(TestKeys.riderHomeError), findsOneWidget);
    expect(tester.takeException(), isNull);
    // Use the real preloader: every warm-up request also fails, without HTTP.
    expect(repository.routeCalls, 2);
    expect(repository.earningsCalls, 2);
    expect(repository.historyCalls, 1);
    expect(repository.notificationCalls, 2);

    await _refresh(tester);
    expect(find.byKey(TestKeys.riderHomeError), findsOneWidget);
    expect(tester.takeException(), isNull);

    // A failed background poll must also stay contained.
    await tester.pump(const Duration(seconds: 60));
    await tester.pump();
    expect(repository.routeCalls, 4);
    expect(repository.earningsCalls, 4);
    expect(tester.takeException(), isNull);

    repository
      ..failRoute = false
      ..failEarnings = false;
    await _refresh(tester);

    expect(find.byKey(TestKeys.riderHomeError), findsNothing);
    expect(find.byKey(TestKeys.riderHomeEarningsCard), findsOneWidget);
    expect(find.textContaining(RegExp(r'PHP\s*150 today')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('earnings failure keeps the existing error card and recovers', (
    tester,
  ) async {
    final repository = _Repository()..failRoute = false;
    await _mount(tester, repository);

    expect(find.text('Earnings unavailable'), findsOneWidget);
    expect(tester.takeException(), isNull);

    repository.failEarnings = false;
    await _refresh(tester);

    expect(find.text('Earnings unavailable'), findsNothing);
    expect(find.textContaining(RegExp(r'PHP\s*150 today')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
