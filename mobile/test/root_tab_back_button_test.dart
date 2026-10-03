import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:renier_express/app.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';

class _StubRepository extends BackendRepository {
  _StubRepository() : super(ApiClient());

  @override
  Future<AccountProfile> me(String accessToken) async => const AccountProfile(
    id: 'test-id',
    fullName: 'Test User',
    email: 'test@example.com',
    contactNumber: '09171234567',
  );

  @override
  Future<List<NotificationItem>> notifications(
    String accessToken, {
    bool forceRefresh = false,
    int? limit,
    int? offset,
  }) async => const [];
}

SessionUser _user({
  required UserRole role,
  RegistrationStatus registrationStatus = RegistrationStatus.approved,
  bool isActive = true,
}) => SessionUser(
  id: 'test-id',
  email: 'test@example.com',
  fullName: 'Test User',
  role: role,
  registrationStatus: registrationStatus,
  isActive: isActive,
  accessToken: '',
);

class _FakeSessionNotifier extends SessionNotifier {
  _FakeSessionNotifier(SessionUser? user, BackendRepository repo, Ref ref)
    : super(repo, ref) {
    state = user;
  }
}

Future<GoRouter> _pumpApp(
  WidgetTester tester,
  SessionUser? user, {
  bool onboardingSeen = true,
}) async {
  final repo = _StubRepository();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        backendRepositoryProvider.overrideWithValue(repo),
        onboardingSeenProvider.overrideWith((ref) => onboardingSeen),
        sessionProvider.overrideWith(
          (ref) => _FakeSessionNotifier(user, repo, ref),
        ),
      ],
      child: const RenierExpressApp(),
    ),
  );
  await _settle(tester);
  return GoRouter.of(tester.element(find.byType(Navigator).first));
}

