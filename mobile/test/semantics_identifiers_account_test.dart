import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/screens/auth/account_status_screen.dart';
import 'package:renier_express/screens/auth/pending_approval_screen.dart';
import 'package:renier_express/screens/member/member_onboarding_screen.dart';
import 'package:renier_express/screens/member/member_profile_screen.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';

import 'support/semantics_assertions.dart';

/// Runtime id guard for the account-state screens: the gates a member passes
/// through before reaching a role home (pending approval, rejected or
/// suspended status, first-run onboarding) and the member profile.

class _Repository extends BackendRepository {
  _Repository() : super(ApiClient());

  @override
  Future<AccountProfile> me(String token) async => const AccountProfile(
    id: 'member-1',
    fullName: 'Alice Member',
    email: 'member@example.test',
    contactNumber: '09171234567',
  );

  @override
  Future<ResultPage<BookingSummary>> memberBookings(
    String token, {
    bool forceRefresh = false,
    int? limit,
    int? offset,
    String? search,
  }) async => const ResultPage(
    items: [],
    total: 0,
    limit: 20,
    offset: 0,
    hasMore: false,
  );
}

class _Session extends SessionNotifier {
  _Session(super.repo, super.ref, SessionUser user) {
    state = user;
  }
}

SessionUser _member({
  RegistrationStatus status = RegistrationStatus.approved,
  String accessToken = 'token',
  bool isActive = true,
}) => SessionUser(
  id: 'member-1',
  fullName: 'Alice Member',
  email: 'member@example.test',
  role: UserRole.member,
  registrationStatus: status,
  isActive: isActive,
  accessToken: accessToken,
  emailVerifiedAt: '2026-10-01T00:00:00Z',
  rejectionReason: status == RegistrationStatus.rejected
      ? 'ID photo is blurry'
      : null,
);

Future<void> _mount(
  WidgetTester tester,
  Widget screen,
  SessionUser user,
) async {
  final repo = _Repository();
  await pumpScreenForSemantics(
    tester,
    screen,
    wrap: (app) => ProviderScope(
      overrides: [
        backendRepositoryProvider.overrideWithValue(repo),
        sessionProvider.overrideWith((ref) => _Session(repo, ref, user)),
      ],
      child: app,
    ),
  );
}

void _expectClean(WidgetTester tester) {
  expectEveryRenderedKeyPublished(tester);
  expectNoDuplicateIdentifiers(tester);
}

/// For ids published by a bare wrapper whose child carries no widget key,
/// such as the pending-approval header: there is nothing for find.byKey to
/// find, so only the semantics tree can be asserted.
void _expectIdentifier(WidgetTester tester, Key key) {
  expect(publishedIdentifiers(tester), contains(TestKeys.identifierFor(key)));
}

void main() {
  testWidgets('pending approval publishes its header and status row', (
    tester,
  ) async {
    // An empty token makes the status poll return before touching the
    // repository, so the screen renders without any network call.
    await _mount(
      tester,
      const PendingApprovalScreen(),
      _member(status: RegistrationStatus.pending, accessToken: ''),
    );
    _expectIdentifier(tester, TestKeys.pendingApprovalHeader);
    _expectIdentifier(tester, TestKeys.pendingApprovalStatus);
    _expectClean(tester);
    // Unmount so the 15s poll timer is cancelled by dispose().
    await tester.pumpWidget(const SizedBox());
  });

  for (final mode in ['rejected', 'suspended']) {
    testWidgets('account status ($mode) publishes its sign-out action', (
      tester,
    ) async {
      await _mount(
        tester,
        AccountStatusScreen(mode: mode),
        _member(
          status: mode == 'rejected'
              ? RegistrationStatus.rejected
              : RegistrationStatus.approved,
          isActive: mode != 'suspended',
        ),
      );
      expectPublished(tester, TestKeys.accountStatusLogout);
      _expectClean(tester);
    });
  }

  testWidgets('onboarding publishes its controls on every page', (
    tester,
  ) async {
    await _mount(tester, const MemberOnboardingScreen(), _member());
    expectPublished(tester, TestKeys.onboardingNext);
    expectPublished(tester, TestKeys.onboardingSkip);
    _expectClean(tester);

    await tester.tap(find.byKey(TestKeys.onboardingNext));
    await tester.pumpAndSettle();
    _expectClean(tester);

    await tester.tap(find.byKey(TestKeys.onboardingNext));
    await tester.pumpAndSettle();
    expectPublished(tester, TestKeys.onboardingBookDelivery);
    expectPublished(tester, TestKeys.onboardingExploreFirst);
    _expectClean(tester);
  });

  testWidgets('member profile publishes every settings row and sign out', (
    tester,
  ) async {
    // Tall enough that every settings row is built: rows below the fold of a
    // lazy list are not in the tree at all, so they could not be checked.
    tester.view.physicalSize = const Size(390, 2400);
    await _mount(
      tester,
      const Scaffold(body: MemberProfileScreen()),
      _member(),
    );
    tester.view.physicalSize = const Size(390, 2400);
    await tester.pumpAndSettle();

    for (final key in const [
      TestKeys.memberProfileEditProfile,
      TestKeys.memberProfileSavedAddresses,
      TestKeys.memberProfileChangeEmail,
      TestKeys.memberProfileChangePassword,
      TestKeys.downloadMyData,
      TestKeys.memberProfilePushNotifications,
      TestKeys.memberProfileHelpFaqs,
      TestKeys.memberProfileDeliveryGuidelines,
      TestKeys.memberProfileContactSupport,
      TestKeys.memberProfileTermsOfService,
      TestKeys.memberProfilePrivacyPolicy,
      TestKeys.memberProfileLogout,
    ]) {
      expectPublished(tester, key);
    }
    _expectClean(tester);
  });
}
