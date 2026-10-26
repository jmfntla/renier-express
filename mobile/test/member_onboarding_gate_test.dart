import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:renier_express/app.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/screens/auth/pending_approval_screen.dart';
import 'package:renier_express/screens/member/member_home_screen.dart';
import 'package:renier_express/screens/member/member_onboarding_screen.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';

const _completedAt = '2026-10-03T14:30:00.000Z';
Map<String, dynamic> _profile({String? completedAt, bool pending = false}) => {
  'id': 'onboarding-member',
  'email': 'member@example.test',
  'fullName': 'Test Member',
  'contactNumber': '09171234567',
  'role': 'member',
  'registrationStatus': pending ? 'pending' : 'approved',
  'isActive': true,
  'onboardingCompletedAt': completedAt,
};

class _Repository extends BackendRepository {
  _Repository(this.profile) : super(ApiClient());
  Map<String, dynamic> profile;
  int completionCalls = 0;
  bool offline = false;
  bool localFlagWasWritten = false;
  @override
  Future<SessionUser> login(String email, String password) async =>
      SessionUser.fromProfileJson(profile, accessToken: 'fake-token');
  @override
  Future<AccountProfile> me(String accessToken) async =>
      AccountProfile.fromJson(profile);
  @override
  Future<AccountProfile> completeOnboarding(String accessToken) async {
    completionCalls++;
    final prefs = await SharedPreferences.getInstance();
    localFlagWasWritten =
        prefs.getBool('onboarding.seen.onboarding-member') == true;
    if (offline) throw Exception('offline');
    profile = {...profile, 'onboardingCompletedAt': _completedAt};
    return AccountProfile.fromJson(profile);
  }

