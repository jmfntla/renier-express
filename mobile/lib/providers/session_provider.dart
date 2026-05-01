import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/app_models.dart';
import '../services/api_client.dart';
import '../services/backend_repository.dart';
import '../services/upload_service.dart';

final apiClientProvider = Provider((ref) => ApiClient());

final backendRepositoryProvider = Provider(
  (ref) => BackendRepository(ref.watch(apiClientProvider)),
);

final uploadServiceProvider = Provider(
  (ref) => UploadService(ref.watch(apiClientProvider)),
);

class SessionNotifier extends StateNotifier<SessionUser?> {
  SessionNotifier(this._repository) : super(null);

  final BackendRepository _repository;
  final StreamController<void> _streamController = StreamController.broadcast();

  Stream<void> get routeRefreshStream => _streamController.stream;

  Future<void> login(String email, String password) async {
    final session = await _repository.login(email, password);
    state = session;
    await _attachSupabaseSession(session);
    await _registerDeviceToken();
    _streamController.add(null);
  }

  Future<void> register({
    required String fullName,
    required String email,
    required String contactNumber,
    required String password,
    String? dcphIdPhotoPath,
  }) async {
    state = await _repository.register(
      fullName: fullName,
      email: email,
      contactNumber: contactNumber,
      password: password,
      dcphIdPhotoPath: dcphIdPhotoPath,
    );
    final session = state;
    if (session != null) {
      await _attachSupabaseSession(session);
    }
    await _registerDeviceToken();
    _streamController.add(null);
  }

  void logout() {
    unawaited(_signOutSupabaseSession());
    state = null;
    _streamController.add(null);
  }

  Future<void> _attachSupabaseSession(SessionUser session) async {
    final refreshToken = session.refreshToken;
    if (refreshToken == null || refreshToken.isEmpty) {
      return;
    }
    try {
      await Supabase.instance.client.auth.setSession(refreshToken);
    } catch (_) {
      // Realtime will silently fall back to anon; UI keeps polling fallback.
    }
  }

  Future<void> _signOutSupabaseSession() async {
    try {
      await Supabase.instance.client.auth.signOut();
    } catch (_) {
      // Supabase may be unavailable in local/demo environments.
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
    _streamController.close();
    super.dispose();
  }
}

final sessionProvider = StateNotifierProvider<SessionNotifier, SessionUser?>(
  (ref) => SessionNotifier(ref.watch(backendRepositoryProvider)),
);
