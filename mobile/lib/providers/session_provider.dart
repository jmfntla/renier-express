import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/app_models.dart';
import '../services/demo_repository.dart';

final demoRepositoryProvider = Provider((ref) => DemoRepository());

class SessionNotifier extends StateNotifier<SessionUser?> {
  SessionNotifier(this._repository) : super(_repository.currentUser);

  final DemoRepository _repository;
  final StreamController<void> _streamController = StreamController.broadcast();

  Stream<void> get routeRefreshStream => _streamController.stream;

  Future<void> login(String email, String password) async {
    state = await _repository.login(email, password);
    _streamController.add(null);
  }

  Future<void> register(String fullName, String email) async {
    state = await _repository.register(fullName, email);
    _streamController.add(null);
  }

  void logout() {
    _repository.logout();
    state = null;
    _streamController.add(null);
  }

  @override
  void dispose() {
    _streamController.close();
    super.dispose();
  }
}

final sessionProvider =
    StateNotifierProvider<SessionNotifier, SessionUser?>((ref) {
  return SessionNotifier(ref.watch(demoRepositoryProvider));
});
