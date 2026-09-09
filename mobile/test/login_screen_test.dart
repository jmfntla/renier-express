import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/screens/auth/forgot_password_screen.dart';
import 'package:renier_express/screens/auth/login_screen.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';

// Minimal stub — only the method under test needs implementing.
class _StubRepository extends BackendRepository {
  _StubRepository() : super(ApiClient());

  int requestPasswordResetCallCount = 0;
  String? lastPasswordResetEmail;

  @override
  Future<String?> requestPasswordReset(String email) async {
    requestPasswordResetCallCount++;
    lastPasswordResetEmail = email;
    return 'If an account exists for that email, an admin will be in touch.';
  }

  @override
  Future<SessionUser> login(String email, String password) async {
    throw UnimplementedError();
  }
}

/// The reset screen is a real route here rather than a placeholder, because
/// F65 moved the whole request onto it: the login screen's only job now is to
/// get the user there with the typed email in hand.
GoRouter _router(Widget screen) {
  return GoRouter(
    routes: [
      GoRoute(path: '/', builder: (ctx, _) => screen),
      GoRoute(path: '/register', builder: (ctx, _) => const SizedBox()),
      GoRoute(
        path: '/login',
        builder: (ctx, _) => const SizedBox(key: ValueKey('login-placeholder')),
      ),
      GoRoute(
        path: '/forgot-password',
        builder: (ctx, state) => ForgotPasswordScreen(
          initialEmail: state.extra is String ? state.extra! as String : null,
        ),
      ),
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
  group('LoginScreen — credentials are not shipped', () {
    // Regression guard for the 2026-09-08 sweep (F24): the release APK opened
    // with member@renierexpress.local / member123 already typed in.
    testWidgets('email and password start empty', (tester) async {
      await tester.pumpWidget(_wrap(const LoginScreen(), _StubRepository()));
      await tester.pump();

      final fields = tester.widgetList<TextField>(find.byType(TextField));
      expect(fields.length, 2);
      for (final field in fields) {
        expect(field.controller?.text, isEmpty);
      }
    });
  });

  group('LoginScreen — Forgot Password has its own screen (F65)', () {
    testWidgets('tapping it navigates instead of firing a reset', (
      tester,
    ) async {
      final repo = _StubRepository();
      await tester.pumpWidget(_wrap(const LoginScreen(), repo));
      await tester.pump();

      await tester.tap(find.text('Forgot Password?'));
      await tester.pumpAndSettle();

      expect(find.byType(ForgotPasswordScreen), findsOneWidget);
      // The old behaviour reset against whatever was in the Email box, which
      // on the shipped build was the demo account.
      expect(repo.requestPasswordResetCallCount, 0);
    });

    testWidgets('carries the typed email into the reset screen', (
      tester,
    ) async {
      final repo = _StubRepository();
      await tester.pumpWidget(_wrap(const LoginScreen(), repo));
      await tester.pump();

      final emailField = find.byType(TextField).first;
      await tester.enterText(emailField, 'test@example.com');

      await tester.tap(find.text('Forgot Password?'));
      await tester.pumpAndSettle();

      final field = tester.widget<TextFormField>(find.byType(TextFormField));
      expect(field.controller?.text, 'test@example.com');
      expect(repo.requestPasswordResetCallCount, 0);
    });
  });

  group('ForgotPasswordScreen', () {
    Widget wrapScreen(_StubRepository repo, {String? initialEmail}) {
      return _wrap(const LoginScreen(), repo);
    }

    testWidgets('rejects an invalid email without calling the API', (
      tester,
    ) async {
      final repo = _StubRepository();
      await tester.pumpWidget(wrapScreen(repo));
      await tester.pump();

      final emailField = find.byType(TextField).first;
      await tester.enterText(emailField, 'notanemail');
      await tester.tap(find.text('Forgot Password?'));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(ElevatedButton));
      await tester.pumpAndSettle();

      expect(repo.requestPasswordResetCallCount, 0);
      expect(find.byType(ForgotPasswordScreen), findsOneWidget);
    });

    testWidgets('submits once and shows the server acknowledgement', (
      tester,
    ) async {
      final repo = _StubRepository();
      await tester.pumpWidget(wrapScreen(repo));
      await tester.pump();

      final emailField = find.byType(TextField).first;
      await tester.enterText(emailField, 'test@example.com');
      await tester.tap(find.text('Forgot Password?'));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(ElevatedButton));
      await tester.pumpAndSettle();

      expect(repo.requestPasswordResetCallCount, 1);
      expect(repo.lastPasswordResetEmail, 'test@example.com');
      // The backend raises the request with an admin; it never sends a link,
      // so the screen shows what the server actually said.
      expect(
        find.textContaining('an admin will be in touch'),
        findsOneWidget,
      );
    });
  });
}
