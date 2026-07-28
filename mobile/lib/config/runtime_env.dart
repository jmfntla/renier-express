import 'package:flutter_dotenv/flutter_dotenv.dart';

class RuntimeEnv {
  const RuntimeEnv._();

  static String get env => _coalesce(
        const String.fromEnvironment('ENV'),
        _dotenvValue('ENV'),
      ) ??
      'dev';

  static String? get apiBaseUrl => _coalesce(
    const String.fromEnvironment('API_BASE_URL'),
    _dotenvValue('API_BASE_URL'),
  );

  static String? get apiLanBaseUrl => _coalesce(
    const String.fromEnvironment('API_LAN_BASE_URL'),
    _dotenvValue('API_LAN_BASE_URL'),
  );

  static String? get apiAndroidEmulatorBaseUrl => _coalesce(
    const String.fromEnvironment('API_ANDROID_EMULATOR_BASE_URL'),
    _dotenvValue('API_ANDROID_EMULATOR_BASE_URL'),
  );

  static String? get supabaseUrl => _coalesce(
    const String.fromEnvironment('SUPABASE_URL'),
    _dotenvValue('SUPABASE_URL'),
  );

  static String? get supabaseAnonKey => _coalesce(
    const String.fromEnvironment('SUPABASE_ANON_KEY'),
    _dotenvValue('SUPABASE_ANON_KEY'),
  );

  static String? get googleMapsApiKey => _coalesce(
    const String.fromEnvironment('GOOGLE_MAPS_API_KEY'),
    _dotenvValue('GOOGLE_MAPS_API_KEY'),
  );

  static String? get testRunId => _coalesce(
    const String.fromEnvironment('TEST_RUN_ID'),
    _dotenvValue('TEST_RUN_ID'),
  );

  /// When `true`, the app unlocks a "Developer error details" toggle that lets
  /// technical error text be shown instead of the friendly user-facing message.
  /// Off for regular builds so end users never see raw errors.
  static bool get developerModeAvailable => _isTruthy(
    _coalesce(
      const String.fromEnvironment('DEVELOPER_MODE'),
      _dotenvValue('DEVELOPER_MODE'),
    ),
  );

  static bool _isTruthy(String? value) {
    if (value == null) {
      return false;
    }
    switch (value.trim().toLowerCase()) {
      case 'true':
      case '1':
      case 'yes':
      case 'on':
        return true;
      default:
        return false;
    }
  }

  static String? _dotenvValue(String key) {
    try {
      final value = dotenv.env[key]?.trim();
      return value == null || value.isEmpty ? null : value;
    } catch (_) {
      return null;
    }
  }

  static String? _coalesce(String first, String? second) {
    final normalizedFirst = first.trim();
    if (normalizedFirst.isNotEmpty) {
      return normalizedFirst;
    }
    return second;
  }
}
