import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:renier_express/config/app_theme.dart';
import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/screens/admin/batch_add_orders_screen.dart';
import 'package:renier_express/screens/admin/batch_split_screen.dart';
import 'package:renier_express/utils/api_exception.dart';

import 'support/form_test_fonts.dart';

/// Behaviour of the full-screen add-orders and split-batch pickers that
/// replaced the batch detail bottom sheets: load states, the live count on the
/// button, failures that keep the selection, and the discard prompt.

const _today = '2026-11-02';

BatchStopDetail _stop(
  String id, {
  String orderId = '',
  String type = 'delivery',
  String name = 'Recipient',
  String address = 'Marilao, Bulacan',
  String? window,
  bool sameDay = false,
}) {
  return BatchStopDetail(
    id: id,
    orderId: orderId.isEmpty ? 'order-$id' : orderId,
    type: type,
    scheduledDate: _today,
    address: address,
    latitude: 14.8,
    longitude: 120.9,
    contactName: name,
    contactNumber: '09170000000',
    assignedHub: 'bulacan',
    isCompleted: false,
    createdAt: _today,
    referenceCode: 'RE-${id.toUpperCase()}',
    recipientName: name,
    timeWindowPreference: window,
    preferredPickupDate: _today,
    preferredDeliveryDate: sameDay ? _today : '2026-11-03',
  );
}

BatchDetail _batch(List<BatchStopDetail> stops) {
  return BatchDetail(
    id: 'batch-1',
    batchCode: 'BATCH-001',
    hub: 'bulacan',
    stopCount: stops.length,
    batchDate: _today,
    isConfirmed: false,
    isRouteOptimized: false,
    canEdit: true,
    status: 'draft',
    stops: stops,
  );
}

/// Pushes [screen] from a host page and records what it pops with, so the
/// tests see exactly what the batch detail screen would receive.
class _Host {
  Object? result;
  bool popped = false;

