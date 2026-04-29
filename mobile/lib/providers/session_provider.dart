import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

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
    state = await _repository.login(email, password);
    _streamController.add(null);
  }

  Future<void> register({
    required String fullName,
    required String email,
    required String contactNumber,
    required String password,
  }) async {
    state = await _repository.register(
      fullName: fullName,
      email: email,
      contactNumber: contactNumber,
      password: password,
    );
    _streamController.add(null);
  }

  void logout() {
    state = null;
    _streamController.add(null);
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
