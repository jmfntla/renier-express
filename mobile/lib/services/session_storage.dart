import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_models.dart';

/// Persists the signed-in session.
///
/// The session holds a long-lived bearer token, so it lives in the platform
/// keystore (Android Keystore / iOS Keychain) rather than SharedPreferences,
/// where it was previously readable as plain JSON via an ADB backup or on a
/// rooted device.
///
/// Onboarding flags stay in SharedPreferences — they are not secrets and there
/// is no reason to pay the keystore round trip for them.
class SessionStorage {
  SessionStorage({FlutterSecureStorage? secureStorage})
    : _secure =
          secureStorage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(encryptedSharedPreferences: true),
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock,
            ),
          );

  static const _sessionKey = 'session.user';

  final FlutterSecureStorage _secure;

  static String _onboardingKey(String userId) => 'onboarding.seen.$userId';

  Future<bool> hasSeenOnboarding(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_onboardingKey(userId)) ?? false;
  }

  Future<void> markOnboardingComplete(String userId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_onboardingKey(userId), true);
  }

  Future<SessionUser?> read() async {
    final raw = await _readRaw();
    if (raw == null || raw.isEmpty) {
      return null;
    }

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return null;
      }
      return SessionUser.fromStoredJson(decoded);
    } catch (_) {
      // A corrupt or undecryptable blob is not a session; force a fresh login
      // rather than crashing on launch.
      return null;
    }
  }

  Future<void> write(SessionUser session) async {
    await _secure.write(key: _sessionKey, value: jsonEncode(session.toJson()));
  }

  Future<void> clear() async {
    await _secure.delete(key: _sessionKey);
    // Also drop any copy left behind by a build that predates secure storage.
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_sessionKey);
  }

  /// Reads the token, migrating a session written by an older build.
  ///
  /// Without this, upgrading the app would silently sign everyone out.
  Future<String?> _readRaw() async {
    final secure = await _secure.read(key: _sessionKey);
    if (secure != null && secure.isNotEmpty) {
      return secure;
    }

    final prefs = await SharedPreferences.getInstance();
    final legacy = prefs.getString(_sessionKey);
    if (legacy == null || legacy.isEmpty) {
      return null;
    }

    await _secure.write(key: _sessionKey, value: legacy);
    await prefs.remove(_sessionKey);
    return legacy;
  }
}
