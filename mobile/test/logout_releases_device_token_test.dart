import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';

/// SQA BUG-007: a phone keeps one FCM token across every account that signs in
/// on it. Sign-out has to hand that token back, or the next person on the
/// phone keeps receiving this account's pushes.

class _Repository extends BackendRepository {
  _Repository() : super(ApiClient());

  final List<({String accessToken, String token})> released = [];
  bool releaseFails = false;

  @override
  Future<SessionUser> login(String email, String password) async =>
      SessionUser.fromProfileJson(const {
        'id': 'victor',
        'email': 'victor@example.test',
        'fullName': 'Victor',
        'contactNumber': '09171234567',
        'role': 'rider',
        'registrationStatus': 'approved',
        'isActive': true,
      }, accessToken: 'victor-access-token');

  @override
  Future<AccountProfile> me(String accessToken) => Future.error('offline');

  @override
  Future<void> releaseDeviceToken(
    String accessToken, {
    required String token,
  }) async {
    released.add((accessToken: accessToken, token: token));
    if (releaseFails) throw Exception('offline');
  }
}

Future<ProviderContainer> _signedIn(
  _Repository repo,
  Future<String?> Function() fcmToken,
) async {
  final container = ProviderContainer(
    overrides: [
      backendRepositoryProvider.overrideWithValue(repo),
      fcmTokenSourceProvider.overrideWithValue(fcmToken),
    ],
  );
  await Future<void>.delayed(Duration.zero);
  await container
      .read(sessionProvider.notifier)
      .login('victor@example.test', 'password');
  return container;
}

Future<void> _settle() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  test(
    'logout releases this phone\'s FCM token for the signed-out account',
    () async {
      final repo = _Repository();
      final container = await _signedIn(repo, () async => 'phone-fcm-token');
      addTearDown(container.dispose);

      container.read(sessionProvider.notifier).logout();
      await _settle();

      expect(repo.released, [
        (accessToken: 'victor-access-token', token: 'phone-fcm-token'),
      ]);
      expect(container.read(sessionProvider), isNull);
    },
  );

  test('logout still signs out when the release call throws', () async {
    final repo = _Repository()..releaseFails = true;
    final container = await _signedIn(repo, () async => 'phone-fcm-token');
    addTearDown(container.dispose);

    container.read(sessionProvider.notifier).logout();
    await _settle();

    expect(repo.released, hasLength(1));
    expect(container.read(sessionProvider), isNull);
  });

  test('logout still signs out when Firebase cannot produce a token', () async {
    final repo = _Repository();
    final container = await _signedIn(
      repo,
      () => Future<String?>.error(Exception('Firebase not initialised')),
    );
    addTearDown(container.dispose);

    container.read(sessionProvider.notifier).logout();
    await _settle();

    expect(repo.released, isEmpty);
    expect(container.read(sessionProvider), isNull);
  });

  test('sign-out does not wait for the release to answer', () async {
    final repo = _Repository();
    final container = await _signedIn(
      repo,
      // Never resolves: a phone with no network can stall here indefinitely.
      () => Future<String?>.delayed(const Duration(days: 1)),
    );
    addTearDown(container.dispose);

    container.read(sessionProvider.notifier).logout();
    await _settle();

    expect(container.read(sessionProvider), isNull);
  });
}
