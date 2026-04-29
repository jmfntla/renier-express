import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/screens/auth/login_screen.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';

// Minimal stub — only the method under test needs implementing.
class _StubRepository extends BackendRepository {
  _StubRepository() : super(ApiClient());

  int requestPasswordResetCallCount = 0;
  String? lastPasswordResetEmail;

  @override
  Future<void> requestPasswordReset(String email) async {
    requestPasswordResetCallCount++;
    lastPasswordResetEmail = email;
  }

  @override
  Future<SessionUser> login(String email, String password) async {
    throw UnimplementedError();
  }
}

GoRouter _router(Widget screen) {
  return GoRouter(
    routes: [
      GoRoute(path: '/', builder: (ctx, _) => screen),
      GoRoute(path: '/register', builder: (ctx, _) => const SizedBox()),
    ],
  );
}

Widget _wrap(Widget screen, _StubRepository repo) {
  return ProviderScope(
    overrides: [
      backendRepositoryProvider.overrideWithValue(repo),
    ],
    child: MaterialApp.router(routerConfig: _router(screen)),
  );
}

void main() {
  group('LoginScreen — forgot password validation', () {
    testWidgets('shows inline error when email field is empty', (tester) async {
      final repo = _StubRepository();
      await tester.pumpWidget(_wrap(const LoginScreen(), repo));
      await tester.pump();

      // Clear the pre-filled email.
      final emailField = find.byType(TextField).first;
      await tester.tap(emailField);
      await tester.enterText(emailField, '');

      await tester.tap(find.text('Forgot Password?'));
      await tester.pump();

      expect(
        find.textContaining('Enter your email address'),
        findsOneWidget,
      );
      expect(repo.requestPasswordResetCallCount, 0);
    });

    testWidgets('shows inline error when email has no @ sign', (tester) async {
      final repo = _StubRepository();
      await tester.pumpWidget(_wrap(const LoginScreen(), repo));
      await tester.pump();

      final emailField = find.byType(TextField).first;
      await tester.tap(emailField);
      await tester.enterText(emailField, 'notanemail');

      await tester.tap(find.text('Forgot Password?'));
      await tester.pump();

      expect(
        find.textContaining('Enter your email address'),
        findsOneWidget,
      );
      expect(repo.requestPasswordResetCallCount, 0);
    });

    testWidgets('calls API and shows snackbar for valid email', (tester) async {
      final repo = _StubRepository();
      await tester.pumpWidget(_wrap(const LoginScreen(), repo));
      await tester.pump();

      final emailField = find.byType(TextField).first;
      await tester.tap(emailField);
      await tester.enterText(emailField, 'test@example.com');

      await tester.tap(find.text('Forgot Password?'));
      await tester.pump(); // kick off async
      await tester.pump(); // settle snackbar

      expect(repo.requestPasswordResetCallCount, 1);
      expect(repo.lastPasswordResetEmail, 'test@example.com');
      expect(find.byType(SnackBar), findsOneWidget);
    });
  });
}
