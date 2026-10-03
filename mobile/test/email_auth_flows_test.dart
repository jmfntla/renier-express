import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/screens/auth/forgot_password_screen.dart';
import 'package:renier_express/screens/auth/pending_approval_screen.dart';
import 'package:renier_express/screens/auth/verify_email_screen.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';
import 'package:renier_express/widgets/email_verification_banner.dart';

class _StubRepository extends BackendRepository {
  _StubRepository() : super(ApiClient());

  int requestCount = 0;
  int resetCount = 0;
  int verifyCount = 0;
  int resendCount = 0;
  String? lastEmail;
  String? lastCode;
  String? lastNewPassword;

  /// Set to throw from the next reset, standing in for a wrong code.
  Object? resetError;

  @override
  Future<String?> requestPasswordReset(String email) async {
    requestCount++;
    lastEmail = email;
    return 'If an account exists for that email, we have sent it a 6-digit '
        'reset code. It expires in 10 minutes.';
  }

  @override
  Future<String?> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    resetCount++;
    lastEmail = email;
    lastCode = code;
    lastNewPassword = newPassword;
    final error = resetError;
    if (error != null) {
      throw error;
    }
    return 'Password updated. Sign in with your new password.';
  }

  @override
  Future<String?> verifyEmail(String accessToken, String code) async {
    verifyCount++;
    lastCode = code;
    return 'Email confirmed.';
  }

  @override
  Future<String?> resendEmailVerification(String accessToken) async {
    resendCount++;
    return 'Enter the 6-digit code we sent to test@example.com.';
  }

  @override
  Future<List<NotificationItem>> notifications(
    String accessToken, {
    bool forceRefresh = false,
    int? limit,
    int? offset,
  }) async {
    return const [];
  }

  @override
  Future<AccountProfile> me(String accessToken) async {
    return const AccountProfile(
      id: 'test-id',
      fullName: 'Test User',
      email: 'test@example.com',
      contactNumber: '09171234567',
    );
  }
}

SessionUser _user({
  String? emailVerifiedAt,
  RegistrationStatus registrationStatus = RegistrationStatus.approved,
}) {
  return SessionUser(
    id: 'test-id',
    email: 'test@example.com',
    fullName: 'Test User',
    role: UserRole.member,
    registrationStatus: registrationStatus,
    isActive: true,
    accessToken: 'fake-token',
    emailVerifiedAt: emailVerifiedAt,
  );
}

class _FakeSessionNotifier extends SessionNotifier {
  _FakeSessionNotifier(SessionUser user, BackendRepository repo, Ref ref)
    : super(repo, ref) {
    state = user;
  }
}

Widget _wrap(
  Widget screen,
  _StubRepository repo, {
  SessionUser? session,
}) {
  return ProviderScope(
    overrides: [
      backendRepositoryProvider.overrideWithValue(repo),
      if (session != null)
        sessionProvider.overrideWith(
          (ref) => _FakeSessionNotifier(session, repo, ref),
        ),
    ],
    child: MaterialApp.router(
      routerConfig: GoRouter(
        routes: [
          GoRoute(path: '/', builder: (ctx, _) => screen),
          GoRoute(
            path: '/login',
            builder: (ctx, _) =>
                const SizedBox(key: ValueKey('login-placeholder')),
          ),
          GoRoute(
            path: '/account/verify-email',
            builder: (ctx, _) => const VerifyEmailScreen(),
          ),
        ],
      ),
    ),
  );
}

