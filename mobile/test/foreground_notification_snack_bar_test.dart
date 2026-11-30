import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renier_express/widgets/foreground_notification_snack_bar.dart';

/// SQA BUG-006 (TC-029/033/034). A push that arrives while the app is open
/// shows a SnackBar. With an "Open" action it used to stay up until swiped,
/// covering and swallowing taps on the bottom buttons underneath (Sign Out,
/// View Invite Codes, Review Application).

/// Past the display duration plus the SnackBar's exit animation (250 ms) with
/// room to spare.
const Duration _pastDismissal = Duration(seconds: 6);

Future<void> _pumpHost(
  WidgetTester tester, {
  required SnackBar snackBar,
  required VoidCallback onBottomButton,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () =>
                  ScaffoldMessenger.of(context).showSnackBar(snackBar),
              child: const Text('Show'),
            ),
          ),
          // Sits where the SnackBar floats, like Sign Out does in Settings.
          bottomNavigationBar: SafeArea(
            child: ElevatedButton(
              onPressed: onBottomButton,
              child: const Text('Sign Out'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Show'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('snackbar with an Open action dismisses itself', (tester) async {
    var bottomTaps = 0;
    await _pumpHost(
      tester,
      snackBar: buildForegroundNotificationSnackBar(
        title: 'Registration approved',
        onOpen: () {},
      ),
      onBottomButton: () => bottomTaps++,
    );
    expect(find.text('Registration approved'), findsOneWidget);

    await tester.pump(_pastDismissal);
    await tester.pumpAndSettle();

    expect(find.text('Registration approved'), findsNothing);
    expect(find.byType(SnackBar), findsNothing);

    // Once gone it no longer stands in front of the button underneath.
    await tester.tap(find.text('Sign Out'));
    expect(bottomTaps, 1);
  });

  testWidgets('Open still navigates while visible', (tester) async {
    var opened = 0;
    await _pumpHost(
      tester,
      snackBar: buildForegroundNotificationSnackBar(
        title: 'Account suspended',
        onOpen: () => opened++,
      ),
      onBottomButton: () {},
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(opened, 1);
  });

  testWidgets('snackbar without a route has no action and also dismisses', (
    tester,
  ) async {
    await _pumpHost(
      tester,
      snackBar: buildForegroundNotificationSnackBar(title: 'New update'),
      onBottomButton: () {},
    );
    expect(find.text('New update'), findsOneWidget);
    expect(find.byType(SnackBarAction), findsNothing);

    await tester.pump(_pastDismissal);
    await tester.pumpAndSettle();

    expect(find.text('New update'), findsNothing);
  });
}
