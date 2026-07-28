import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/app_models.dart';
import '../services/api_client.dart';
import '../services/backend_repository.dart';
import '../services/session_storage.dart';
import '../services/upload_service.dart';

final apiClientProvider = Provider((ref) => ApiClient());

final backendRepositoryProvider = Provider(
  (ref) => BackendRepository(ref.watch(apiClientProvider)),
);

final uploadServiceProvider = Provider(
  (ref) => UploadService(ref.watch(apiClientProvider)),
);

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
    _bindSupabaseAuth();
    unawaited(_restoreSession());
  }

  final BackendRepository _repository;
  final Ref _ref;
  final SessionStorage _storage;
  final StreamController<void> _streamController = StreamController.broadcast();
  StreamSubscription<AuthState>? _supabaseAuthSubscription;

  Stream<void> get routeRefreshStream => _streamController.stream;

  Future<void> login(String email, String password) async {
    _repository.clearCache();
    var session = await _repository.login(email, password);
    session = await _attachSupabaseSession(session) ?? session;
    await _setSession(session, announceRouteChange: true);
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
    final session = await _attachSupabaseSession(registered) ?? registered;
    await _setSession(session, announceRouteChange: true);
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

  void logout() {
    unawaited(_clearSession(announceRouteChange: true));
  }

  Future<SessionUser?> _attachSupabaseSession(SessionUser session) async {
    final refreshToken = session.refreshToken;
    if (refreshToken == null || refreshToken.isEmpty) {
      return session;
    }
    try {
      final response = await Supabase.instance.client.auth.setSession(
        refreshToken,
      );
      final refreshed = response.session;
      if (refreshed == null) {
        return session;
      }
      return session.copyWith(
        accessToken: refreshed.accessToken,
        refreshToken: refreshed.refreshToken,
        expiresAt: refreshed.expiresAt,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> _signOutSupabaseSession() async {
    try {
      await Supabase.instance.client.auth.signOut();
    } catch (_) {
      // Supabase may be unavailable in local/demo environments.
    }
  }

  Future<void> _restoreSession() async {
    final stored = await _storage.read();
    if (stored == null) {
      return;
    }

    final restored = await _attachSupabaseSession(stored);
    if (restored == null) {
      await _clearSession(signOutSupabase: false, announceRouteChange: true);
      return;
    }

    await _setSession(restored, announceRouteChange: true);
  }

  void _bindSupabaseAuth() {
    try {
      _supabaseAuthSubscription = Supabase
          .instance
          .client
          .auth
          .onAuthStateChange
          .listen((authState) {
            final current = state;
            if (current == null) {
              return;
            }

            final nextSession = authState.session;
            if (nextSession == null) {
              unawaited(
                _clearSession(
                  signOutSupabase: false,
                  announceRouteChange: true,
                ),
              );
              return;
            }

            unawaited(
              _setSession(
                current.copyWith(
                  accessToken: nextSession.accessToken,
                  refreshToken: nextSession.refreshToken,
                  expiresAt: nextSession.expiresAt,
                ),
              ),
            );
          });
    } catch (_) {
      // Supabase may be unavailable in local/demo environments.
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

  Future<void> _clearSession({
    bool signOutSupabase = true,
    bool announceRouteChange = false,
  }) async {
    _repository.clearCache();
    if (signOutSupabase) {
      await _signOutSupabaseSession();
    }
    state = null;
    await _storage.clear();
    if (announceRouteChange) {
      _streamController.add(null);
    }
  }

  Future<void> _registerDeviceToken() async {
    final session = state;
    final accessToken = session?.accessToken;
    if (accessToken == null || accessToken.isEmpty) {
      return;
    }

    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission();
      final token = await messaging.getToken();
      if (token == null || token.isEmpty) {
        return;
      }

      await _repository.registerDeviceToken(
        accessToken,
        token: token,
        platform: _platformLabel(),
      );
    } catch (_) {
      // Push registration must not block auth in demo/local environments.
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
    _supabaseAuthSubscription?.cancel();
    _streamController.close();
    super.dispose();
  }
}

final sessionProvider = StateNotifierProvider<SessionNotifier, SessionUser?>(
  (ref) => SessionNotifier(ref.watch(backendRepositoryProvider), ref),
);
