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
    testWidgets('renders All/Active/Delivered/Cancelled chips', (tester) async {
      final repo = _StubRepository();
      await tester.pumpWidget(_wrap(const MemberOrdersScreen(), repo));
      await tester.pumpAndSettle();

      expect(find.text('All'), findsOneWidget);
      expect(find.text('Active'), findsOneWidget);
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

    testWidgets('tapping Active chip selects it', (tester) async {
      final repo = _StubRepository();
      await tester.pumpWidget(_wrap(const MemberOrdersScreen(), repo));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Active'));
      await tester.pump();

      final activeChip = tester.widget<ChoiceChip>(
        find.byKey(TestKeys.memberOrdersFilterActive),
      );
      expect(activeChip.selected, isTrue);
    });
  });

  group('RiderDeliveryHistoryScreen — filter chip cycling', () {
    testWidgets('date filter starts at All Dates and cycles correctly', (
      tester,
    ) async {
      final repo = _StubRepository();
      await tester.pumpWidget(
        _wrap(const RiderDeliveryHistoryScreen(), repo, role: UserRole.rider),
      );
      await tester.pumpAndSettle();

      expect(find.text('All Dates'), findsOneWidget);

      await tester.tap(find.text('All Dates'));
      await tester.pump();
      expect(find.text('Today'), findsOneWidget);

      await tester.tap(find.text('Today'));
      await tester.pump();
      expect(find.text('This Week'), findsOneWidget);

      await tester.tap(find.text('This Week'));
      await tester.pump();
      expect(find.text('This Month'), findsOneWidget);

      await tester.tap(find.text('This Month'));
      await tester.pump();
      expect(find.text('All Dates'), findsOneWidget);
    });

    testWidgets('status filter starts at All Status and cycles correctly', (
      tester,
    ) async {
      final repo = _StubRepository();
      await tester.pumpWidget(
        _wrap(const RiderDeliveryHistoryScreen(), repo, role: UserRole.rider),
      );
      await tester.pumpAndSettle();

      expect(find.text('All Status'), findsOneWidget);

      await tester.tap(find.text('All Status'));
      await tester.pump();
      expect(find.text('Delivered'), findsOneWidget);

      await tester.tap(find.text('Delivered'));
      await tester.pump();
      // 'Failed' also appears as a stats-card label, so at least one is the chip.
      expect(find.text('Failed'), findsAtLeastNWidgets(1));

      // Tap the OutlinedButton that cycles the status filter (not the stats label).
      await tester.tap(
        find
            .ancestor(
              of: find.text('Failed'),
              matching: find.byType(OutlinedButton),
            )
            .first,
      );
      await tester.pump();
      expect(find.text('All Status'), findsOneWidget);
    });
  });
}