// Imperative pushes do not update currentConfiguration.uri. A shell also keeps
// its nested matches inside ShellRouteMatch, so follow those to the leaf.
String _currentPath(GoRouter router) {
  RouteMatchBase match =
      router.routerDelegate.currentConfiguration.matches.last;
  while (match is ShellRouteMatch) {
    match = match.matches.last;
  }
  return match.matchedLocation;
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  testWidgets('back from each member non-home tab returns to /member', (
    tester,
  ) async {
    final router = await _pumpApp(tester, _user(role: UserRole.member));
    for (final tab in [
      '/member/orders',
      '/member/notifications',
      '/member/profile',
    ]) {
      router.go(tab);
      await _settle(tester);
      expect(_currentPath(router), tab);

      expect(await tester.binding.handlePopRoute(), isTrue, reason: tab);
      await _settle(tester);
      expect(_currentPath(router), '/member', reason: tab);
    }
  });

  testWidgets('back from each rider non-home tab returns to /rider', (
    tester,
  ) async {
    final router = await _pumpApp(tester, _user(role: UserRole.rider));
    for (final tab in [
      '/rider/history',
      '/rider/notifications',
      '/rider/profile',
    ]) {
      router.go(tab);
      await _settle(tester);
      expect(_currentPath(router), tab);

      expect(await tester.binding.handlePopRoute(), isTrue, reason: tab);
      await _settle(tester);
      expect(_currentPath(router), '/rider', reason: tab);
    }
  });

  testWidgets('back from each admin non-home tab returns to /admin', (
    tester,
  ) async {
    final router = await _pumpApp(tester, _user(role: UserRole.admin));
    for (final tab in [
      '/admin/orders',
      '/admin/notifications',
      '/admin/profile',
    ]) {
      router.go(tab);
      await _settle(tester);
      expect(_currentPath(router), tab);

      expect(await tester.binding.handlePopRoute(), isTrue, reason: tab);
      await _settle(tester);
      expect(_currentPath(router), '/admin', reason: tab);
    }
  });

  testWidgets('back from a role home tab is not handled', (tester) async {
    for (final role in [UserRole.member, UserRole.rider, UserRole.admin]) {
      final router = await _pumpApp(tester, _user(role: role));
      final home = '/${role.name}';
      expect(_currentPath(router), home);

      expect(await tester.binding.handlePopRoute(), isFalse, reason: home);
      expect(_currentPath(router), home);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('back from a pushed shell route returns to the Manage tab', (
    tester,
  ) async {
    final router = await _pumpApp(tester, _user(role: UserRole.admin));
    router.go('/admin/orders');
    await _settle(tester);
    router.push('/admin/batches/test-batch');
    await _settle(tester);
    expect(_currentPath(router), '/admin/batches/test-batch');

    expect(await tester.binding.handlePopRoute(), isTrue);
    await _settle(tester);
    expect(_currentPath(router), '/admin/orders');
  });

  testWidgets('back from a pending member profile returns to /member', (
    tester,
  ) async {
    final router = await _pumpApp(
      tester,
      _user(
        role: UserRole.member,
        registrationStatus: RegistrationStatus.pending,
      ),
    );
    router.go('/member/profile');
    await _settle(tester);
    expect(_currentPath(router), '/member/profile');

    expect(await tester.binding.handlePopRoute(), isTrue);
    await _settle(tester);
    expect(_currentPath(router), '/member');
  });

  testWidgets('back from signed-out registration returns to login', (
    tester,
  ) async {
    final router = await _pumpApp(tester, null);
    expect(_currentPath(router), '/login');
    router.go('/register');
    await _settle(tester);
    expect(_currentPath(router), '/register');

    expect(await tester.binding.handlePopRoute(), isTrue);
    await _settle(tester);
    expect(_currentPath(router), '/login');
  });

  testWidgets(
    'back from direct account and detail pages returns to role home',
    (tester) async {
      final cases = <(UserRole, String)>[
        (UserRole.member, '/account/edit-profile'),
        (UserRole.member, '/member/bookings/new'),
        (UserRole.admin, '/admin/batches/test-batch'),
        (UserRole.admin, '/admin/analytics'),
        (UserRole.rider, '/rider/route'),
      ];
      for (final (role, path) in cases) {
        final router = await _pumpApp(tester, _user(role: role));
        router.go(path);
        await _settle(tester);
        expect(_currentPath(router), path);

        expect(await tester.binding.handlePopRoute(), isTrue, reason: path);
        await _settle(tester);
        expect(_currentPath(router), '/${role.name}', reason: path);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    },
  );

  testWidgets('back from a pushed account page returns to its source tab', (
    tester,
  ) async {
    final router = await _pumpApp(tester, _user(role: UserRole.member));
    router.go('/member/profile');
    await _settle(tester);
    router.push('/account/edit-profile');
    await _settle(tester);
    expect(_currentPath(router), '/account/edit-profile');

    expect(await tester.binding.handlePopRoute(), isTrue);
    await _settle(tester);
    expect(_currentPath(router), '/member/profile');
  });

  testWidgets('back from login is not handled', (tester) async {
    final router = await _pumpApp(tester, null);
    expect(_currentPath(router), '/login');

    expect(await tester.binding.handlePopRoute(), isFalse);
    expect(_currentPath(router), '/login');
  });

  testWidgets('required onboarding cannot close the app or bypass the gate', (
    tester,
  ) async {
    final router = await _pumpApp(
      tester,
      _user(role: UserRole.member),
      onboardingSeen: false,
    );
    expect(_currentPath(router), '/member/onboarding');

    expect(await tester.binding.handlePopRoute(), isTrue);
    await _settle(tester);
    expect(_currentPath(router), '/member/onboarding');
  });

  testWidgets('a blocked account cannot bypass its status screen with back', (
    tester,
  ) async {
    for (final user in [
      _user(
        role: UserRole.member,
        registrationStatus: RegistrationStatus.rejected,
      ),
      _user(role: UserRole.member, isActive: false),
    ]) {
      final router = await _pumpApp(tester, user);
      final statusPath = _currentPath(router);
      expect(statusPath, startsWith('/account-status/'));

      expect(await tester.binding.handlePopRoute(), isTrue);
      await _settle(tester);
      expect(_currentPath(router), statusPath);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });
}