  @override
  Future<ResultPage<BookingSummary>> memberBookings(
    String accessToken, {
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

  @override
  Future<void> preloadMemberPrimaryData(String accessToken) async {}

  @override
  Future<List<NotificationItem>> notifications(
    String accessToken, {
    bool forceRefresh = false,
    int? limit,
    int? offset,
  }) async => [];
}

Future<ProviderContainer> _login(_Repository repo) async {
  final container = ProviderContainer(
    overrides: [backendRepositoryProvider.overrideWithValue(repo)],
  );
  final notifier = container.read(sessionProvider.notifier);
  await Future<void>.delayed(Duration.zero);
  await notifier.login('member@example.test', 'password');
  return container;
}

Future<void> _mount(WidgetTester tester, ProviderContainer container) async {
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const RenierExpressApp(),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });
  testWidgets('server completion skips carousel on an empty device', (
    tester,
  ) async {
    final repo = _Repository(_profile(completedAt: _completedAt));
    final container = await tester.runAsync(() => _login(repo));
    addTearDown(container!.dispose);
    await _mount(tester, container);
    expect(find.byType(MemberHomeScreen), findsOneWidget);
    expect(find.byType(MemberOnboardingScreen), findsNothing);
    // A /me response may predate a concurrent completion; preserve the
    // timestamp learned from login even without a device-local flag.
    repo.profile = _profile();
    await tester.runAsync(
      () => container.read(sessionProvider.notifier).refreshEmailState(),
    );
    await tester.pump();
    expect(container.read(onboardingSeenProvider), isTrue);
    expect(find.byType(MemberOnboardingScreen), findsNothing);
  });
  testWidgets('unseen approved member reaches carousel', (tester) async {
    final container = await tester.runAsync(
      () => _login(_Repository(_profile())),
    );
    addTearDown(container!.dispose);
    await _mount(tester, container);
    expect(find.byType(MemberOnboardingScreen), findsOneWidget);
    expect(find.byType(MemberHomeScreen), findsNothing);
  });
  testWidgets('booking explanation describes four stages and the current fee', (
    tester,
  ) async {
    final container = await tester.runAsync(
      () => _login(_Repository(_profile())),
    );
    addTearDown(container!.dispose);
    await _mount(tester, container);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Booking in 4 steps'), findsOneWidget);
    for (final stage in ['Addresses', 'Parcel', 'Schedule', 'Review']) {
      expect(find.text(stage), findsOneWidget);
    }
    for (final number in ['1', '2', '3', '4']) {
      expect(find.text(number), findsOneWidget);
    }
    for (final description in [
      'Pick your pickup and the recipient\'s delivery address on the map.',
      'Describe what you\'re sending, its size (up to 100 x 100 x 100 cm) '
          'and weight (up to 2 kg).',
      'Choose a date and a morning, afternoon or evening window.',
      'Check everything, see the current fee, and confirm.',
    ]) {
      expect(find.text(description), findsOneWidget);
    }
    for (final oldCopy in [
      'Booking in 3 steps',
      'Your details',
      'Pick a date',
      'Confirm',
    ]) {
      expect(find.text(oldCopy), findsNothing);
    }
    expect(
      find.textContaining(
        'A flat delivery fee applies. The booking form shows the current fee before you confirm.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('100 per booking'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pending member never reaches carousel', (tester) async {
    final container = await tester.runAsync(
      () => _login(_Repository(_profile(pending: true))),
    );
    addTearDown(container!.dispose);
    await _mount(tester, container);
    expect(find.byType(PendingApprovalScreen), findsOneWidget);
    expect(find.byType(MemberOnboardingScreen), findsNothing);
  });
  testWidgets('Skip survives same-device logout and login while offline', (
    tester,
  ) async {
    final repo = _Repository(_profile())..offline = true;
    final container = await tester.runAsync(() => _login(repo));
    addTearDown(container!.dispose);
    await _mount(tester, container);
    await tester.tap(find.text('Skip'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(MemberHomeScreen), findsOneWidget);
    await tester.runAsync(() async {
      container.read(sessionProvider.notifier).logout();
      await Future<void>.delayed(Duration.zero);
      await container
          .read(sessionProvider.notifier)
          .login('member@example.test', 'password');
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(MemberHomeScreen), findsOneWidget);
    expect(find.byType(MemberOnboardingScreen), findsNothing);
  });

  testWidgets(
    'same-device logout and login keep offline completion and retry',
    (tester) async {
      final repo = _Repository(_profile())..offline = true;
      final container = await tester.runAsync(() => _login(repo));
      addTearDown(container!.dispose);
      await _mount(tester, container);
      expect(find.byType(MemberOnboardingScreen), findsOneWidget);
      await tester.runAsync(
        () => container.read(sessionProvider.notifier).completeOnboarding(),
      );
      expect(repo.localFlagWasWritten, isTrue);
      expect(repo.completionCalls, 1);
      expect(container.read(onboardingSeenProvider), isTrue);
      final router = GoRouter.of(tester.element(find.byType(Navigator).first));
      router.go('/member');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(MemberHomeScreen), findsOneWidget);
      await tester.runAsync(() async {
        container.read(sessionProvider.notifier).logout();
        await Future<void>.delayed(Duration.zero);
        repo.offline = false;
        await container
            .read(sessionProvider.notifier)
            .login('member@example.test', 'password');
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(MemberHomeScreen), findsOneWidget);
      expect(find.byType(MemberOnboardingScreen), findsNothing);
      expect(repo.completionCalls, 2);
      expect(
        container.read(sessionProvider)!.toJson()['onboardingCompletedAt'],
        _completedAt,
      );
    },
  );
  test('completion is safe without a session', () async {
    final repo = _Repository(_profile());
    final container = ProviderContainer(
      overrides: [backendRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(container.dispose);
    await container.read(sessionProvider.notifier).completeOnboarding();
    expect(repo.completionCalls, 0);
  });
  test('old stored session without onboarding key remains unseen', () {
    final old = _profile()..remove('onboardingCompletedAt');
    expect(SessionUser.fromStoredJson(old).onboardingCompletedAt, isNull);
  });
  test('profile completion survives storage and copyWith', () {
    final user = SessionUser.fromProfileJson(
      _profile(completedAt: _completedAt),
    );
    final restored = SessionUser.fromStoredJson(user.toJson());
    expect(
      restored.copyWith(fullName: 'Updated').onboardingCompletedAt,
      _completedAt,
    );
    expect(
      AccountProfile.fromJson(
        _profile(completedAt: _completedAt),
      ).onboardingCompletedAt,
      _completedAt,
    );
  });
}
