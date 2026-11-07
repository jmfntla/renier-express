import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:renier_express/app.dart';
import 'package:renier_express/screens/common/terms_update_screen.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/screens/auth/verify_email_screen.dart';
import 'package:renier_express/screens/common/account_deletion_screen.dart';
import 'package:renier_express/screens/common/account_settings_screens.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';

/// These tests drive the real [RenierExpressApp] router rather than a
/// hand-built one, because the bug they cover lived in the router's redirect:
/// `/account/verify-email` was a declared route that the role guard bounced
/// back to the role home, so every test over a local `GoRouter` passed while
/// the screen was unreachable in the app.
class _StubRepository extends BackendRepository {
  _StubRepository() : super(ApiClient());

  @override
  Future<AccountDeletionRequest?> deletionRequest(String token) async => null;

  @override
  Future<AccountProfile> me(String accessToken) async {
    return const AccountProfile(
      id: 'test-id',
      fullName: 'Test User',
      email: 'test@example.com',
      contactNumber: '09171234567',
    );
  }

  @override
  Future<List<NotificationItem>> notifications(
    String accessToken, {
    bool forceRefresh = false,
    int? limit,
    int? offset,
  }) async {
    return const [];
  }
}

SessionUser _user({
  UserRole role = UserRole.member,
  RegistrationStatus registrationStatus = RegistrationStatus.approved,
}) {
  return SessionUser(
    id: 'test-id',
    email: 'test@example.com',
    fullName: 'Test User',
    role: role,
    registrationStatus: registrationStatus,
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

/// Every `/account/*` path and the screen it must land on.
const _accountScreens = <String, Type>{
  '/account/delete-account': AccountDeletionScreen,
  '/account/terms-update': TermsUpdateScreen,
  '/account/edit-profile': EditProfileScreen,
  '/account/change-email': ChangeEmailScreen,
  '/account/change-password': ChangePasswordScreen,
  '/account/verify-email': VerifyEmailScreen,
};

Future<GoRouter> _pumpApp(WidgetTester tester, SessionUser user) async {
  final repo = _StubRepository();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        backendRepositoryProvider.overrideWithValue(repo),
        sessionProvider.overrideWith(
          (ref) => _FakeSessionNotifier(user, repo, ref),
        ),
      ],
      child: const RenierExpressApp(),
    ),
  );
  // The role home screens load data behind a spinner, so settle on a fixed
  // budget instead of pumpAndSettle, which would wait on that animation.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  return GoRouter.of(tester.element(find.byType(Navigator).first));
}

/// Where the router actually is, including a route reached with `push`.
///
/// Not `currentConfiguration.uri`: an imperative push leaves that reading as
/// the base location, so a push onto a working route looks identical to a push
/// the role guard redirected away. The leaf match is what distinguishes them.
///
/// `RouteMatchList.last`, not `matches.last`. These routes sit inside two
/// nested ShellRoutes, so `matches` is a tree whose single top-level entry is
/// the outer ShellRouteMatch: `matches.last.matchedLocation` reads the shell's
/// own location ('/member') no matter what was pushed underneath it, which
/// reports every working route as redirected away. `last` recurses into
/// ShellRouteMatch.matches down to the leaf RouteMatch.
String _currentPath(GoRouter router) =>
    router.routerDelegate.currentConfiguration.last.matchedLocation;

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

/// Collect every `/account/` path declared on the router, however deeply it is
/// nested, so a route added later cannot quietly skip the allow-list.
List<String> _declaredAccountPaths(List<RouteBase> routes) {
  final paths = <String>[];
  for (final route in routes) {
    if (route is GoRoute && route.path.startsWith('/account/')) {
      paths.add(route.path);
    }
    paths.addAll(_declaredAccountPaths(route.routes));
  }
  return paths;
}

void main() {
  testWidgets('every shared account route mounts its own screen, for an '
      'approved member', (tester) async {
    final router = await _pumpApp(tester, _user());
    expect(_currentPath(router), '/member');

    for (final entry in _accountScreens.entries) {
      router.push(entry.key);
      await _settle(tester);

      expect(
        _currentPath(router),
        entry.key,
        reason: '${entry.key} was redirected away instead of opening',
      );
      expect(
        find.byType(entry.value),
        findsOneWidget,
        reason: '${entry.key} did not mount ${entry.value}',
      );

      router.pop();
      await _settle(tester);
    }
  });

  testWidgets('an approved admin reaches the confirm screen too', (
    tester,
  ) async {
    final router = await _pumpApp(tester, _user(role: UserRole.admin));
    expect(_currentPath(router), '/admin');

    router.push('/account/verify-email');
    await _settle(tester);

    expect(_currentPath(router), '/account/verify-email');
    expect(find.byType(VerifyEmailScreen), findsOneWidget);
  });

  testWidgets('a pending member can still reach the confirm screen', (
    tester,
  ) async {
    // The shared-route allow runs ahead of the pending clamp, which otherwise
    // holds a pending member on /member and /member/profile only.
    final router = await _pumpApp(
      tester,
      _user(registrationStatus: RegistrationStatus.pending),
    );
    expect(_currentPath(router), '/member');

    router.push('/account/verify-email');
    await _settle(tester);

    expect(_currentPath(router), '/account/verify-email');
    expect(find.byType(VerifyEmailScreen), findsOneWidget);
  });

  testWidgets('isSharedAuthenticatedRoute names every /account/ route', (
    tester,
  ) async {
    final router = await _pumpApp(tester, _user());
    final declared = _declaredAccountPaths(router.configuration.routes);

    expect(declared, isNotEmpty);
    expect(declared.toSet(), _accountScreens.keys.toSet());
    for (final path in declared) {
      expect(
        isSharedAuthenticatedRoute(path),
        isTrue,
        reason:
            '$path is routable but missing from sharedAuthenticatedRoutes, '
            'so the role guard will redirect it to the role home',
      );
    }
  });
}
