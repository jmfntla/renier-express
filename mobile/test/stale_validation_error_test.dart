import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/screens/auth/register_screen.dart';
import 'package:renier_express/screens/member/create_booking_screen.dart';

import 'booking_test_support.dart';

// Regression guards for the 2026-09-08 sweep:
//   F38 — create_booking_screen: "Enter the item amount to collect" (and the
//         item description error) stayed red after a valid value was typed.
//   F30 — register_screen: "You need to accept the terms to continue." stayed
//         visible after the checkbox was ticked.
// Both were "errors only clear on the next submit". The shared fix is the
// framework trigger: field-level AutovalidateMode.onUserInteraction, which
// re-runs the *same* validator on every change instead of clearing blindly.

GoRouter _router(Widget screen) {
  return GoRouter(
    routes: [
      GoRoute(path: '/', builder: (ctx, _) => screen),
      GoRoute(path: '/login', builder: (ctx, _) => const SizedBox()),
      GoRoute(path: '/terms-of-service', builder: (ctx, _) => const SizedBox()),
      GoRoute(path: '/member', builder: (ctx, _) => const SizedBox()),
    ],
  );
}

Widget _wrap(Widget screen) {
  return ProviderScope(
    child: MaterialApp.router(routerConfig: _router(screen)),
  );
}

/// A tall viewport keeps the long booking form laid out in one pass; taps
/// still go through [WidgetTester.ensureVisible].
void _useTallViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(600, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

// Registration now reaches consent only after its three validated steps.
Future<void> _reachRegistrationReview(WidgetTester tester) async {
  await tester.enterText(
    find.byKey(TestKeys.registerFullName),
    'Juan Dela Cruz',
  );
  await tester.enterText(
    find.byKey(TestKeys.registerEmail),
    'juan@example.test',
  );
  await tester.enterText(find.byKey(TestKeys.registerContact), '09171234567');
  await _tap(tester, find.text('Next'));
  await tester.enterText(find.byKey(TestKeys.registerPassword), 'SecurePass1!');
  await tester.enterText(
    find.byKey(TestKeys.registerConfirmPassword),
    'SecurePass1!',
  );
  await _tap(tester, find.text('Next'));
  await tester.enterText(find.byKey(TestKeys.registerInviteCode), 'Ab3dE6fGh1');
  await _tap(tester, find.text('Next'));
}

void main() {
  group('CreateBookingScreen — stale validation errors (F38)', () {
    testWidgets('COD amount error clears as soon as a valid amount is typed', (
      tester,
    ) async {
      _useTallViewport(tester);
      await tester.pumpWidget(_wrap(const CreateBookingScreen()));
      await tester.pumpAndSettle();
      await reachBookingParcel(tester);

      await _tap(
        tester,
        find.widgetWithText(SwitchListTile, 'Cash on Delivery'),
      );

      final codField = find.ancestor(
        of: find.text('PHP '),
        matching: find.byType(TextField),
      );
      expect(codField, findsOneWidget);

      await _tap(tester, find.byKey(TestKeys.bookingNext));
      expect(find.text('Enter the item amount to collect'), findsOneWidget);

      // The bug: this used to leave the error rendered until the next submit.
      //
      // Settle rather than pump a single frame: these fields carry helper text
      // now, and InputDecorator cross-fades between the helper and the error
      // instead of swapping them, so the outgoing error survives a frame. The
      // assertion is about the error going away without another submit, not
      // about which frame it goes away on.
      await tester.enterText(codField, '2500');
      await tester.pumpAndSettle();

      expect(find.text('Enter the item amount to collect'), findsNothing);
      expect(find.text('Recipient total due: PHP 2600.00'), findsOneWidget);
    });

    testWidgets('COD amount of 0 is still rejected on the same keystroke', (
      tester,
    ) async {
      _useTallViewport(tester);
      await tester.pumpWidget(_wrap(const CreateBookingScreen()));
      await tester.pumpAndSettle();
      await reachBookingParcel(tester);

      await _tap(
        tester,
        find.widgetWithText(SwitchListTile, 'Cash on Delivery'),
      );

      final codField = find.ancestor(
        of: find.text('PHP '),
        matching: find.byType(TextField),
      );

      await _tap(tester, find.byKey(TestKeys.bookingNext));
      expect(find.text('Enter the item amount to collect'), findsOneWidget);

      await tester.enterText(codField, '2500');
      await tester.pumpAndSettle();
      expect(find.text('Enter the item amount to collect'), findsNothing);

      // Revalidation, not blind clearing: an invalid amount brings it back
      // without needing another submit. Zero now fails as "more than zero"
      // rather than as "missing", so either wording proves the re-run.
      await tester.enterText(codField, '0');
      await tester.pumpAndSettle();
      expect(find.text('Amount must be more than zero'), findsOneWidget);
    });

    testWidgets('item description error clears without a second submit', (
      tester,
    ) async {
      _useTallViewport(tester);
      await tester.pumpWidget(_wrap(const CreateBookingScreen()));
      await tester.pumpAndSettle();
      await reachBookingParcel(tester);

      await _tap(tester, find.byKey(TestKeys.bookingNext));
      expect(find.text('Item description is required'), findsOneWidget);

      await tester.enterText(
        find.byKey(TestKeys.bookingItemDescription),
        'Hot Wheels 1:64 cars (x5)',
      );
      await tester.pumpAndSettle();

      expect(find.text('Item description is required'), findsNothing);
    });
  });

  group('RegisterScreen — stale terms error (F30)', () {
    const termsError = 'You need to accept the terms to continue.';

    testWidgets('terms error clears as soon as the checkbox is ticked', (
      tester,
    ) async {
      _useTallViewport(tester);
      await tester.pumpWidget(_wrap(const RegisterScreen()));
      await tester.pumpAndSettle();

      await _reachRegistrationReview(tester);
      await _tap(tester, find.byKey(TestKeys.registerSubmit));
      expect(find.text(termsError), findsOneWidget);

      // The bug: ticking the box left the message on screen until the next
      // submit attempt.
      await _tap(tester, find.byKey(TestKeys.registerTerms));
      expect(find.text(termsError), findsNothing);
    });

    testWidgets('unticking the box brings the terms error back', (
      tester,
    ) async {
      _useTallViewport(tester);
      await tester.pumpWidget(_wrap(const RegisterScreen()));
      await tester.pumpAndSettle();

      await _reachRegistrationReview(tester);
      await _tap(tester, find.byKey(TestKeys.registerSubmit));
      expect(find.text(termsError), findsOneWidget);

      await _tap(tester, find.byKey(TestKeys.registerTerms));
      expect(find.text(termsError), findsNothing);

      // The terms-required rule is unchanged — it is only the moment the
      // message appears and disappears that moved.
      await _tap(tester, find.byKey(TestKeys.registerTerms));
      expect(find.text(termsError), findsOneWidget);
    });
  });
}
