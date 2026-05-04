import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/app_models.dart';

/// Stores saved addresses per user in SharedPreferences.
///
/// Two address books per user:
/// - **sender** addresses (the user's own pickup locations)
/// - **recipient** addresses (frequent delivery destinations)
class SavedAddressStorage {
  static const _senderPrefix = 'saved_addresses.sender';
  static const _recipientPrefix = 'saved_addresses.recipient';

  String _key(String userId, {required bool isSender}) {
    final prefix = isSender ? _senderPrefix : _recipientPrefix;
    return '$prefix.$userId';
  }

  Future<List<SavedAddress>> load(
    String userId, {
    required bool isSender,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(userId, isSender: isSender));
    if (raw == null || raw.isEmpty) {
      return [];
    }

    final list = jsonDecode(raw);
    if (list is! List) {
      return [];
    }

    return list
        .whereType<Map<String, dynamic>>()
        .map(SavedAddress.fromJson)
        .toList();
  }

  Future<void> save(
    String userId, {
    required bool isSender,
    required List<SavedAddress> addresses,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key(userId, isSender: isSender),
      jsonEncode(addresses.map((a) => a.toJson()).toList()),
    );
  }

  Future<void> addAddress(
    String userId, {
    required bool isSender,
    required SavedAddress address,
  }) async {
    final existing = await load(userId, isSender: isSender);
    existing.add(address);
    await save(userId, isSender: isSender, addresses: existing);
  }

  Future<void> removeAddress(
    String userId, {
    required bool isSender,
    required String addressId,
  }) async {
    final existing = await load(userId, isSender: isSender);
    existing.removeWhere((a) => a.id == addressId);
    await save(userId, isSender: isSender, addresses: existing);
  }

  Future<void> updateAddress(
    String userId, {
    required bool isSender,
    required SavedAddress address,
  }) async {
    final existing = await load(userId, isSender: isSender);
    final index = existing.indexWhere((a) => a.id == address.id);
    if (index >= 0) {
      existing[index] = address;
    } else {
      existing.add(address);
    }
    await save(userId, isSender: isSender, addresses: existing);
  }
}
