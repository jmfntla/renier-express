import 'dart:convert';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';

/// Only the photo is a draft. Signatures and form fields remain on the screen.
class PodDraft {
  const PodDraft({required this.photoBytes, required this.capturedAt});

  factory PodDraft.fromJson(Map<String, dynamic> json) => PodDraft(
    photoBytes: base64Decode(json['photo'] as String),
    capturedAt: DateTime.parse(json['capturedAt'] as String),
  );

  final Uint8List photoBytes;
  final DateTime capturedAt;

  Map<String, dynamic> toJson() => {
    'photo': base64Encode(photoBytes),
    'capturedAt': capturedAt.toIso8601String(),
  };
}

/// Local captures awaiting rider input, never replayed as completed deliveries.
class PodDraftStore {
  // Separate keys avoid read-modify-write races between different stops.
  String _key(String stopId) => 'pod.draft.v1.$stopId';

  Future<PodDraft?> load(String stopId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(stopId));
    if (raw == null) return null;
    try {
      return PodDraft.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } on FormatException {
      await remove(stopId);
      return null;
    } on TypeError {
      await remove(stopId);
      return null;
    }
  }

  Future<void> save(String stopId, PodDraft draft) async {
    final prefs = await SharedPreferences.getInstance();
    final saved = await prefs.setString(
      _key(stopId),
      jsonEncode(draft.toJson()),
    );
    if (!saved) {
      throw StateError('Could not save the delivery photo on this device.');
    }
  }

  Future<void> remove(String stopId) async {
    final prefs = await SharedPreferences.getInstance();
    final removed = await prefs.remove(_key(stopId));
    if (!removed) throw StateError('Could not clear the delivery photo draft.');
  }
}
