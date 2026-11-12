import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/screens/admin/booking_archive_card.dart';
import 'package:renier_express/screens/member/booking_detail_screen.dart';
import 'package:renier_express/utils/api_exception.dart';

import 'support/booking_archive_fakes.dart';

const _detailScreen = BookingDetailScreen(bookingId: 'booking-1');
const _withArchive =
    "The recipient's details were removed from this booking and sealed in an "
    'encrypted archive.';
const _withoutArchive =
    "The recipient's details were removed from this booking before the "
    'archive existed.';
const _tooShort = 'Enter a reason of at least 10 characters.';
const _validReason = 'Customer dispute about delivery';

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _openDialog(WidgetTester tester) async {
  await _tap(tester, find.byKey(TestKeys.bookingArchiveUnlock));
  expect(find.byType(AlertDialog), findsOneWidget);
}

Future<void> _submitReason(WidgetTester tester, String reason) async {
  await tester.enterText(find.byKey(TestKeys.bookingArchiveReason), reason);
  await tester.pump();
  await _tap(tester, find.byKey(TestKeys.bookingArchiveConfirm));
}

Future<void> _unlock(WidgetTester tester) async {
  await _openDialog(tester);
  await _submitReason(tester, _validReason);
}

void main() {
  setUp(() {
    dotenv.loadFromString(envString: 'API_BASE_URL=https://example.test');
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  test('BookingDetail parses the archive fields null-tolerantly', () {
    final legacy = BookingDetail.fromJson({'id': 'b'});
    expect(legacy.anonymizedAt, isNull);
    expect(legacy.hasArchive, isFalse);
    final admin = BookingDetail.fromJson({
      'id': 'b',
      'anonymizedAt': '2026-11-01T00:00:00.000Z',
      'hasArchive': true,
    });
    expect(admin.anonymizedAt, '2026-11-01T00:00:00.000Z');
    expect(admin.hasArchive, isTrue);
  });

  test('BookingArchive parses the unlock response', () {
    final archive = BookingArchive.fromJson({
      'orderId': 'b',
      'referenceCode': 'RE-1',
      'unlockedAt': '2026-11-12T00:00:00.000Z',
      'order': {'recipientName': 'Liza', 'handlingNotes': null},
      'stops': [
        {'stopId': 's', 'stopType': 'pickup', 'address': 'A'},
      ],
      'statusHistory': [
        {'id': 'h', 'toStatus': 'delivered', 'remarks': 'ok'},
      ],
      'proofOfDelivery': {'remarks': 'pod', 'latitude': null},
      'proofOfPickup': null,
      'archivedAt': {'order': '2026-11-01T00:00:00.000Z'},
    });
    expect(archive.order?.recipientName, 'Liza');
    expect(archive.order?.handlingNotes, isNull);
    expect(archive.stops.single.address, 'A');
    expect(archive.statusHistory.single.remarks, 'ok');
    expect(archive.proofOfDelivery?.remarks, 'pod');
    expect(archive.proofOfPickup, isNull);
    final empty = BookingArchive.fromJson({'order': null});
    expect(empty.order, isNull);
    expect(empty.stops, isEmpty);
    expect(empty.statusHistory, isEmpty);
    final entry = BookingArchiveUnlock.fromJson({
      'id': 'u',
      'adminId': 'a',
      'adminName': 'Ana',
      'reason': 'r',
      'outcome': 'failed',
      'createdAt': '2026-11-12T00:00:00.000Z',
    });
    expect(entry.failed, isTrue);
    expect(entry.adminName, 'Ana');
  });

  testWidgets('member session never sees the archive card', (tester) async {
    final repo = ArchiveRepository();
    await mountArchive(tester, repo, _detailScreen, role: UserRole.member);
    expect(find.text('Archived details'), findsNothing);
    expect(find.byType(BookingArchiveCard), findsNothing);
    expect(repo.historyCalls, 0);
  });

  testWidgets('admin does not see the card on a booking still intact', (
    tester,
  ) async {
    final repo = ArchiveRepository(detail: archivedBooking(anonymizedAt: null));
    await mountArchive(tester, repo, _detailScreen);
    expect(find.text('Archived details'), findsNothing);
    expect(find.byType(BookingArchiveCard), findsNothing);
    expect(repo.historyCalls, 0);
  });

  testWidgets('anonymized before the archive existed shows no button', (
    tester,
  ) async {
    final repo = ArchiveRepository(detail: archivedBooking(hasArchive: false));
    await mountArchive(tester, repo, _detailScreen);
    expect(find.text('Archived details'), findsOneWidget);
    expect(find.text(_withoutArchive), findsOneWidget);
    expect(find.text(_withArchive), findsNothing);
    expect(find.byKey(TestKeys.bookingArchiveUnlock), findsNothing);
    expect(find.text('Unlock archived details'), findsNothing);
    expect(find.text('Unlock history'), findsNothing);
    expect(repo.historyCalls, 0);
  });

  testWidgets('archived booking shows the button and the history', (
    tester,
  ) async {
    final repo = ArchiveRepository()
      ..history = [
        unlockEntry(),
        unlockEntry(
          id: 'u0',
          adminName: 'Ben Admin',
          reason: 'Police request for records',
          outcome: 'failed',
          createdAt: '2026-11-10T01:00:00.000Z',
        ),
      ];
    await mountArchive(tester, repo, _detailScreen);
    expect(find.text('Archived details'), findsOneWidget);
    expect(find.text(_withArchive), findsOneWidget);
    expect(find.text('Unlock archived details'), findsOneWidget);
    expect(find.text('Unlock history'), findsOneWidget);
    expect(find.text('Ana Admin - Nov 12, 2026 10:00 AM'), findsOneWidget);
    expect(find.text('Customer dispute about delivery'), findsOneWidget);
    expect(find.text('Ben Admin - Nov 10, 2026 9:00 AM'), findsOneWidget);
    expect(find.text('Police request for records'), findsOneWidget);
    expect(find.text('Failed'), findsOneWidget);
    expect(repo.historyCalls, 1);
  });

  testWidgets('dialog shows the contract copy and Cancel sends nothing', (
    tester,
  ) async {
    final repo = ArchiveRepository();
    await mountArchive(tester, repo, _detailScreen);
    await _openDialog(tester);
    final dialog = find.byType(AlertDialog);
    expect(
      find.descendant(
        of: dialog,
        matching: find.text('Unlock archived details'),
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'Your name and reason are recorded and visible to other admins.',
      ),
      findsOneWidget,
    );
    expect(find.text('Reason'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    expect(find.text('Unlock'), findsOneWidget);
    await _tap(tester, find.byKey(TestKeys.bookingArchiveCancel));
    expect(find.byType(AlertDialog), findsNothing);
    expect(repo.unlockReasons, isEmpty);
  });

  testWidgets('reason is validated on the trimmed text before sending', (
    tester,
  ) async {
    final repo = ArchiveRepository();
    await mountArchive(tester, repo, _detailScreen);
    await _openDialog(tester);

    await _tap(tester, find.byKey(TestKeys.bookingArchiveConfirm));
    expect(find.text(_tooShort), findsOneWidget);

    // Nine characters padded with spaces is still too short.
    await _submitReason(tester, '   123456789   ');
    expect(find.text(_tooShort), findsOneWidget);
    expect(repo.unlockReasons, isEmpty);
    expect(find.byType(AlertDialog), findsOneWidget);

    // The field stops at 500 characters, so nothing longer is ever sent.
    final field = tester.widget<TextField>(
      find.descendant(
        of: find.byKey(TestKeys.bookingArchiveReason),
        matching: find.byType(TextField),
      ),
    );
    expect(field.maxLength, 500);

    await _submitReason(tester, '  1234567890  ');
    expect(repo.unlockReasons, ['1234567890']);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('a successful unlock shows the decrypted fields and history', (
    tester,
  ) async {
    final repo = ArchiveRepository();
    await mountArchive(tester, repo, _detailScreen);
    expect(find.text('Ana Admin - Nov 12, 2026 10:00 AM'), findsNothing);

    final gate = Completer<void>();
    repo.unlockGate = gate.future;
    await _openDialog(tester);
    await tester.enterText(
      find.byKey(TestKeys.bookingArchiveReason),
      _validReason,
    );
    await tester.tap(find.byKey(TestKeys.bookingArchiveConfirm));
    await tester.pump();
    // Loading: a spinner replaces the label and both actions are disabled.
    expect(
      find.descendant(
        of: find.byKey(TestKeys.bookingArchiveConfirm),
        matching: find.byType(CircularProgressIndicator),
      ),
      findsOneWidget,
    );
    expect(
      tester
          .widget<FilledButton>(find.byKey(TestKeys.bookingArchiveConfirm))
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<TextButton>(find.byKey(TestKeys.bookingArchiveCancel))
          .onPressed,
      isNull,
    );
    gate.complete();
    await tester.pumpAndSettle();

    expect(find.byType(AlertDialog), findsNothing);
    expect(repo.unlockReasons, [_validReason]);
    for (final heading in [
      'Recipient',
      'Contact number',
      'Pickup address',
      'Drop-off address',
      'Item',
      'Handling notes',
      'Cancellation reason',
      'Stops',
      'Status notes',
      'Delivery proof notes',
      'Pickup proof notes',
    ]) {
      expect(
        find.descendant(
          of: find.byType(BookingArchiveCard),
          matching: find.text(heading),
        ),
        findsOneWidget,
        reason: heading,
      );
    }
    final card = find.byType(BookingArchiveCard);
    Finder inCard(String text) =>
        find.descendant(of: card, matching: find.text(text));
    expect(inCard('Liza Real'), findsNWidgets(2));
    expect(inCard('09171112222'), findsOneWidget);
    expect(inCard('12 Real Pickup St, Makati'), findsNWidgets(2));
    expect(inCard('34 Real Dropoff Rd, Marilao'), findsOneWidget);
    expect(inCard('Real diecast cars'), findsOneWidget);
    // Handling notes, cancellation reason and pickup proof notes are empty.
    expect(inCard('None'), findsNWidgets(3));
    expect(inCard('Pickup'), findsOneWidget);
    expect(inCard('Sender Real'), findsOneWidget);
    expect(inCard('09173334444'), findsOneWidget);
    expect(inCard('Delivery'), findsOneWidget);
    expect(inCard('Left with guard'), findsOneWidget);
    // Only status entries that carry a note are listed.
    expect(inCard('Delivered - Jan 3, 2026 1:30 PM'), findsOneWidget);
    expect(inCard('Received by Liza at the gate'), findsOneWidget);
    expect(inCard('Confirmed - Jan 2, 2026 9:00 AM'), findsNothing);
    expect(inCard('Signed by Liza'), findsOneWidget);
    expect(find.byKey(TestKeys.bookingArchiveUnlock), findsNothing);
    expect(find.byKey(TestKeys.bookingArchiveHide), findsOneWidget);

    // History is reloaded after the unlock and shows it.
    expect(repo.historyCalls, 2);
    expect(find.text('Ana Admin - Nov 12, 2026 10:00 AM'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Hide clears the decrypted data', (tester) async {
    final repo = ArchiveRepository();
    await mountArchive(tester, repo, _detailScreen);
    await _unlock(tester);
    expect(find.text('Liza Real'), findsNWidgets(2));

    await _tap(tester, find.byKey(TestKeys.bookingArchiveHide));
    for (final text in [
      'Liza Real',
      '09171112222',
      '34 Real Dropoff Rd, Marilao',
      'Real diecast cars',
      'Received by Liza at the gate',
      'Signed by Liza',
      'Drop-off address',
    ]) {
      expect(find.text(text), findsNothing, reason: text);
    }
    expect(find.byKey(TestKeys.bookingArchiveHide), findsNothing);
    expect(find.byKey(TestKeys.bookingArchiveUnlock), findsOneWidget);
  });

  for (final entry in {
    404: notFoundError,
    503: keyMissingError,
    500: decryptError,
  }.entries) {
    testWidgets('${entry.key} is shown in the dialog, which stays usable', (
      tester,
    ) async {
      final repo = ArchiveRepository()..unlockErrors.add(entry.value);
      await mountArchive(tester, repo, _detailScreen);
      await _unlock(tester);

      expect(find.byType(AlertDialog), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(entry.value.userMessage),
        ),
        findsOneWidget,
      );
      expect(find.text('Liza Real'), findsNothing);
      // The failed attempt is recorded, so history refreshes behind it.
      expect(repo.historyCalls, 2);

      // The dialog is still live: a retry succeeds and closes it.
      await _tap(tester, find.byKey(TestKeys.bookingArchiveConfirm));
      expect(find.byType(AlertDialog), findsNothing);
      expect(repo.unlockReasons, [_validReason, _validReason]);
      expect(find.text('Liza Real'), findsNWidgets(2));
      expect(find.text('Failed'), findsOneWidget);
    });
  }

  testWidgets('history load failure is shown inline with a retry', (
    tester,
  ) async {
    final repo = _FailingHistoryRepository();
    await mountArchive(tester, repo, _detailScreen);
    expect(
      find.text('Something went wrong on our side. Please try again.'),
      findsOneWidget,
    );
    repo.fail = false;
    repo.history = [unlockEntry()];
    await _tap(tester, find.byKey(TestKeys.bookingArchiveHistoryRetry));
    expect(find.text('Ana Admin - Nov 12, 2026 10:00 AM'), findsOneWidget);
    expect(find.byKey(TestKeys.bookingArchiveHistoryRetry), findsNothing);
  });

  testWidgets('holds at 320dp wide and text scale 2', (tester) async {
    final repo = ArchiveRepository()..history = [unlockEntry()];
    await mountArchive(
      tester,
      repo,
      const Scaffold(
        body: SingleChildScrollView(
          padding: EdgeInsets.all(16),
          child: BookingArchiveCard(bookingId: 'booking-1', hasArchive: true),
        ),
      ),
      width: 320,
      height: 640,
      textScale: 2,
    );
    expect(tester.takeException(), isNull);

    final unlock = find.byKey(TestKeys.bookingArchiveUnlock);
    await tester.ensureVisible(unlock);
    await tester.pumpAndSettle();
    expect(unlock.hitTestable(), findsOneWidget);
    await tester.tap(unlock);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // Fail once so the dialog also lays out its inline error.
    repo.unlockErrors.add(keyMissingError);
    await tester.enterText(
      find.byKey(TestKeys.bookingArchiveReason),
      _validReason,
    );
    for (final key in [
      TestKeys.bookingArchiveReason,
      TestKeys.bookingArchiveCancel,
      TestKeys.bookingArchiveConfirm,
    ]) {
      await tester.ensureVisible(find.byKey(key));
      await tester.pumpAndSettle();
      expect(find.byKey(key).hitTestable(), findsOneWidget);
    }
    await tester.tap(find.byKey(TestKeys.bookingArchiveConfirm));
    await tester.pumpAndSettle();
    expect(find.text(keyMissingError.userMessage), findsOneWidget);
    expect(tester.takeException(), isNull);

    final confirm = find.byKey(TestKeys.bookingArchiveConfirm);
    await tester.ensureVisible(confirm);
    await tester.pumpAndSettle();
    expect(confirm.hitTestable(), findsOneWidget);
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(tester.takeException(), isNull);

    final hide = find.byKey(TestKeys.bookingArchiveHide);
    await tester.ensureVisible(hide);
    await tester.pumpAndSettle();
    expect(hide.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('full detail screen with the card holds at 320dp and 2x', (
    tester,
  ) async {
    final repo = ArchiveRepository();
    await mountArchive(
      tester,
      repo,
      _detailScreen,
      width: 320,
      height: 640,
      textScale: 2,
    );
    final unlock = find.byKey(TestKeys.bookingArchiveUnlock);
    await tester.ensureVisible(unlock);
    await tester.pumpAndSettle();
    expect(unlock.hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _FailingHistoryRepository extends ArchiveRepository {
  bool fail = true;

  @override
  Future<List<BookingArchiveUnlock>> bookingArchiveUnlocks(
    String accessToken,
    String bookingId,
  ) async {
    if (fail) {
      historyCalls++;
      throw const ApiException(
        'Something went wrong on our side. Please try again.',
        statusCode: 500,
      );
    }
    return super.bookingArchiveUnlocks(accessToken, bookingId);
  }
}
