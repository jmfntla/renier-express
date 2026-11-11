import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/screens/admin/booking_archive_card.dart';
import 'package:renier_express/screens/member/booking_detail_screen.dart';

import 'support/booking_archive_fakes.dart';
import 'support/semantics_assertions.dart';

const _detailScreen = BookingDetailScreen(bookingId: 'booking-1');

Future<void> _tap(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

void _expectClean(WidgetTester tester) {
  expectNoDuplicateIdentifiers(tester);
  expectEveryRenderedKeyPublished(tester);
  expect(tester.takeException(), isNull);
}

void main() {
  setUp(() {
    dotenv.loadFromString(envString: 'API_BASE_URL=https://example.test');
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets('archive card, dialog and unlocked view publish their ids', (
    tester,
  ) async {
    final repo = ArchiveRepository();
    await mountArchive(tester, repo, _detailScreen);
    expect(find.byType(BookingArchiveCard), findsOneWidget);
    _expectClean(tester);
    expectPublished(tester, TestKeys.bookingArchiveCard);
    expectPublished(tester, TestKeys.bookingArchiveUnlock);

    await _tap(tester, TestKeys.bookingArchiveUnlock);
    // The modal barrier hides the page beneath from the semantics tree, so
    // only the dialog's own ids are checked while it is open.
    expectNoDuplicateIdentifiers(tester);
    expect(tester.takeException(), isNull);
    expectPublished(tester, TestKeys.bookingArchiveReason);
    expectPublished(tester, TestKeys.bookingArchiveCancel);
    expectPublished(tester, TestKeys.bookingArchiveConfirm);

    await tester.enterText(
      find.byKey(TestKeys.bookingArchiveReason),
      'Customer dispute about delivery',
    );
    await _tap(tester, TestKeys.bookingArchiveConfirm);
    _expectClean(tester);
    expectPublished(tester, TestKeys.bookingArchiveHide);

    await _tap(tester, TestKeys.bookingArchiveHide);
    _expectClean(tester);
    expectPublished(tester, TestKeys.bookingArchiveUnlock);
  });

  testWidgets('history failure publishes the retry id', (tester) async {
    final repo = _HistoryFails();
    await mountArchive(tester, repo, _detailScreen);
    _expectClean(tester);
    expectPublished(tester, TestKeys.bookingArchiveHistoryRetry);
  });

  testWidgets('member detail publishes no archive ids', (tester) async {
    await mountArchive(
      tester,
      ArchiveRepository(),
      _detailScreen,
      role: UserRole.member,
    );
    _expectClean(tester);
    final ids = publishedIdentifiers(tester);
    expect(ids.where((id) => id.startsWith('booking.detail.archive')), isEmpty);
  });
}

class _HistoryFails extends ArchiveRepository {
  @override
  Future<List<BookingArchiveUnlock>> bookingArchiveUnlocks(
    String accessToken,
    String bookingId,
  ) async {
    throw StateError('Could not load.');
  }
}
