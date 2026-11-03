import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:renier_express/config/app_theme.dart';
import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/screens/auth/register_screen.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';
import 'package:renier_express/utils/api_exception.dart';

import 'support/form_test_fonts.dart';

class _RegistrationRepository extends BackendRepository {
  _RegistrationRepository() : super(ApiClient());

  final requests = <Map<String, String?>>[];
  String? error;
  Completer<void>? pending;

  @override
  Future<SessionUser> register({
    required String fullName,
    required String email,
    required String contactNumber,
    required String password,
    String? dcphIdPhotoPath,
    String? inviteCode,
  }) async {
    requests.add({
      'fullName': fullName,
      'email': email,
      'contactNumber': contactNumber,
      'password': password,
      'dcphIdPhotoPath': dcphIdPhotoPath,
      'inviteCode': inviteCode,
    });
    if (pending != null) await pending!.future;
    if (error != null) throw ApiException(error!);
    return SessionUser(
      id: 'registered-member',
      fullName: fullName,
      email: email,
      contactNumber: contactNumber,
      role: UserRole.member,
      registrationStatus: RegistrationStatus.pending,
      isActive: true,
      accessToken: 'test-token',
    );
  }

  @override
  Future<AccountProfile> me(String accessToken) async => AccountProfile(
    id: 'registered-member',
    fullName: requests.last['fullName']!,
    email: requests.last['email']!,
    contactNumber: requests.last['contactNumber']!,
  );
}

