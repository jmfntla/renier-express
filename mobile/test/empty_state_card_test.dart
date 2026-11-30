import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:renier_express/config/design_tokens.dart';
import 'package:renier_express/widgets/app_ui.dart';

import 'support/form_test_fonts.dart';

/// The optional action slot on [EmptyStateCard].
///
/// Most call sites pass no action, and they must render exactly as they did
/// before the slot existed: icon, title and message, nothing under it.
void main() {
  setUpAll(installFormTestFonts);

  Future<void> pumpCard(WidgetTester tester, EmptyStateCard card) =>
      tester.pumpWidget(MaterialApp(home: Scaffold(body: card)));

  List<Widget> cardChildren(WidgetTester tester) => tester
      .widget<Column>(
        find.descendant(
          of: find.byType(EmptyStateCard),
          matching: find.byType(Column),
        ),
      )
      .children;

  testWidgets('renders no action area when none is given', (tester) async {
    await pumpCard(
      tester,
      const EmptyStateCard(
        icon: Icons.inbox_outlined,
        title: 'Nothing here',
        message: 'Items show up here.',
      ),
    );

    // Icon, gap, title, gap, message: the layout every existing caller had.
    expect(cardChildren(tester), hasLength(5));
    expect(cardChildren(tester).last, isA<Text>());
    expect(
      find.descendant(
        of: find.byType(EmptyStateCard),
        matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
      ),
      findsNothing,
    );
  });

  testWidgets('renders the action under the message when given', (
    tester,
  ) async {
    var taps = 0;
    await pumpCard(
      tester,
      EmptyStateCard(
        icon: Icons.inbox_outlined,
        title: 'Nothing here',
        message: 'Items show up here.',
        action: OutlinedButton(
          onPressed: () => taps++,
          child: const Text('Try again'),
        ),
      ),
    );

    final children = cardChildren(tester);
    expect(children, hasLength(7));
    expect(
      children[5],
      isA<SizedBox>().having((box) => box.height, 'height', AppSpacing.md),
    );
    expect(children.last, isA<OutlinedButton>());
    expect(
      tester.getTopLeft(find.text('Try again')).dy,
      greaterThan(tester.getBottomLeft(find.text('Items show up here.')).dy),
    );

    await tester.tap(find.text('Try again'));
    expect(taps, 1);
  });
}
