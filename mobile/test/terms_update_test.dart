import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:renier_express/app.dart';
import 'package:renier_express/config/legal.dart';
import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/screens/common/terms_update_screen.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';
import 'package:renier_express/utils/api_exception.dart';

import 'support/form_test_fonts.dart';
import 'support/semantics_assertions.dart';

class _Repository extends BackendRepository {
  _Repository() : super(ApiClient());
  bool requiresTerms = true;
  String version = kCurrentTermsVersion;
  Completer<AccountProfile>? pendingMe;
  bool conflict = false;
  int refreshes = 0;
  @override
  Future<AccountProfile> me(String accessToken) async {
    refreshes++;
    final pending = pendingMe;
    if (pending != null) {
      pendingMe = null;
      return pending.future;
    }
    return _profile();
  }

  AccountProfile _profile() => AccountProfile(
    id: 'test-id', fullName: 'Test User', email: 'test@example.test',
    contactNumber: '09171234567', termsAcceptanceRequired: requiresTerms,
    currentTermsVersion: version,
    onboardingCompletedAt: '2026-11-01T00:00:00Z',
  );

  @override
  Future<AccountProfile> acceptTerms(String token) async {
    if (conflict) {
      throw const ApiException(
        'These terms have changed. Please review the latest version.',
        statusCode: 409,
      );
    }
    requiresTerms = false;
    return _profile();
  }

  @override
  Future<List<NotificationItem>> notifications(
    String accessToken, {
    bool forceRefresh = false, int? limit, int? offset,
  }) async => [];
}

class _Session extends SessionNotifier {
  _Session(SessionUser user, super.repo, super.ref) {
    state = user;
  }
}

SessionUser _user(UserRole role, {bool pending = false}) => SessionUser(
  id: 'test-id', email: 'test@example.test', fullName: 'Test User',
  role: role, registrationStatus: pending
      ? RegistrationStatus.pending : RegistrationStatus.approved,
  isActive: true, accessToken: 'token', termsAcceptanceRequired: true,
  currentTermsVersion: kCurrentTermsVersion,
  onboardingCompletedAt: '2026-11-01T00:00:00Z',
);

Future<GoRouter> _mount(
  WidgetTester tester, SessionUser user, _Repository repo,
) async {
  await tester.pumpWidget(ProviderScope(
    overrides: [
      backendRepositoryProvider.overrideWithValue(repo),
      sessionProvider.overrideWith((ref) => _Session(user, repo, ref)),
      onboardingSeenProvider.overrideWith((ref) => true),
    ],
    child: const RenierExpressApp(),
  ));
  await _settle(tester);
  return GoRouter.of(tester.element(find.byType(Navigator).first));
}

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

String _path(GoRouter router) =>
    router.routerDelegate.currentConfiguration.last.matchedLocation;

class _Client extends ApiClient {
  Map<String, dynamic>? sent;
  @override
  Future<dynamic> post(
    String path, {Object? data, String? accessToken,
    Duration? receiveTimeout,
  }) async {
    sent = data as Map<String, dynamic>;
    return {'profile': _user(UserRole.member).toJson()};
  }
}

