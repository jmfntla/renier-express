import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/screens/member/member_orders_screen.dart';
import 'package:renier_express/screens/rider/rider_delivery_history_screen.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';
import 'package:renier_express/widgets/app_ui.dart';

class _StubRepository extends BackendRepository {
  _StubRepository() : super(ApiClient());

  @override
  Future<ResultPage<BookingSummary>> memberBookings(
    String accessToken, {
    bool forceRefresh = false,
    int? limit,
    int? offset,
    String? search,
  }) async => const ResultPage.empty();

  @override
  Future<RiderDeliveryHistory> riderDeliveries(
    String accessToken, {
    bool forceRefresh = false,
  }) async {
    return const RiderDeliveryHistory(
      total: 0,
      completed: 0,
      failed: 0,
      deliveries: [],
    );
  }
}

SessionUser _fakeUser(UserRole role) {
  return SessionUser(
    id: 'test-id',
    email: 'test@example.com',
    fullName: 'Test User',
    role: role,
    registrationStatus: RegistrationStatus.approved,
    isActive: true,
    accessToken: 'fake-token',
  );
}

class _FakeSessionNotifier extends SessionNotifier {
  _FakeSessionNotifier(SessionUser user, BackendRepository repo, Ref ref)
    : super(repo, ref) {
    state = user;
  }
}

GoRouter _router(Widget screen) {
  return GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (ctx, _) => AppShell(child: screen),
      ),
      GoRoute(path: '/member', builder: (ctx, _) => const SizedBox()),
      GoRoute(
        path: '/member/notifications',
        builder: (ctx, _) => const SizedBox(),
      ),
      GoRoute(path: '/rider', builder: (ctx, _) => const SizedBox()),
      GoRoute(
        path: '/rider/notifications',
        builder: (ctx, _) => const SizedBox(),
      ),
    ],
  );
}

Widget _wrap(
  Widget screen,
  _StubRepository repo, {
  UserRole role = UserRole.member,
}) {
  return ProviderScope(
    overrides: [
      backendRepositoryProvider.overrideWithValue(repo),
      sessionProvider.overrideWith(
        (ref) => _FakeSessionNotifier(_fakeUser(role), repo, ref),
      ),
    ],
    child: MaterialApp.router(routerConfig: _router(screen)),
  );
}

void main() {
  group('MemberOrdersScreen — filter chips', () {
    testWidgets('renders All/Ongoing/Delivered/Cancelled chips', (tester) async {
      final repo = _StubRepository();
      await tester.pumpWidget(_wrap(const MemberOrdersScreen(), repo));
      await tester.pumpAndSettle();

      expect(find.text('All'), findsOneWidget);
      expect(find.text('Ongoing'), findsOneWidget);
      expect(find.text('Delivered'), findsOneWidget);
      expect(find.text('Cancelled'), findsOneWidget);
    });

    testWidgets('All chip is selected by default', (tester) async {
      final repo = _StubRepository();
      await tester.pumpWidget(_wrap(const MemberOrdersScreen(), repo));
      await tester.pumpAndSettle();

      final allChip = tester.widget<ChoiceChip>(
        find.byKey(TestKeys.memberOrdersFilterAll),
      );
      expect(allChip.selected, isTrue);
    });

    testWidgets('tapping Ongoing chip selects it', (tester) async {
      final repo = _StubRepository();
      await tester.pumpWidget(_wrap(const MemberOrdersScreen(), repo));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Ongoing'));
      await tester.pump();

      final activeChip = tester.widget<ChoiceChip>(
        find.byKey(TestKeys.memberOrdersFilterActive),
      );
      expect(activeChip.selected, isTrue);
    });
  });

  group('RiderDeliveryHistoryScreen — filter chips', () {
    testWidgets('shows the three filters at their defaults', (tester) async {
      final repo = _StubRepository();
      await tester.pumpWidget(
        _wrap(const RiderDeliveryHistoryScreen(), repo, role: UserRole.rider),
      );
      await tester.pumpAndSettle();

      expect(find.text('All batches'), findsOneWidget);
      expect(find.text('All statuses'), findsOneWidget);
      expect(find.text('Pickup and delivery'), findsOneWidget);
    });

    testWidgets('status filter applies the choice picked in the sheet', (
      tester,
    ) async {
      final repo = _StubRepository();
      await tester.pumpWidget(
        _wrap(const RiderDeliveryHistoryScreen(), repo, role: UserRole.rider),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('All statuses'));
      await tester.pumpAndSettle();
      expect(find.text('Filter by status'), findsOneWidget);

      // 'Current' is unique to the sheet; 'Completed' and 'Failed' also appear
      // as stats-card labels behind it.
      await tester.tap(find.text('Current'));
      await tester.pumpAndSettle();

      expect(find.text('Current'), findsOneWidget);
      expect(find.text('All statuses'), findsNothing);
    });

    testWidgets('assignment filter applies the choice picked in the sheet', (
      tester,
    ) async {
      final repo = _StubRepository();
      await tester.pumpWidget(
        _wrap(const RiderDeliveryHistoryScreen(), repo, role: UserRole.rider),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Pickup and delivery'));
      await tester.pumpAndSettle();
      expect(find.text('Filter by assignment'), findsOneWidget);

      await tester.tap(find.text('Pickup only'));
      await tester.pumpAndSettle();

      expect(find.text('Pickup only'), findsOneWidget);
      expect(find.text('Pickup and delivery'), findsNothing);
    });
  });
}