  Future<void> pump(WidgetTester tester, Widget screen) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 1400);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: buildAppTheme(),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () async {
                    result = await Navigator.of(
                      context,
                    ).push(MaterialPageRoute(builder: (_) => screen));
                    popped = true;
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pump();
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

FilledButton _button(WidgetTester tester, ValueKey<String> key) =>
    tester.widget<FilledButton>(find.byKey(key));

String _buttonLabel(WidgetTester tester, ValueKey<String> key) {
  final text = find.descendant(
    of: find.byKey(key),
    matching: find.byType(Text),
  );
  return tester.widget<Text>(text).data!;
}

void main() {
  setUp(installFormTestFonts);

  group('BatchAddOrdersScreen', () {
    Widget screen({
      required Future<List<BatchStopDetail>> Function() load,
      Future<void> Function(String stopId)? add,
    }) => BatchAddOrdersScreen(
      batch: _batch([_stop('in-1')]),
      loadStops: load,
      addStop: add ?? (_) async {},
    );

    testWidgets('shows a spinner, then the eligible stops', (tester) async {
      final gate = Completer<List<BatchStopDetail>>();
      final host = _Host();
      await host.pump(tester, screen(load: () => gate.future));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.byKey(TestKeys.adminBatchAddToBatch), findsNothing);

      gate.complete([
        _stop('a', name: 'Liza Mendoza', window: 'morning'),
        _stop('b', name: 'Jo Reyes'),
      ]);
      await tester.pumpAndSettle();
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text('Deliver to: Liza Mendoza'), findsOneWidget);
      expect(find.text('Morning'), findsOneWidget);
      expect(find.text('Add stops'), findsOneWidget);
      expect(
        find.text(
          'Stops without a batch for BATCH-001 (Bulacan, same date). Pickup and delivery are listed separately.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(TestKeys.adminBatchStopPick('b')), findsOneWidget);
    });

    testWidgets('shows the empty state when nothing is eligible', (
      tester,
    ) async {
      final host = _Host();
      await host.pump(tester, screen(load: () async => const []));
      await tester.pumpAndSettle();
      expect(find.byKey(TestKeys.adminBatchOrdersEmpty), findsOneWidget);
      expect(
        find.text('There are no stops without a batch for this date and hub.'),
        findsOneWidget,
      );
      expect(find.text('No stops without a batch'), findsOneWidget);
      expect(find.byKey(TestKeys.adminBatchAddToBatch), findsNothing);
    });

    testWidgets('a load failure offers a retry that recovers', (tester) async {
      var calls = 0;
      final host = _Host();
      await host.pump(
        tester,
        screen(
          load: () async {
            calls++;
            if (calls == 1) throw const ApiException("Can't reach the server.");
            return [_stop('a')];
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(TestKeys.adminBatchOrdersError), findsOneWidget);
      expect(find.text("Can't reach the server."), findsOneWidget);
      expect(find.text("We couldn't load stops. Try again."), findsOneWidget);

      await _tap(tester, find.byKey(TestKeys.adminBatchOrdersRetry));
      expect(calls, 2);
      expect(find.byKey(TestKeys.adminBatchOrdersError), findsNothing);
      expect(find.byKey(TestKeys.adminBatchStopPick('a')), findsOneWidget);
    });

    testWidgets('the button counts the selection and is disabled at zero', (
      tester,
    ) async {
      final host = _Host();
      await host.pump(
        tester,
        screen(load: () async => [_stop('a'), _stop('b'), _stop('c')]),
      );
      await tester.pumpAndSettle();
      expect(_button(tester, TestKeys.adminBatchAddToBatch).onPressed, isNull);
      expect(
        _buttonLabel(tester, TestKeys.adminBatchAddToBatch),
        'Select stops to add',
      );

      await _tap(tester, find.byKey(TestKeys.adminBatchStopPick('a')));
      expect(_buttonLabel(tester, TestKeys.adminBatchAddToBatch), 'Add 1 stop');
      await _tap(tester, find.byKey(TestKeys.adminBatchStopPick('c')));
      await _tap(tester, find.byKey(TestKeys.adminBatchStopPick('b')));
      expect(
        _buttonLabel(tester, TestKeys.adminBatchAddToBatch),
        'Add 3 stops',
      );
      expect(
        _button(tester, TestKeys.adminBatchAddToBatch).onPressed,
        isNotNull,
      );

      await _tap(tester, find.byKey(TestKeys.adminBatchStopPick('b')));
      await _tap(tester, find.byKey(TestKeys.adminBatchStopPick('a')));
      await _tap(tester, find.byKey(TestKeys.adminBatchStopPick('c')));
      expect(_button(tester, TestKeys.adminBatchAddToBatch).onPressed, isNull);
    });

    testWidgets('pickups are added before deliveries', (tester) async {
      final order = <String>[];
      final host = _Host();
      await host.pump(
        tester,
        screen(
          load: () async => [
            _stop('d1', orderId: 'o1'),
            _stop('p1', orderId: 'o1', type: 'pickup'),
          ],
          add: (id) async => order.add(id),
        ),
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(TestKeys.adminBatchStopPick('d1')));
      await _tap(tester, find.byKey(TestKeys.adminBatchStopPick('p1')));
      await _tap(tester, find.byKey(TestKeys.adminBatchAddToBatch));
      expect(order, ['p1', 'd1']);
      expect(host.popped, isTrue);
      expect(host.result, ['p1', 'd1']);
    });

    testWidgets('a failed add keeps the rest selected and a retry succeeds', (
      tester,
    ) async {
      var failB = true;
      final added = <String>[];
      final host = _Host();
      await host.pump(
        tester,
        screen(
          load: () async => [_stop('a'), _stop('b')],
          add: (id) async {
            if (id == 'b' && failB) {
              throw const ApiException("Can't reach the server.");
            }
            added.add(id);
          },
        ),
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(TestKeys.adminBatchStopPick('a')));
      await _tap(tester, find.byKey(TestKeys.adminBatchStopPick('b')));
      await _tap(tester, find.byKey(TestKeys.adminBatchAddToBatch));

      expect(host.popped, isFalse);
      expect(find.byType(BatchAddOrdersScreen), findsOneWidget);
      expect(
        find.text("Added 1 of 2. 1 still selected: Can't reach the server."),
        findsOneWidget,
      );
      // The stop that went in leaves the list; the one that failed stays
      // selected.
      expect(find.byKey(TestKeys.adminBatchStopPick('a')), findsNothing);
      expect(
        tester
            .widget<Checkbox>(
              find.descendant(
                of: find.byKey(TestKeys.adminBatchStopPick('b')),
                matching: find.byType(Checkbox),
              ),
            )
            .value,
        isTrue,
      );
      expect(_buttonLabel(tester, TestKeys.adminBatchAddToBatch), 'Add 1 stop');

      failB = false;
      await _tap(tester, find.byKey(TestKeys.adminBatchAddToBatch));
      expect(host.popped, isTrue);
      expect(host.result, ['a', 'b']);
      expect(added, ['a', 'b']);
    });

    testWidgets('leaving with a selection asks before discarding it', (
      tester,
    ) async {
      final host = _Host();
      await host.pump(
        tester,
        screen(load: () async => [_stop('a'), _stop('b')]),
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(TestKeys.adminBatchStopPick('a')));

      await _tap(tester, find.byKey(TestKeys.adminBatchOrdersClose));
      expect(find.text('Discard selection?'), findsOneWidget);
      await _tap(tester, find.text('Keep editing'));
      expect(find.byType(BatchAddOrdersScreen), findsOneWidget);
      expect(_buttonLabel(tester, TestKeys.adminBatchAddToBatch), 'Add 1 stop');

      // System back takes the same route as the close button.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Discard selection?'), findsOneWidget);
      await _tap(tester, find.text('Discard'));
      expect(find.byType(BatchAddOrdersScreen), findsNothing);
      expect(host.popped, isTrue);
      expect(host.result, isNull);
    });

    testWidgets('leaving with nothing selected does not ask', (tester) async {
      final host = _Host();
      await host.pump(tester, screen(load: () async => [_stop('a')]));
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(TestKeys.adminBatchOrdersClose));
      expect(find.text('Discard selection?'), findsNothing);
      expect(find.byType(BatchAddOrdersScreen), findsNothing);
    });

    testWidgets('a long list can be searched without losing the selection', (
      tester,
    ) async {
      final host = _Host();
      await host.pump(
        tester,
        screen(
          load: () async => [
            for (var i = 1; i <= 6; i++)
              _stop('s$i', name: i == 4 ? 'Liza Mendoza' : 'Person $i'),
          ],
        ),
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(TestKeys.adminBatchStopPick('s1')));
      await tester.enterText(
        find.byKey(TestKeys.adminBatchOrdersSearch),
        'liza',
      );
      await tester.pumpAndSettle();
      expect(find.byKey(TestKeys.adminBatchStopPick('s4')), findsOneWidget);
      expect(find.byKey(TestKeys.adminBatchStopPick('s1')), findsNothing);
      await _tap(tester, find.byKey(TestKeys.adminBatchStopPick('s4')));
      // The hidden selection still counts.
      expect(
        _buttonLabel(tester, TestKeys.adminBatchAddToBatch),
        'Add 2 stops',
      );
    });
  });

  group('BatchSplitScreen', () {
    final stops = [_stop('a'), _stop('b'), _stop('c')];

    testWidgets('submit needs at least one stop moving and one staying', (
      tester,
    ) async {
      final host = _Host();
      await host.pump(
        tester,
        BatchSplitScreen(batch: _batch(stops), onSplit: (_) async {}),
      );
      await tester.pumpAndSettle();
      expect(_button(tester, TestKeys.adminBatchSplitSubmit).onPressed, isNull);
      expect(
        _buttonLabel(tester, TestKeys.adminBatchSplitSubmit),
        'Select stops to move',
      );

      await _tap(tester, find.byKey(TestKeys.adminBatchStopPick('b')));
      expect(
        _buttonLabel(tester, TestKeys.adminBatchSplitSubmit),
        'Move 1 stop to new batch',
      );
      expect(
        _button(tester, TestKeys.adminBatchSplitSubmit).onPressed,
        isNotNull,
      );

      await _tap(tester, find.byKey(TestKeys.adminBatchSplitSelectAll));
      expect(_button(tester, TestKeys.adminBatchSplitSubmit).onPressed, isNull);
      expect(
        find.textContaining('At least one stop must stay in BATCH-001'),
        findsOneWidget,
      );

      await _tap(tester, find.byKey(TestKeys.adminBatchStopPick('a')));
      expect(find.textContaining('At least one stop must stay'), findsNothing);
      expect(
        _buttonLabel(tester, TestKeys.adminBatchSplitSubmit),
        'Move 2 stops to new batch',
      );

      await _tap(tester, find.byKey(TestKeys.adminBatchSplitClear));
      expect(_button(tester, TestKeys.adminBatchSplitSubmit).onPressed, isNull);
    });

    testWidgets('a one-stop batch explains there is nothing to split', (
      tester,
    ) async {
      final host = _Host();
      await host.pump(
        tester,
        BatchSplitScreen(batch: _batch([_stop('a')]), onSplit: (_) async {}),
      );
      await tester.pumpAndSettle();
      expect(find.text('Nothing to split'), findsOneWidget);
      expect(find.text('A hub is the base a batch runs from.'), findsOneWidget);
      expect(
        find.text(
          'The stops you select move to a new batch for the same date, hub and rider. The rest stay in BATCH-001.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(TestKeys.adminBatchSplitSubmit), findsNothing);
    });

    testWidgets('warns when a same-day pickup and delivery are split up', (
      tester,
    ) async {
      final host = _Host();
      await host.pump(
        tester,
        BatchSplitScreen(
          batch: _batch([
            _stop('p1', orderId: 'o1', type: 'pickup', sameDay: true),
            _stop('d1', orderId: 'o1', sameDay: true),
            _stop('x'),
          ]),
          onSplit: (_) async {},
        ),
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(TestKeys.adminBatchStopPick('p1')));
      expect(find.textContaining('RE-P1: same-day pickup'), findsOneWidget);
      await _tap(tester, find.byKey(TestKeys.adminBatchStopPick('d1')));
      expect(find.textContaining('same-day pickup'), findsNothing);
    });

    testWidgets('a failed split keeps the selection and a retry succeeds', (
      tester,
    ) async {
      final calls = <List<String>>[];
      var fail = true;
      final host = _Host();
      await host.pump(
        tester,
        BatchSplitScreen(
          batch: _batch(stops),
          onSplit: (ids) async {
            calls.add(ids);
            if (fail) throw const ApiException('Batch is locked.');
          },
        ),
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(TestKeys.adminBatchStopPick('c')));
      await _tap(tester, find.byKey(TestKeys.adminBatchStopPick('a')));
      await _tap(tester, find.byKey(TestKeys.adminBatchSplitSubmit));

      expect(host.popped, isFalse);
      expect(find.text('Batch is locked.'), findsOneWidget);
      expect(
        _buttonLabel(tester, TestKeys.adminBatchSplitSubmit),
        'Move 2 stops to new batch',
      );
      // No second confirmation dialog: the button is the confirmation.
      expect(find.byType(Dialog), findsNothing);

      fail = false;
      await _tap(tester, find.byKey(TestKeys.adminBatchSplitSubmit));
      expect(host.popped, isTrue);
      // Sent in route order, not in the order the rows were tapped.
      expect(host.result, ['a', 'c']);
      expect(calls, [
        ['a', 'c'],
        ['a', 'c'],
      ]);
    });

    testWidgets('leaving with a selection asks before discarding it', (
      tester,
    ) async {
      final host = _Host();
      await host.pump(
        tester,
        BatchSplitScreen(batch: _batch(stops), onSplit: (_) async {}),
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(TestKeys.adminBatchStopPick('a')));

      await _tap(tester, find.byKey(TestKeys.adminBatchSplitClose));
      expect(find.text('Discard selection?'), findsOneWidget);
      await _tap(tester, find.text('Keep editing'));
      expect(find.byType(BatchSplitScreen), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Discard selection?'), findsOneWidget);
      await _tap(tester, find.text('Discard'));
      expect(find.byType(BatchSplitScreen), findsNothing);
      expect(host.result, isNull);
    });
  });
}
