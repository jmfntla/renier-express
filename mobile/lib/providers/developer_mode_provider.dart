import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/runtime_env.dart';
import '../services/developer_mode_storage.dart';

/// Whether the build allows access to developer mode at all (env-gated).
final developerModeAvailableProvider = Provider<bool>(
  (ref) => RuntimeEnv.developerModeAvailable,
);

/// The user's stored preference for showing technical error detail. This can be
/// toggled in the profile screen, but only has an effect when
/// [developerModeAvailableProvider] is true.
class DeveloperModeNotifier extends StateNotifier<bool> {
  DeveloperModeNotifier() : super(false) {
    unawaited(_restore());
  }

  final DeveloperModeStorage _storage = DeveloperModeStorage();

  Future<void> _restore() async {
    state = await _storage.read();
  }

  Future<void> setEnabled(bool enabled) async {
    state = enabled;
    await _storage.write(enabled);
  }

  Future<void> toggle() => setEnabled(!state);
}

final developerModeProvider =
    StateNotifierProvider<DeveloperModeNotifier, bool>(
  (ref) => DeveloperModeNotifier(),
);

/// The single flag display sites should read: technical errors are only shown
/// when the build allows it AND the user has turned the toggle on.
final effectiveDeveloperModeProvider = Provider<bool>((ref) {
  final available = ref.watch(developerModeAvailableProvider);
  final enabled = ref.watch(developerModeProvider);
  return available && enabled;
});