Future<GoRouter> _pump(
  WidgetTester tester, {
  _RegistrationRepository? repository,
  String? initialInviteCode,
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final router = GoRouter(
    initialLocation: '/login',
    routes: [
      GoRoute(
        path: '/login',
        builder: (_, _) => const Scaffold(body: Text('Login destination')),
      ),
      GoRoute(
        path: '/register',
        builder: (_, _) => RegisterScreen(initialInviteCode: initialInviteCode),
      ),
      GoRoute(
        path: '/member',
        builder: (_, _) => const Scaffold(body: Text('Member destination')),
      ),
      GoRoute(
        path: '/terms-of-service',
        builder: (_, _) => const Scaffold(body: Text('Terms destination')),
      ),
      GoRoute(
        path: '/privacy-policy',
        builder: (_, _) => const Scaffold(body: Text('Privacy destination')),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        if (repository != null)
          backendRepositoryProvider.overrideWithValue(repository),
      ],
      child: MaterialApp.router(theme: buildAppTheme(), routerConfig: router),
    ),
  );
  unawaited(router.push<void>('/register'));
  await tester.pump();
  await tester.runAsync(() => GoogleFonts.pendingFonts());
  await tester.pumpAndSettle();
  return router;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(finder, 200);
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _enter(WidgetTester tester, Key key, String text) async {
  final field = find.byKey(key);
  await tester.ensureVisible(field);
  await tester.enterText(field, text);
  await tester.pumpAndSettle();
}

String _value(WidgetTester tester, Key key) => tester
    .widget<TextField>(
      find.descendant(of: find.byKey(key), matching: find.byType(TextField)),
    )
    .controller!
    .text;

Future<void> _details(WidgetTester tester) async {
  await _enter(tester, TestKeys.registerFullName, 'Juan Dela Cruz');
  await _enter(tester, TestKeys.registerEmail, 'juan@example.test');
  await _enter(tester, TestKeys.registerContact, '09171234567');
  await _tap(tester, find.byKey(TestKeys.registerNext));
}

Future<void> _password(WidgetTester tester) async {
  await _enter(tester, TestKeys.registerPassword, 'SecurePass1!');
  await _enter(tester, TestKeys.registerConfirmPassword, 'SecurePass1!');
  await _tap(tester, find.byKey(TestKeys.registerNext));
}

Future<void> _review(WidgetTester tester) async {
  await _details(tester);
  await _password(tester);
  await _enter(tester, TestKeys.registerInviteCode, 'Ab3dE6fGh1');
  await _tap(tester, find.byKey(TestKeys.registerNext));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(installFormTestFonts);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('automation keys identify controls on each registration step', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      await _pump(tester);

      void expectIdentifier(Key key) {
        expect(find.byKey(key), findsOneWidget);
        expect(
          find.ancestor(
            of: find.byKey(key),
            matching: find.byWidgetPredicate(
              (widget) =>
                  widget is Semantics &&
                  widget.properties.identifier == TestKeys.identifierFor(key),
            ),
          ),
          findsOneWidget,
        );
      }

      void expectStep(String title) {
        expectIdentifier(TestKeys.registerHeaderBack);
        expectIdentifier(TestKeys.registerStepIndicator);
        expect(
          find.descendant(
            of: find.byKey(TestKeys.registerStepIndicator),
            matching: find.text(title),
          ),
          findsOneWidget,
        );
      }

      const editKeys = [
        TestKeys.registerReviewEditDetails,
        TestKeys.registerReviewEditPassword,
        TestKeys.registerReviewEditMembership,
      ];
      void expectNoReviewControls() {
        for (final key in editKeys) {
          expect(find.byKey(key), findsNothing);
        }
        expect(find.byKey(TestKeys.registerTerms), findsNothing);
        expect(find.byKey(TestKeys.registerSubmit), findsNothing);
      }

      expectStep('Step 1 of 4: Details');
      expectNoReviewControls();
      expect(find.byKey(TestKeys.registerBack), findsNothing);
      await tester.ensureVisible(find.byKey(TestKeys.registerNext));
      expectIdentifier(TestKeys.registerNext);
      await _details(tester);

      expectStep('Step 2 of 4: Password');
      expectNoReviewControls();
      await tester.ensureVisible(find.byKey(TestKeys.registerNext));
      expectIdentifier(TestKeys.registerNext);
      expectIdentifier(TestKeys.registerBack);
      await _password(tester);

      expectStep('Step 3 of 4: Verify membership');
      expectNoReviewControls();
      await _enter(tester, TestKeys.registerInviteCode, 'Ab3dE6fGh1');
      await tester.ensureVisible(find.byKey(TestKeys.registerNext));
      expectIdentifier(TestKeys.registerNext);
      expectIdentifier(TestKeys.registerBack);
      await _tap(tester, find.byKey(TestKeys.registerNext));

      expectStep('Step 4 of 4: Review');
      expect(find.byKey(TestKeys.registerNext), findsNothing);
      for (var step = 0; step < editKeys.length; step++) {
        await _tap(tester, find.byKey(editKeys[step]));
        expectNoReviewControls();
        expectIdentifier(TestKeys.registerHeaderBack);
        await tester.ensureVisible(find.byKey(TestKeys.registerNext));
        expectIdentifier(TestKeys.registerNext);
        if (step == 0) {
          // Details has only the header Back, including when opened from Review.
          expect(find.byKey(TestKeys.registerBack), findsNothing);
        } else {
          expectIdentifier(TestKeys.registerBack);
        }
        expect(
          find.descendant(
            of: find.byKey(TestKeys.registerNext),
            matching: find.text('Save and review'),
          ),
          findsOneWidget,
        );
        await _tap(tester, find.byKey(TestKeys.registerNext));
        for (final key in editKeys) {
          expectIdentifier(key);
        }
      }
      await _tap(tester, find.byKey(TestKeys.registerBack));
      expectStep('Step 3 of 4: Verify membership');
      await _tap(tester, find.byKey(TestKeys.registerHeaderBack));
      expectStep('Step 2 of 4: Password');
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('Details validates only its fields and rejects Jose P. Rizal', (
    tester,
  ) async {
    await _pump(tester);
    expect(find.text('Step 1 of 4: Details'), findsOneWidget);
    for (final label in [
      '* Required',
      'Full name *',
      'Email *',
      'Phone number *',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.byKey(TestKeys.registerSubmit), findsNothing);
    await _tap(tester, find.text('Next'));
    expect(find.text('Full name is required'), findsOneWidget);
    expect(find.text('Email is required'), findsOneWidget);
    expect(find.text('Phone number is required'), findsOneWidget);
    expect(find.text('Password is required'), findsNothing);

    await _enter(tester, TestKeys.registerFullName, 'Jose P. Rizal');
    await _enter(tester, TestKeys.registerEmail, 'jose@example.test');
    await _enter(tester, TestKeys.registerContact, '09171234567');
    await _tap(tester, find.text('Next'));
    expect(find.text('Step 1 of 4: Details'), findsOneWidget);
    expect(_value(tester, TestKeys.registerFullName), 'Jose P. Rizal');
    expect(find.textContaining('Use letters (A-Z)'), findsOneWidget);
    await _enter(tester, TestKeys.registerFullName, 'Jose Rizal');
    await _tap(tester, find.text('Next'));
    expect(find.text('Step 2 of 4: Password'), findsOneWidget);
    expect(find.text('Password is required'), findsNothing);
  });

  testWidgets('all five password checks tick and untick live', (tester) async {
    await _pump(tester);
    await _details(tester);
    for (final rule in [
      'At least 8 characters',
      'One uppercase letter',
      'One lowercase letter',
      'One number',
      'One special character',
    ]) {
      expect(find.text(rule), findsOneWidget);
      expect(find.bySemanticsLabel('$rule: not met'), findsOneWidget);
    }
    var checks = 0;
    for (final password in ['a', 'Aa', 'Aa1', 'Aa1!', 'Abcdef1!']) {
      await _enter(tester, TestKeys.registerPassword, password);
      expect(find.byIcon(LucideIcons.circleCheck), findsNWidgets(++checks));
    }
    await _enter(tester, TestKeys.registerPassword, '');
    expect(find.byIcon(LucideIcons.circleCheck), findsNothing);
    expect(find.byIcon(LucideIcons.circle), findsNWidgets(5));
  });

  testWidgets(
    'both visibility buttons announce Show password and Hide password',
    (tester) async {
      await _pump(tester);
      await _details(tester);
      for (final key in [
        TestKeys.registerPassword,
        TestKeys.registerConfirmPassword,
      ]) {
        final field = find.byKey(key);
        final input = find.descendant(
          of: field,
          matching: find.byType(TextField),
        );
        expect(tester.widget<TextField>(input).obscureText, isTrue);
        await _tap(
          tester,
          find.descendant(of: field, matching: find.byTooltip('Show password')),
        );
        expect(tester.widget<TextField>(input).obscureText, isFalse);
        await _tap(
          tester,
          find.descendant(of: field, matching: find.byTooltip('Hide password')),
        );
        expect(tester.widget<TextField>(input).obscureText, isTrue);
      }
    },
  );

  testWidgets('password confirmation and membership validation block Next', (
    tester,
  ) async {
    await _pump(tester);
    await _details(tester);
    await _tap(tester, find.text('Next'));
    expect(find.text('Password is required'), findsOneWidget);
    expect(find.text('Confirm your password'), findsOneWidget);
    await _enter(tester, TestKeys.registerPassword, 'SecurePass1!');
    await _enter(tester, TestKeys.registerConfirmPassword, 'Different1!');
    await _tap(tester, find.text('Next'));
    expect(find.text('Passwords do not match'), findsOneWidget);
    await _enter(tester, TestKeys.registerConfirmPassword, 'SecurePass1!');
    await _tap(tester, find.text('Next'));
    expect(find.text('Step 3 of 4: Verify membership'), findsOneWidget);
    expect(find.text('Invite code (optional)'), findsOneWidget);
    expect(find.text('DCPH ID photo (optional)'), findsOneWidget);
    await _tap(tester, find.text('Next'));
    expect(
      find.text(
        'Upload your DCPH ID photo or enter a valid invite code to continue.',
      ),
      findsOneWidget,
    );
    await _enter(tester, TestKeys.registerInviteCode, 'Ab3');
    await _tap(tester, find.text('Next'));
    expect(
      find.text('Enter the full 10-character invite code'),
      findsOneWidget,
    );
    await _enter(tester, TestKeys.registerInviteCode, 'abcdefghij');
    await _tap(tester, find.text('Next'));
    expect(
      find.text('Invite code must include uppercase, lowercase, and a number'),
      findsOneWidget,
    );
    await _enter(tester, TestKeys.registerInviteCode, 'Ab3dE6fGh1');
    await _tap(tester, find.text('Next'));
    expect(find.text('Step 4 of 4: Review'), findsOneWidget);
  });

  testWidgets(
    'Back buttons preserve details, passwords and initial invite code',
    (tester) async {
      await _pump(tester, initialInviteCode: ' Ab3dE6fGh1 ');
      await _details(tester);
      await _enter(tester, TestKeys.registerPassword, 'SecurePass1!');
      await _enter(tester, TestKeys.registerConfirmPassword, 'SecurePass1!');
      await _tap(tester, find.widgetWithText(OutlinedButton, 'Back'));
      expect(_value(tester, TestKeys.registerFullName), 'Juan Dela Cruz');
      expect(_value(tester, TestKeys.registerEmail), 'juan@example.test');
      expect(_value(tester, TestKeys.registerContact), '09171234567');
      await _tap(tester, find.text('Next'));
      expect(_value(tester, TestKeys.registerPassword), 'SecurePass1!');
      expect(_value(tester, TestKeys.registerConfirmPassword), 'SecurePass1!');
      await _tap(tester, find.text('Next'));
      expect(_value(tester, TestKeys.registerInviteCode), 'Ab3dE6fGh1');
      await _tap(tester, find.byTooltip('Back'));
      expect(find.text('Step 2 of 4: Password'), findsOneWidget);
      await _tap(tester, find.text('Next'));
      expect(_value(tester, TestKeys.registerInviteCode), 'Ab3dE6fGh1');
    },
  );

  testWidgets(
    'Android Back visits previous steps before leaving registration',
    (tester) async {
      await _pump(tester);
      await _review(tester);
      for (final title in [
        'Step 3 of 4: Verify membership',
        'Step 2 of 4: Password',
        'Step 1 of 4: Details',
      ]) {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text(title), findsOneWidget);
        expect(find.text('Login destination'), findsNothing);
      }
      expect(_value(tester, TestKeys.registerFullName), 'Juan Dela Cruz');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Login destination'), findsOneWidget);
    },
  );

  testWidgets(
    'Review summarizes values and Edit links validate before returning',
    (tester) async {
      final repo = _RegistrationRepository();
      await _pump(tester, repository: repo);
      await _review(tester);
      for (final value in [
        'Juan Dela Cruz',
        'juan@example.test',
        '09171234567',
        'Ab3dE6fGh1',
      ]) {
        expect(find.text(value), findsOneWidget);
      }
      expect(find.byType(TextField), findsNothing);
      expect(find.text('Password set'), findsOneWidget);
      expect(find.text('SecurePass1!'), findsNothing);
      expect(repo.requests, isEmpty);
      await _tap(tester, find.byKey(TestKeys.registerTerms));
      await _tap(tester, find.text('Edit details'));
      await _enter(tester, TestKeys.registerFullName, 'Jose P. Rizal');
      await _tap(tester, find.text('Save and review'));
      expect(find.textContaining('Use letters (A-Z)'), findsOneWidget);
      await _enter(tester, TestKeys.registerFullName, 'Jose Rizal');
      await _tap(tester, find.text('Save and review'));
      expect(find.text('Jose Rizal'), findsOneWidget);
      await _tap(tester, find.text('Edit password'));
      expect(_value(tester, TestKeys.registerPassword), 'SecurePass1!');
      await _enter(tester, TestKeys.registerPassword, 'UpdatedPass2!');
      await _tap(tester, find.text('Save and review'));
      expect(find.text('Passwords do not match'), findsOneWidget);
      await _enter(tester, TestKeys.registerConfirmPassword, 'UpdatedPass2!');
      await _tap(tester, find.text('Save and review'));
      await _tap(tester, find.text('Edit membership'));
      await _enter(tester, TestKeys.registerInviteCode, 'Bc4eF7gHi2');
      await _tap(tester, find.text('Save and review'));
      expect(find.text('Bc4eF7gHi2'), findsOneWidget);
      expect(
        tester
            .widget<CheckboxListTile>(find.byKey(TestKeys.registerTerms))
            .value,
        isTrue,
      );
      await _tap(tester, find.byKey(TestKeys.registerSubmit));
      expect(repo.requests, [
        {
          'fullName': 'Jose Rizal',
          'email': 'juan@example.test',
          'contactNumber': '09171234567',
          'password': 'UpdatedPass2!',
          'dcphIdPhotoPath': null,
          'inviteCode': 'Bc4eF7gHi2',
        },
      ]);
      expect(find.text('Member destination'), findsOneWidget);
    },
  );

  testWidgets(
    'Submit requires consent and keeps API errors and retry on Review',
    (tester) async {
      final repo = _RegistrationRepository()..error = 'Invite code has expired';
      await _pump(tester, repository: repo);
      await _review(tester);
      await _tap(tester, find.byKey(TestKeys.registerSubmit));
      expect(
        find.text('You need to accept the terms to continue.'),
        findsOneWidget,
      );
      expect(repo.requests, isEmpty);
      await _tap(tester, find.byKey(TestKeys.registerTerms));
      expect(
        find.text('You need to accept the terms to continue.'),
        findsNothing,
      );
      await _tap(tester, find.byKey(TestKeys.registerSubmit));
      expect(find.text('Invite code has expired'), findsOneWidget);
      expect(repo.requests, hasLength(1));
      expect(find.text('Member destination'), findsNothing);
      repo.error = null;
      await _tap(tester, find.byKey(TestKeys.registerSubmit));
      expect(repo.requests, hasLength(2));
      expect(find.text('Member destination'), findsOneWidget);
    },
  );

  testWidgets('pending submission disables Submit, Edit and Back', (
    tester,
  ) async {
    final pending = Completer<void>();
    final repo = _RegistrationRepository()..pending = pending;
    await _pump(tester, repository: repo);
    await _review(tester);
    await _tap(tester, find.byKey(TestKeys.registerTerms));
    await _tap(tester, find.byKey(TestKeys.registerSubmit));
    expect(repo.requests, hasLength(1));
    expect(find.text('Registering...'), findsOneWidget);
    expect(
      tester
          .widget<TextButton>(find.widgetWithText(TextButton, 'Edit details'))
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<IconButton>(
            find.widgetWithIcon(IconButton, LucideIcons.chevronLeft),
          )
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<ElevatedButton>(find.byKey(TestKeys.registerSubmit))
          .onPressed,
      isNull,
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Step 3 of 4: Verify membership'), findsNothing);
    pending.complete();
    await tester.pumpAndSettle();
    expect(find.text('Member destination'), findsOneWidget);
  });
}