/// Tap something that may have scrolled below the fold.
///
/// The forgot-password form grew helper text under each field, which pushed
/// the confirm button past the bottom of the default 800x600 test viewport;
/// a bare `tap()` then fired at an offset outside the render tree and silently
/// did nothing. Scrolling to the target first keeps the test about the flow
/// rather than about how tall the form happens to be.
Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  group('ForgotPasswordScreen — code then password', () {
    Future<void> requestCode(WidgetTester tester) async {
      await tester.enterText(
        find.byKey(TestKeys.forgotPasswordEmail),
        'test@example.com',
      );
      await _tap(tester, find.byKey(TestKeys.forgotPasswordSubmit));
    }

    testWidgets('asks for the code only after one has been requested', (
      tester,
    ) async {
      final repo = _StubRepository();
      await tester.pumpWidget(_wrap(const ForgotPasswordScreen(), repo));
      await tester.pump();

      // Step one is the email alone. Showing the code box up front would
      // invite people to type a code they have not been sent yet.
      expect(find.byKey(TestKeys.forgotPasswordCode), findsNothing);

      await requestCode(tester);

      expect(repo.requestCount, 1);
      expect(find.byKey(TestKeys.forgotPasswordCode), findsOneWidget);
    });

    testWidgets('sends the code and the new password together', (tester) async {
      final repo = _StubRepository();
      await tester.pumpWidget(_wrap(const ForgotPasswordScreen(), repo));
      await tester.pump();
      await requestCode(tester);

      await tester.enterText(
        find.byKey(TestKeys.forgotPasswordCode),
        '048213',
      );
      await tester.enterText(
        find.byKey(TestKeys.forgotPasswordNewPassword),
        'FreshPass456!',
      );
      await tester.enterText(
        find.byType(TextFormField).last,
        'FreshPass456!',
      );
      await _tap(tester, find.byKey(TestKeys.forgotPasswordConfirm));

      expect(repo.resetCount, 1);
      expect(repo.lastCode, '048213');
      expect(repo.lastNewPassword, 'FreshPass456!');
      // The email typed in step one is carried forward rather than asked for
      // a second time.
      expect(repo.lastEmail, 'test@example.com');
      expect(find.byKey(TestKeys.forgotPasswordBackToLogin), findsOneWidget);
    });

    testWidgets('will not submit a code that is not six digits', (
      tester,
    ) async {
      final repo = _StubRepository();
      await tester.pumpWidget(_wrap(const ForgotPasswordScreen(), repo));
      await tester.pump();
      await requestCode(tester);

      await tester.enterText(find.byKey(TestKeys.forgotPasswordCode), '123');
      await tester.enterText(
        find.byKey(TestKeys.forgotPasswordNewPassword),
        'FreshPass456!',
      );
      await tester.enterText(
        find.byType(TextFormField).last,
        'FreshPass456!',
      );
      await _tap(tester, find.byKey(TestKeys.forgotPasswordConfirm));

      expect(repo.resetCount, 0);
      expect(find.text('The code is 6 digits'), findsOneWidget);
    });

    testWidgets('rejects a weak password before the round trip', (
      tester,
    ) async {
      final repo = _StubRepository();
      await tester.pumpWidget(_wrap(const ForgotPasswordScreen(), repo));
      await tester.pump();
      await requestCode(tester);

      await tester.enterText(
        find.byKey(TestKeys.forgotPasswordCode),
        '048213',
      );
      await tester.enterText(
        find.byKey(TestKeys.forgotPasswordNewPassword),
        'alllowercase1!',
      );
      await tester.enterText(
        find.byType(TextFormField).last,
        'alllowercase1!',
      );
      await _tap(tester, find.byKey(TestKeys.forgotPasswordConfirm));

      // Mirrors the backend's ResetPasswordDto, so the member is told what is
      // wrong without spending their one-use code to find out.
      expect(repo.resetCount, 0);
      expect(find.text('Add an uppercase letter'), findsOneWidget);
    });

    testWidgets('keeps the code on screen when the reset fails', (
      tester,
    ) async {
      final repo = _StubRepository()..resetError = Exception('bad code');
      await tester.pumpWidget(_wrap(const ForgotPasswordScreen(), repo));
      await tester.pump();
      await requestCode(tester);

      await tester.enterText(
        find.byKey(TestKeys.forgotPasswordCode),
        '000000',
      );
      await tester.enterText(
        find.byKey(TestKeys.forgotPasswordNewPassword),
        'FreshPass456!',
      );
      await tester.enterText(
        find.byType(TextFormField).last,
        'FreshPass456!',
      );
      await _tap(tester, find.byKey(TestKeys.forgotPasswordConfirm));

      // A wrong code must not throw the member back to step one: the code they
      // were mailed is still the live one.
      expect(find.byKey(TestKeys.forgotPasswordCode), findsOneWidget);
      expect(find.byKey(TestKeys.forgotPasswordBackToLogin), findsNothing);
    });
  });

  group('EmailVerificationBanner', () {
    testWidgets('prompts an account with an unconfirmed email', (tester) async {
      final repo = _StubRepository();
      await tester.pumpWidget(
        _wrap(
          const Scaffold(body: EmailVerificationBanner()),
          repo,
          session: _user(),
        ),
      );
      await tester.pump();

      expect(find.byKey(TestKeys.verifyEmailBanner), findsOneWidget);
    });

    testWidgets('disappears once the email is confirmed', (tester) async {
      final repo = _StubRepository();
      await tester.pumpWidget(
        _wrap(
          const Scaffold(body: EmailVerificationBanner()),
          repo,
          session: _user(emailVerifiedAt: '2026-09-10T00:00:00Z'),
        ),
      );
      await tester.pump();

      expect(find.byKey(TestKeys.verifyEmailBanner), findsNothing);
    });
  });

  // A member who registers lands on the pending screen holding a live code,
  // and the three profile screens that carry the banner are not where they
  // are. The screen has to prompt them itself.
  group('PendingApprovalScreen', () {
    testWidgets('prompts an unconfirmed member', (tester) async {
      final repo = _StubRepository();
      await tester.pumpWidget(
        _wrap(
          const PendingApprovalScreen(),
          repo,
          session: _user(registrationStatus: RegistrationStatus.pending),
        ),
      );
      await tester.pump();

      expect(find.byKey(TestKeys.verifyEmailBanner), findsOneWidget);
    });

    testWidgets('shows no prompt once confirmed', (tester) async {
      final repo = _StubRepository();
      await tester.pumpWidget(
        _wrap(
          const PendingApprovalScreen(),
          repo,
          session: _user(
            registrationStatus: RegistrationStatus.pending,
            emailVerifiedAt: '2026-09-10T00:00:00Z',
          ),
        ),
      );
      await tester.pump();

      expect(find.byKey(TestKeys.verifyEmailBanner), findsNothing);
    });
  });

  group('VerifyEmailScreen', () {
    testWidgets('submits the code', (tester) async {
      final repo = _StubRepository();
      await tester.pumpWidget(
        _wrap(const VerifyEmailScreen(), repo, session: _user()),
      );
      await tester.pump();

      await tester.enterText(find.byKey(TestKeys.verifyEmailCode), '048213');
      await tester.tap(find.byKey(TestKeys.verifyEmailSubmit));
      await tester.pumpAndSettle();

      expect(repo.verifyCount, 1);
      expect(repo.lastCode, '048213');
    });

    testWidgets('asks for another code on resend', (tester) async {
      final repo = _StubRepository();
      await tester.pumpWidget(
        _wrap(const VerifyEmailScreen(), repo, session: _user()),
      );
      await tester.pump();

      await tester.tap(find.byKey(TestKeys.verifyEmailResend));
      await tester.pumpAndSettle();

      expect(repo.resendCount, 1);
      expect(repo.verifyCount, 0);
    });
  });
}
