import 'dart:convert';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';

import 'backend_repository.dart';
import 'upload_service.dart';

/// A proof of delivery captured but not yet accepted by the server.
class PendingPod {
  const PendingPod({
    required this.clientId,
    required this.orderId,
    required this.stopId,
    required this.photoBytes,
    required this.signatureBytes,
    required this.paymentStatus,
    required this.capturedAt,
    this.amountCollected,
    this.collectionShortfallReason,
    this.remarks,
    this.latitude,
    this.longitude,
  });

  factory PendingPod.fromJson(Map<String, dynamic> json) {
    return PendingPod(
      clientId: json['clientId'] as String,
      orderId: json['orderId'] as String,
      stopId: json['stopId'] as String,
      photoBytes: base64Decode(json['photo'] as String),
      signatureBytes: base64Decode(json['signature'] as String),
      paymentStatus: json['paymentStatus'] as String,
      capturedAt: json['capturedAt'] as String,
      amountCollected: (json['amountCollected'] as num?)?.toDouble(),
      collectionShortfallReason: json['collectionShortfallReason'] as String?,
      remarks: json['remarks'] as String?,
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
    );
  }

  final String clientId;
  final String orderId;
  final String stopId;
  final Uint8List photoBytes;
  final Uint8List signatureBytes;
  final String paymentStatus;
  final String capturedAt;
  final double? amountCollected;
  final String? collectionShortfallReason;
  final String? remarks;
  final double? latitude;
  final double? longitude;

  Map<String, dynamic> toJson() => {
    'clientId': clientId,
    'orderId': orderId,
    'stopId': stopId,
    'photo': base64Encode(photoBytes),
    'signature': base64Encode(signatureBytes),
    'paymentStatus': paymentStatus,
    'capturedAt': capturedAt,
    if (amountCollected != null) 'amountCollected': amountCollected,
    if (collectionShortfallReason != null)
      'collectionShortfallReason': collectionShortfallReason,
    if (remarks != null) 'remarks': remarks,
    if (latitude != null) 'latitude': latitude,
    if (longitude != null) 'longitude': longitude,
  };
}

/// Durable queue for proof of delivery captured without a usable connection.
///
/// The offline cache is read-only, so before this the write path — the one
/// that only ever happens out in the field, in basements, lifts and warehouses
/// — had no queue and no retry: a failed upload lost the photo and the
/// signature outright and the rider had to find the recipient again.
///
/// Entries are written to disk before any network call is attempted and are
/// removed only once the server has accepted them. Replay is safe because the
/// backend completes a delivery idempotently: a POD that already exists for
/// the order is returned as-is instead of being duplicated.
class PodOutbox {
  static const _prefsKey = 'pod.outbox.v1';

  Future<List<PendingPod>> pending() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_prefsKey) ?? const [];
    final entries = <PendingPod>[];
    for (final item in raw) {
      try {
        entries.add(
          PendingPod.fromJson(jsonDecode(item) as Map<String, dynamic>),
        );
      } catch (_) {
        // A corrupt entry must not block the rest of the queue.
      }
    }
    return entries;
  }

  Future<void> enqueue(PendingPod entry) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_prefsKey) ?? <String>[];
    // Re-capturing the same stop replaces the queued attempt rather than
    // stacking a second one behind it.
    final existing = await pending();
    final kept = <String>[];
    for (var index = 0; index < existing.length; index += 1) {
      if (existing[index].stopId != entry.stopId) {
        kept.add(raw[index]);
      }
    }
    kept.add(jsonEncode(entry.toJson()));
    await prefs.setStringList(_prefsKey, kept);
  }

  Future<void> remove(String clientId) async {
    final prefs = await SharedPreferences.getInstance();
    final entries = await pending();
    final kept = entries
        .where((entry) => entry.clientId != clientId)
        .map((entry) => jsonEncode(entry.toJson()))
        .toList();
    await prefs.setStringList(_prefsKey, kept);
  }

  /// Attempts every queued delivery. Returns how many the server accepted.
  ///
  /// Stops at the first connectivity failure so the queue keeps its order and
  /// a long offline stretch does not burn through retries. An entry the server
  /// actively rejects is dropped: replaying it forever would wedge the queue.
  Future<int> drain({
    required String accessToken,
    required BackendRepository repository,
    required UploadService uploadService,
  }) async {
    var sent = 0;
    for (final entry in await pending()) {
      try {
        final photoPath = await uploadService.uploadImageBytes(
          accessToken: accessToken,
          bucket: 'pod-photos',
          bytes: entry.photoBytes,
          filename: 'pod-${entry.stopId}.jpg',
          orderId: entry.orderId,
          stopId: entry.stopId,
        );
        final signaturePath = await uploadService.uploadSignature(
          accessToken: accessToken,
          pngBytes: entry.signatureBytes,
          orderId: entry.orderId,
          stopId: entry.stopId,
        );
        await repository.submitPod(
          accessToken,
          entry.orderId,
          stopId: entry.stopId,
          photoPath: photoPath,
          signaturePath: signaturePath,
          paymentStatus: entry.paymentStatus,
          amountCollected: entry.amountCollected,
          collectionShortfallReason: entry.collectionShortfallReason,
          remarks: entry.remarks,
          latitude: entry.latitude,
          longitude: entry.longitude,
        );
        await remove(entry.clientId);
        sent += 1;
      } catch (error) {
        if (_isConnectivityFailure(error)) {
          break;
        }
        // A rejection (expired stop, already delivered elsewhere) will never
        // succeed on retry.
        await remove(entry.clientId);
      }
    }
    return sent;
  }

  bool _isConnectivityFailure(Object error) {
    final text = error.toString().toLowerCase();
    return text.contains('socket') ||
        text.contains('timeout') ||
        text.contains('timed out') ||
        text.contains('connection') ||
        text.contains('network') ||
        text.contains('failed host lookup');
  }
}
