import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/app_models.dart';
import '../services/api_client.dart';
import '../services/backend_repository.dart';
import '../services/session_storage.dart';
import '../services/pod_outbox.dart';
import '../services/push_notifications.dart';
import '../services/upload_service.dart';

final apiClientProvider = Provider((ref) => ApiClient());

final backendRepositoryProvider = Provider(
  (ref) => BackendRepository(ref.watch(apiClientProvider)),
);

final uploadServiceProvider = Provider(
  (ref) => UploadService(ref.watch(apiClientProvider)),
);

/// Durable queue for proof of delivery captured without a connection.
final podOutboxProvider = Provider((ref) => PodOutbox());

final unreadNotificationsProvider = StateProvider<bool>((ref) => false);

/// `true` means the member has already seen onboarding (or onboarding is not
/// applicable for their role/status). Starts optimistic so returning users are
/// never redirected unexpectedly; updated to `false` when a freshly-approved
/// member logs in and SharedPreferences shows no prior completion.
final onboardingSeenProvider = StateProvider<bool>((ref) => true);

class SessionNotifier extends StateNotifier<SessionUser?> {
  SessionNotifier(this._repository, this._ref)
    : _storage = SessionStorage(),
      super(null) {
    _bindTokenRefresh();
    unawaited(_restoreSession());
  }

  final BackendRepository _repository;
  final Ref _ref;
  final SessionStorage _storage;
  final StreamController<void> _streamController = StreamController.broadcast();
  StreamSubscription<String>? _fcmTokenRefreshSubscription;

  Stream<void> get routeRefreshStream => _streamController.stream;

  Future<void> login(String email, String password) async {
    _repository.clearCache();
    final session = await _repository.login(email, password);
    await _setSession(session, announceRouteChange: true);
    // The login response does not carry the email-state fields, and the
    // address may have been confirmed from another device, so fold in the
    // real state rather than leaving the prompt to guess from this payload.
    unawaited(refreshEmailState());
    await _registerDeviceToken();
  }

  Future<void> register({
    required String fullName,
    required String email,
    required String contactNumber,
    required String password,
    String? dcphIdPhotoPath,
    String? inviteCode,
  }) async {
    _repository.clearCache();
    final registered = await _repository.register(
      fullName: fullName,
      email: email,
      contactNumber: contactNumber,
      password: password,
      dcphIdPhotoPath: dcphIdPhotoPath,
      inviteCode: inviteCode,
    );
    await _setSession(registered, announceRouteChange: true);
    unawaited(refreshEmailState());
    await _registerDeviceToken();
  }

  Future<void> completeOnboarding() async {
    final current = state;
    if (current == null) return;
    await _storage.markOnboardingComplete(current.id);
    _ref.read(onboardingSeenProvider.notifier).state = true;
  }

  Future<void> updateProfile({
    String? email,
    String? fullName,
    String? contactNumber,
    String? accessToken,
    String? refreshToken,
    int? expiresAt,
  }) async {
    final current = state;
    if (current == null) return;
    await _setSession(
      current.copyWith(
        email: email,
        fullName: fullName,
        contactNumber: contactNumber,
        accessToken: accessToken,
        refreshToken: refreshToken,
        expiresAt: expiresAt,
      ),
    );
  }

  Future<void> updateRegistrationStatus(
    RegistrationStatus registrationStatus, {
    String? rejectionReason,
  }) async {
    final current = state;
    if (current == null) {
      return;
    }
    if (current.registrationStatus == registrationStatus &&
        current.rejectionReason == rejectionReason) {
      return;
    }

    await _setSession(
      current.copyWith(
        registrationStatus: registrationStatus,
        rejectionReason: rejectionReason,
      ),
      announceRouteChange: true,
    );
  }

  /// Pulls the account's current email state off the backend and folds it into
  /// the session.
  ///
  /// Sessions restored from storage predate these fields, and a code entered
  /// on another device changes them behind this one's back, so the banner and
  /// the account screen read from a fetch rather than from whatever the login
  /// response happened to carry.
  Future<void> refreshEmailState() async {
    final current = state;
    final token = current?.accessToken;
    if (current == null || token == null || token.isEmpty) {
      return;
    }
    try {
      final profile = await _repository.me(token);
      await _setSession(
        current.copyWith(
          email: profile.email,
          emailVerifiedAt: profile.emailVerifiedAt,
          pendingEmail: profile.pendingEmail,
          clearPendingEmail: profile.pendingEmail == null,
        ),
      );
    } catch (_) {
      // Best effort: this drives a prompt, and a prompt is not worth an error
      // in front of someone who only opened the app.
    }
  }

