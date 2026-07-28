import 'package:shared_preferences/shared_preferences.dart';

/// Persists the user's "Developer error details" preference. This only takes
/// effect when [RuntimeEnv.developerModeAvailable] is true.
class DeveloperModeStorage {
  static const _key = 'settings.developer_mode';

  Future<bool> read() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_key) ?? false;
  }

  Future<void> write(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, enabled);
  }
}