void main() {
  setUpAll(installFormTestFonts);
  setUp(() {
    dotenv.loadFromString(envString: 'API_BASE_URL=https://example.test');
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  test('old stored session defaults to no gate and consent persists', () {
    final json = _user(UserRole.member).toJson();
    json.remove('termsAcceptanceRequired');
    json.remove('currentTermsVersion');
    expect(SessionUser.fromStoredJson(json).currentTermsVersion, isNull);
    expect(SessionUser.fromProfileJson(json).currentTermsVersion, isNull);
    expect(SessionUser.fromStoredJson(json).termsAcceptanceRequired, isFalse);
    expect(SessionUser.fromProfileJson(json).termsAcceptanceRequired, isFalse);
    final accepted = _user(UserRole.member).copyWith(
      currentTermsVersion: kCurrentTermsVersion,
      termsAcceptanceRequired: false,
    );
    expect(SessionUser.fromStoredJson(accepted.toJson())
        .termsAcceptanceRequired, isFalse);
    expect(SessionUser.fromStoredJson(accepted.toJson()).currentTermsVersion,
        kCurrentTermsVersion);
  });

  test('registration sends the current terms version', () async {
    final client = _Client();
    await BackendRepository(client).register(
      fullName: 'Test User', email: 'test@example.test',
      contactNumber: '09171234567', password: 'Secret123!',
    );
    expect(client.sent?['acceptedTermsVersion'], kCurrentTermsVersion);
  });

  for (final role in UserRole.values) {
    testWidgets('${role.name} is gated, legal pages work, back stays gated', (
      tester,
    ) async {
      final router = await _mount(tester, _user(role), _Repository());
      expect(_path(router), '/account/terms-update');
      expect(find.byType(TermsUpdateScreen), findsOneWidget);
      for (final key in [
        TestKeys.termsUpdateAccept, TestKeys.termsUpdateSignOut,
        TestKeys.termsUpdateTerms, TestKeys.termsUpdatePrivacy,
      ]) {
        expect(publishedIdentifiers(tester), contains(
          TestKeys.identifierFor(key),
        ));
      }
      router.go('/${role.name}/profile');
      await _settle(tester);
      expect(_path(router), '/account/terms-update');
      for (final label in ['Terms of Service', 'Privacy Policy']) {
        await tester.tap(find.text(label));
        await _settle(tester);
        expect(_path(router), label == 'Terms of Service'
            ? '/terms-of-service' : '/privacy-policy');
        router.pop();
        await _settle(tester);
        expect(_path(router), '/account/terms-update');
      }
      expect(await tester.binding.handlePopRoute(), isTrue);
      await _settle(tester);
      expect(_path(router), '/account/terms-update');
    });
  }

  testWidgets('pending member must accept before pending approval', (
    tester,
  ) async {
    final router = await _mount(
      tester, _user(UserRole.member, pending: true), _Repository(),
    );
    expect(_path(router), '/account/terms-update');
    await tester.tap(find.text('I accept'));
    await _settle(tester);
    expect(_path(router), '/member');
    expect(find.byType(TermsUpdateScreen), findsNothing);
  });

  testWidgets('accept persists and emits a route refresh', (tester) async {
    final repo = _Repository();
    final router = await _mount(tester, _user(UserRole.admin), repo);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(TermsUpdateScreen)),
    );
    var refreshes = 0;
    final subscription = container.read(sessionProvider.notifier)
        .routeRefreshStream.listen((_) => refreshes++);
    addTearDown(subscription.cancel);
    await tester.tap(find.text('I accept'));
    await _settle(tester);
    expect(container.read(sessionProvider)?.termsAcceptanceRequired, isFalse);
    expect(refreshes, greaterThan(0));
    expect(_path(router), '/admin');
  });

  testWidgets('409 refreshes me and keeps the message and gate', (
    tester,
  ) async {
    final repo = _Repository()..conflict = true;
    final router = await _mount(tester, _user(UserRole.member), repo);
    await tester.tap(find.text('I accept'));
    await _settle(tester);
    expect(repo.refreshes, 1);
    expect(_path(router), '/account/terms-update');
    expect(find.text(
      'These terms have changed. Please review the latest version.',
    ), findsOneWidget);
  });

  testWidgets('me can gate an initially ungated session', (tester) async {
    final repo = _Repository();
    final router = await _mount(tester, _user(UserRole.admin).copyWith(
      termsAcceptanceRequired: false,
    ), repo);
    expect(_path(router), '/admin');
    final container = ProviderScope.containerOf(
      tester.element(find.byType(RenierExpressApp)),
    );
    await container.read(sessionProvider.notifier).refreshEmailState();
    await _settle(tester);
    expect(_path(router), '/account/terms-update');
  });

  testWidgets('suspension wins over required terms', (tester) async {
    final router = await _mount(tester, _user(UserRole.member).copyWith(
      isActive: false,
    ), _Repository());
    expect(_path(router), '/account-status/suspended');
    expect(find.byType(TermsUpdateScreen), findsNothing);
  });

  testWidgets('rejected account accepts then reaches rejected status', (
    tester,
  ) async {
    final router = await _mount(tester, _user(UserRole.member).copyWith(
      registrationStatus: RegistrationStatus.rejected,
    ), _Repository());
    expect(_path(router), '/account/terms-update');
    await tester.tap(find.text('I accept'));
    await _settle(tester);
    expect(_path(router), '/account-status/rejected');
  });

  testWidgets('ungated session keeps its requested role route', (tester) async {
    final router = await _mount(tester, _user(UserRole.member).copyWith(
      termsAcceptanceRequired: false,
    ), _Repository()..requiresTerms = false);
    expect(_path(router), '/member');
    router.go('/member/profile');
    await _settle(tester);
    expect(_path(router), '/member/profile');
    expect(find.byType(TermsUpdateScreen), findsNothing);
  });

  testWidgets('stale me cannot undo acceptance of the same version', (
    tester,
  ) async {
    final repo = _Repository();
    final router = await _mount(tester, _user(UserRole.admin), repo);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(TermsUpdateScreen)),
    );
    final notifier = container.read(sessionProvider.notifier);
    final stale = Completer<AccountProfile>();
    repo.pendingMe = stale;
    final refresh = notifier.refreshEmailState();
    await notifier.acceptTerms();
    stale.complete(AccountProfile(
      id: 'test-id', fullName: 'Test User', email: 'test@example.test',
      contactNumber: '09171234567', termsAcceptanceRequired: true,
      currentTermsVersion: kCurrentTermsVersion,
    ));
    await refresh;
    await _settle(tester);
    expect(container.read(sessionProvider)?.termsAcceptanceRequired, isFalse);
    // acceptTerms was called on the notifier directly, so the screen's own
    // navigation did not run. Leaving the gate must now stick: home is no
    // longer redirected back to it.
    router.go('/admin');
    await _settle(tester);
    expect(_path(router), '/admin');
    repo.requiresTerms = true;
    await notifier.refreshEmailState();
    expect(container.read(sessionProvider)?.termsAcceptanceRequired, isFalse);
    repo.version = '2026-12-01';
    await notifier.refreshEmailState();
    await _settle(tester);
    expect(container.read(sessionProvider)?.termsAcceptanceRequired, isTrue);
    expect(_path(router), '/account/terms-update');
    expect(find.text('I accept'), findsNothing);
    expect(find.text('Get the update'), findsOneWidget);
  });

  testWidgets('sign out leaves the terms gate', (tester) async {
    final router = await _mount(
      tester, _user(UserRole.member), _Repository(),
    );
    await tester.tap(find.text('Sign out'));
    await _settle(tester);
    expect(_path(router), '/login');
  });
}