  /// Records that the address on the account is now confirmed.
  Future<void> markEmailVerified(String verifiedAt) async {
    final current = state;
    if (current == null) return;
    await _setSession(current.copyWith(emailVerifiedAt: verifiedAt));
  }

  /// Notes an address waiting on its confirmation code. The session keeps
  /// signing in with the current email until [applyEmailChange].
  Future<void> setPendingEmail(String? pendingEmail) async {
    final current = state;
    if (current == null) return;
    await _setSession(
      current.copyWith(
        pendingEmail: pendingEmail,
        clearPendingEmail: pendingEmail == null,
      ),
    );
  }

  /// Moves the account onto a confirmed new address.
  Future<void> applyEmailChange(String email) async {
    final current = state;
    if (current == null) return;
    await _setSession(
      current.copyWith(
        email: email,
        emailVerifiedAt: DateTime.now().toUtc().toIso8601String(),
        clearPendingEmail: true,
      ),
    );
  }

  void logout() {
    unawaited(_clearSession(announceRouteChange: true));
  }

  Future<void> _restoreSession() async {
    final stored = await _storage.read();
    if (stored == null) {
      return;
    }

    await _setSession(stored, announceRouteChange: true);
    // Sessions written before email verification existed carry neither field,
    // so a returning user would never see the prompt without this.
    unawaited(refreshEmailState());
    // The backend issues a long-lived token, so a returning user may not log
    // in again for weeks. Re-register the device on restore, otherwise a token
    // that rotated while they were signed in is never reported and push goes
    // quiet for that device.
    await _registerDeviceToken();
  }

  /// FCM rotates a device token on its own schedule (app data restore, an
  /// instance-ID reset). Without this the backend keeps pushing to the old
  /// token forever and the device silently stops receiving notifications.
  void _bindTokenRefresh() {
    try {
      _fcmTokenRefreshSubscription = FirebaseMessaging.instance.onTokenRefresh
          .listen((token) {
            unawaited(_sendDeviceToken(token));
          });
    } catch (_) {
      // Firebase may be unavailable in local/demo environments.
    }
  }

  Future<void> _setSession(
    SessionUser session, {
    bool announceRouteChange = false,
  }) async {
    state = session;
    await _storage.write(session);
    final needsOnboarding =
        session.role == UserRole.member &&
        session.registrationStatus == RegistrationStatus.approved;
    if (needsOnboarding) {
      final seen = await _storage.hasSeenOnboarding(session.id);
      _ref.read(onboardingSeenProvider.notifier).state = seen;
    } else {
      _ref.read(onboardingSeenProvider.notifier).state = true;
    }
    if (announceRouteChange) {
      _streamController.add(null);
    }
  }

  Future<void> _clearSession({bool announceRouteChange = false}) async {
    _repository.clearCache();
    state = null;
    await _storage.clear();
    if (announceRouteChange) {
      _streamController.add(null);
    }
  }

  Future<void> _registerDeviceToken() async {
    try {
      final messaging = FirebaseMessaging.instance;
      // Creates the notification channel and asks for POST_NOTIFICATIONS,
      // which Android 13+ requires before anything can reach the tray.
      await PushNotifications.initialise();
      await PushNotifications.requestPermissions();
      final token = await messaging.getToken();
      if (token == null || token.isEmpty) {
        return;
      }
      await _sendDeviceToken(token);
    } catch (_) {
      // Push registration must not block auth in demo/local environments.
    }
  }

  Future<void> _sendDeviceToken(String token) async {
    final accessToken = state?.accessToken;
    if (accessToken == null || accessToken.isEmpty) {
      return;
    }

    try {
      await _repository.registerDeviceToken(
        accessToken,
        token: token,
        platform: _platformLabel(),
      );
    } catch (_) {
      // Best-effort: the next login or token refresh tries again.
    }
  }

  String _platformLabel() {
    if (kIsWeb) {
      return 'web';
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.iOS:
        return 'ios';
      case TargetPlatform.android:
      case TargetPlatform.fuchsia:
      case TargetPlatform.linux:
      case TargetPlatform.macOS:
      case TargetPlatform.windows:
        return 'android';
    }
  }

  @override
  void dispose() {
    unawaited(_fcmTokenRefreshSubscription?.cancel());
    _streamController.close();
    super.dispose();
  }
}

final sessionProvider = StateNotifierProvider<SessionNotifier, SessionUser?>(
  (ref) => SessionNotifier(ref.watch(backendRepositoryProvider), ref),
);
