import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/screens/member/booking_contacts_sheet.dart';
import 'package:renier_express/screens/member/booking_reschedule_sheet.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';

import 'support/semantics_assertions.dart';

class _OfflineApi extends ApiClient {
  @override
  Future<dynamic> get(
    String path, {
    String? accessToken,
    Map<String, dynamic>? queryParameters,
  }) async => throw StateError('offline');
}

BookingDetail _detail() => BookingDetail.fromJson({
  'id': 'booking-1',
  'preferredPickupDate': '2030-01-10',
  'preferredDeliveryDate': '2030-01-12',
  'editability': {
    'pickup': {'locked': false, 'reason': null},
    'delivery': {'locked': false, 'reason': null},
  },
});

Future<void> _mount(WidgetTester tester, Widget sheet) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        backendRepositoryProvider.overrideWithValue(
          BackendRepository(_OfflineApi()),
        ),
      ],
      child: MaterialApp(home: Scaffold(body: sheet)),
    ),
  );
  await tester.pump();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dotenv.loadFromString(envString: 'API_BASE_URL=https://example.test');
  });

  testWidgets('reschedule sheet publishes its ids', (tester) async {
    await _mount(
      tester,
      BookingRescheduleSheet(detail: _detail(), accessToken: 'token'),
    );
    expectPublished(tester, TestKeys.bookingReschedulePickup);
    expectPublished(tester, TestKeys.bookingRescheduleDelivery);
    expectPublished(tester, TestKeys.bookingRescheduleSave);
    expectPublished(tester, TestKeys.bookingRescheduleClose);
  });

  testWidgets('contacts sheet publishes its ids', (tester) async {
    await _mount(
      tester,
      BookingContactsSheet(detail: _detail(), accessToken: 'token'),
    );
    expectPublished(tester, TestKeys.bookingContactName('pickup'));
    expectPublished(tester, TestKeys.bookingContactNumber('delivery'));
    expectPublished(tester, TestKeys.bookingContactsSave);
    expectPublished(tester, TestKeys.bookingContactsClose);
  });
}
