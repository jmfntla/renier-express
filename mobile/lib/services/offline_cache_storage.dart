import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class OfflineCacheEntry {
  const OfflineCacheEntry({required this.savedAt, required this.data});

  final DateTime savedAt;
  final dynamic data;
}

/// Persistent snapshot store for offline viewing.
///
/// Raw API responses are saved on every successful fetch; when the network is
/// unavailable the repository re-parses the last snapshot so riders can keep
/// viewing their assigned route list and delivery details (view-only — no
/// offline mutation or sync).
class OfflineCacheStorage {
  static String _prefsKey(String name) => 'offline.cache.$name';

  Future<void> save(String name, Object? rawJson) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefsKey(name),
        jsonEncode({
          'savedAt': DateTime.now().toIso8601String(),
          'data': rawJson,
        }),
      );
    } catch (_) {
      // Snapshotting is best-effort; never break the live fetch path.
    }
  }

  Future<OfflineCacheEntry?> read(String name) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey(name));
      if (raw == null || raw.isEmpty) {
        return null;
      }
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return null;
      }
      final savedAt = DateTime.tryParse(decoded['savedAt'] as String? ?? '');
      if (savedAt == null) {
        return null;
      }
      return OfflineCacheEntry(savedAt: savedAt, data: decoded['data']);
    } catch (_) {
      return null;
    }
  }
}
