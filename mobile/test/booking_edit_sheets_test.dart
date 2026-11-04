import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/screens/member/booking_contacts_sheet.dart';
import 'package:renier_express/screens/member/booking_detail_screen.dart';
import 'package:renier_express/screens/member/booking_reschedule_sheet.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';
import 'package:renier_express/utils/philippine_time.dart';
import 'package:renier_express/utils/simulated_clock.dart';

import 'support/semantics_assertions.dart';

String _day(int offset) =>
    philippineDateKey(addPhilippineDays(philippineToday(), offset));

Map<String, dynamic> _booking({
  bool pickupLocked = false,
  bool deliveryLocked = false,
  bool missingEditability = false,
}) => {
  'id': 'booking-1',
  'referenceCode': 'RE-EDIT-1',
  'recipientName': 'Dina Recipient',
  'recipientContact': '09170000002',
  'pickupAddress': 'Makati',
  'dropoffAddress': 'Bulacan',
  'preferredPickupDate': _day(2),
  'preferredDeliveryDate': _day(4),
  // An unfamiliar status must not override the server's unlocked legs.
  'currentStatus': 'in_transit',
  'pickupStop': {'contactName': 'Pia Sender', 'contactNumber': '09170000001'},
  'deliveryStop': {
    'contactName': 'Dina Recipient',
    'contactNumber': '09170000002',
  },
  if (!missingEditability)
    'editability': {
      'pickup': {
        'locked': pickupLocked,
        'reason': pickupLocked ? 'completed' : null,
      },
      'delivery': {
        'locked': deliveryLocked,
        'reason': deliveryLocked ? 'batched' : null,
      },
    },
};

class _Api extends ApiClient {
  _Api(this.detail);

  Map<String, dynamic> detail;
  Map<String, dynamic>? returnedDetail;
  final writes = <({String path, Map<String, dynamic> data})>[];

  @override
  Future<dynamic> get(
    String path, {
    String? accessToken,
    Map<String, dynamic>? queryParameters,
  }) async {
    if (path == '/settings') {
      return {
        'deliveryFeePhp': 100,
        'riderCommissionPhp': 50,
        'cutoffTime': '20:00',
        'dailyCapacity': 100,
        'earliestBookablePickupDate': _day(1),
      };
    }
    if (path == '/bookings/booking-1') return detail;
    throw StateError('Unexpected GET $path');
  }

  @override
  Future<dynamic> patch(
    String path, {
    String? accessToken,
    Object? data,
  }) async {
    writes.add((path: path, data: Map<String, dynamic>.from(data! as Map)));
    detail = returnedDetail ?? detail;
    return detail;
  }
}

class _Session extends SessionNotifier {
  _Session(BackendRepository repository, Ref ref) : super(repository, ref) {
    state = const SessionUser(
      id: 'member-1',
      email: 'member@example.test',
      fullName: 'Member Name',
      role: UserRole.member,
      registrationStatus: RegistrationStatus.approved,
      isActive: true,
      accessToken: 'token',
    );
  }
}

Future<BackendRepository> _mount(
  WidgetTester tester,
  _Api api, {
  Widget? sheet,
}) async {
  tester.view.physicalSize = const Size(1000, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final repository = BackendRepository(api);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        backendRepositoryProvider.overrideWithValue(repository),
        sessionProvider.overrideWith((ref) => _Session(repository, ref)),
      ],
      child: MaterialApp(
        home: sheet == null
            ? const BookingDetailScreen(bookingId: 'booking-1')
            : Scaffold(body: sheet),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return repository;
}

Future<void> _tap(WidgetTester tester, Key key) async {
  // enterText schedules the rebuild that enables Save; it does not pump it.
  await tester.pump();
  await tester.ensureVisible(find.byKey(key));
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

bool _readOnly(WidgetTester tester, Key key) => tester
    .widget<TextField>(
      find.descendant(of: find.byKey(key), matching: find.byType(TextField)),
    )
    .readOnly;

Future<void> _chooseDate(WidgetTester tester, Key key, String date) async {
  await _tap(tester, key);
  await tester.tap(find.byTooltip('Switch to input'));
  await tester.pumpAndSettle();
  final parts = date.split('-');
  await tester.enterText(
    find.byType(TextField),
    '${parts[1]}/${parts[2]}/${parts[0]}',
  );
  await tester.tap(find.text('OK'));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dotenv.loadFromString(
      envString: 'API_BASE_URL=https://renier-api-staging.up.railway.app',
    );
  });
  tearDown(SimulatedClock.reset);

  testWidgets('16: a pickup after the delivery cannot be submitted', (
    tester,
  ) async {
    final detail = BookingDetail.fromJson(_booking());
    final api = _Api(_booking());
    await _mount(
      tester,
      api,
      sheet: BookingRescheduleSheet(detail: detail, accessToken: 'token'),
    );

    await _chooseDate(tester, TestKeys.bookingReschedulePickup, _day(6));

    expect(
      find.text('Delivery must be on or after the pickup date.'),
      findsOneWidget,
    );
    expect(
      tester
          .widget<ElevatedButton>(find.byKey(TestKeys.bookingRescheduleSave))
          .onPressed,
      isNull,
    );
    expect(api.writes, isEmpty);
  });

  testWidgets('17: an older saved number does not block another field', (
    tester,
  ) async {
    final json = _booking();
    json['pickupStop'] = {
      'contactName': 'Pia Sender',
      'contactNumber': '+639170000001',
    };
    final api = _Api(json);
    await _mount(
      tester,
      api,
      sheet: BookingContactsSheet(
        detail: BookingDetail.fromJson(json),
        accessToken: 'token',
      ),
    );

    await tester.enterText(
      find.byKey(TestKeys.bookingContactName('delivery')),
      'Ana Reyes',
    );
    await tester.pump();
    await _tap(tester, TestKeys.bookingContactsSave);

    expect(api.writes.single.data, {'deliveryContactName': 'Ana Reyes'});
  });

  for (final locks in [
    (pickup: false, delivery: false),
    (pickup: true, delivery: false),
    (pickup: false, delivery: true),
    (pickup: true, delivery: true),
  ]) {
    testWidgets('15: server locks $locks control actions and both sheet rows', (
      tester,
    ) async {
      final api = _Api(
        _booking(pickupLocked: locks.pickup, deliveryLocked: locks.delivery),
      );
      await _mount(tester, api);
      final canEdit = !locks.pickup || !locks.delivery;
      expect(
        find.byKey(TestKeys.bookingDetailReschedule),
        canEdit ? findsOneWidget : findsNothing,
      );
      expect(
        find.byKey(TestKeys.bookingDetailContacts),
        canEdit ? findsOneWidget : findsNothing,
      );
      if (!canEdit) return;

      await _tap(tester, TestKeys.bookingDetailReschedule);
      expect(find.textContaining('Pickup:'), findsOneWidget);
      expect(find.textContaining('Delivery:'), findsOneWidget);
      expect(
        find.byKey(TestKeys.bookingReschedulePickup),
        locks.pickup ? findsNothing : findsOneWidget,
      );
      expect(
        find.byKey(TestKeys.bookingRescheduleDelivery),
        locks.delivery ? findsNothing : findsOneWidget,
      );
      if (locks.pickup) {
        expect(find.text('This pickup is already done.'), findsOneWidget);
      }
      if (locks.delivery) {
        expect(
          find.text(
            "A rider is already scheduled for this delivery, so it can't be changed.",
          ),
          findsOneWidget,
        );
      }
      expect(
        tester
            .widget<ElevatedButton>(find.byKey(TestKeys.bookingRescheduleSave))
            .onPressed,
        isNull,
      );
      for (final key in [
        TestKeys.bookingRescheduleClose,
        TestKeys.bookingRescheduleSave,
        if (!locks.pickup) TestKeys.bookingReschedulePickup,
        if (!locks.delivery) TestKeys.bookingRescheduleDelivery,
      ]) {
        expectPublished(tester, key);
      }
      expectNoDuplicateIdentifiers(tester);
      await _tap(tester, TestKeys.bookingRescheduleClose);

      await _tap(tester, TestKeys.bookingDetailContacts);
      for (final pickup in [true, false]) {
        final leg = pickup ? 'pickup' : 'delivery';
        final locked = pickup ? locks.pickup : locks.delivery;
        for (final key in [
          TestKeys.bookingContactName(leg),
          TestKeys.bookingContactNumber(leg),
        ]) {
          expect(_readOnly(tester, key), locked);
          expectPublished(tester, key);
        }
      }
      if (locks.pickup) {
        expect(find.text('This pickup is already done.'), findsOneWidget);
      }
      if (locks.delivery) {
        expect(
          find.text(
            "A rider is already scheduled for this delivery, so it can't be changed.",
          ),
          findsOneWidget,
        );
      }
      expectPublished(tester, TestKeys.bookingContactsClose);
      expectPublished(tester, TestKeys.bookingContactsSave);
      expectNoDuplicateIdentifiers(tester);
      expect(api.writes, isEmpty);
    });
  }

  testWidgets('18: missing editability offers neither action', (tester) async {
    final api = _Api(_booking(missingEditability: true));
    // A formerly reschedulable status still cannot grant permission.
    api.detail['currentStatus'] = 'confirmed';
    await _mount(tester, api);
    expect(find.byKey(TestKeys.bookingDetailReschedule), findsNothing);
    expect(find.byKey(TestKeys.bookingDetailContacts), findsNothing);
    expect(api.writes, isEmpty);
  });

  testWidgets('18: a missing leg stays locked while the other can change', (
    tester,
  ) async {
    final api = _Api(_booking());
    (api.detail['editability'] as Map<String, dynamic>).remove('pickup');
    await _mount(tester, api);
    await _tap(tester, TestKeys.bookingDetailReschedule);
    expect(find.byKey(TestKeys.bookingReschedulePickup), findsNothing);
    expect(find.byKey(TestKeys.bookingRescheduleDelivery), findsOneWidget);
  });

  for (final legs in [
    (pickup: true, delivery: false),
    (pickup: false, delivery: true),
    (pickup: true, delivery: true),
  ]) {
    testWidgets('16: saving changed dates $legs sends only changed legs', (
      tester,
    ) async {
      final api = _Api(_booking());
      await _mount(tester, api);
      await _tap(tester, TestKeys.bookingDetailReschedule);
      if (legs.pickup) {
        await _chooseDate(tester, TestKeys.bookingReschedulePickup, _day(3));
      }
      if (legs.delivery) {
        await _chooseDate(tester, TestKeys.bookingRescheduleDelivery, _day(5));
      }
      await _tap(tester, TestKeys.bookingRescheduleSave);
      expect(api.writes, hasLength(1));
      expect(api.writes.single.path, '/bookings/booking-1/reschedule');
      expect(api.writes.single.data, {
        if (legs.pickup) 'pickupDate': _day(3),
        if (legs.delivery) 'deliveryDate': _day(5),
      });
      expect(find.byType(BookingRescheduleSheet), findsNothing);
    });
  }

  testWidgets('16: unchanged dates cannot be submitted after a round trip', (
    tester,
  ) async {
    final api = _Api(_booking());
    await _mount(tester, api);
    await _tap(tester, TestKeys.bookingDetailReschedule);
    await _chooseDate(tester, TestKeys.bookingRescheduleDelivery, _day(5));
    await _chooseDate(tester, TestKeys.bookingRescheduleDelivery, _day(4));
    expect(
      tester
          .widget<ElevatedButton>(find.byKey(TestKeys.bookingRescheduleSave))
          .onPressed,
      isNull,
    );
    expect(api.writes, isEmpty);
  });

  testWidgets('16: reschedule reports the dates returned by the server', (
    tester,
  ) async {
    final api = _Api(_booking());
    final returned = _booking()
      ..['preferredPickupDate'] = _day(1)
      ..['preferredDeliveryDate'] = _day(6);
    api.returnedDetail = returned;
    await _mount(tester, api);
    await _tap(tester, TestKeys.bookingDetailReschedule);
    await _chooseDate(tester, TestKeys.bookingRescheduleDelivery, _day(5));
    await _tap(tester, TestKeys.bookingRescheduleSave);
    expect(
      find.text(
        'Pickup: ${formatPhilippineRaw(_day(1), 'MMM d')}. '
        'Delivery: ${formatPhilippineRaw(_day(6), 'MMM d')}.',
      ),
      findsOneWidget,
    );
  });

  testWidgets(
    '17: bad mobile number prevents saving; corrected field alone is sent',
    (tester) async {
      final api = _Api(_booking());
      await _mount(tester, api);
      await _tap(tester, TestKeys.bookingDetailContacts);
      await tester.enterText(
        find.byKey(TestKeys.bookingContactNumber('delivery')),
        '08170000002',
      );
      await _tap(tester, TestKeys.bookingContactsSave);
      expect(
        find.text('Must start with 09 and contain only numbers'),
        findsOneWidget,
      );
      expect(api.writes, isEmpty);
      await tester.enterText(
        find.byKey(TestKeys.bookingContactNumber('delivery')),
        '09179999999',
      );
      await _tap(tester, TestKeys.bookingContactsSave);
      expect(api.writes.single.path, '/bookings/booking-1/contacts');
      expect(api.writes.single.data, {'deliveryContactNumber': '09179999999'});
      expect(find.byType(BookingContactsSheet), findsNothing);
    },
  );

  testWidgets(
    '17: names use person validation and only edited fields are sent',
    (tester) async {
      final api = _Api(_booking());
      await _mount(tester, api);
      await _tap(tester, TestKeys.bookingDetailContacts);
      await tester.enterText(
        find.byKey(TestKeys.bookingContactName('pickup')),
        '123',
      );
      await _tap(tester, TestKeys.bookingContactsSave);
      expect(find.text('Name must contain at least 2 letters'), findsOneWidget);
      expect(api.writes, isEmpty);
      await tester.enterText(
        find.byKey(TestKeys.bookingContactName('pickup')),
        'New Sender',
      );
      await tester.enterText(
        find.byKey(TestKeys.bookingContactNumber('pickup')),
        '09178888888',
      );
      await tester.enterText(
        find.byKey(TestKeys.bookingContactName('delivery')),
        'New Recipient',
      );
      await _tap(tester, TestKeys.bookingContactsSave);
      expect(api.writes.single.data, {
        'pickupContactName': 'New Sender',
        'pickupContactNumber': '09178888888',
        'deliveryContactName': 'New Recipient',
      });
    },
  );

  testWidgets('17: a locked pickup is omitted from contact updates', (
    tester,
  ) async {
    final api = _Api(_booking(pickupLocked: true));
    // Missing historical data in a locked row must not block the unlocked leg.
    api.detail['pickupStop'] = <String, dynamic>{};
    await _mount(tester, api);
    await _tap(tester, TestKeys.bookingDetailContacts);
    await tester.enterText(
      find.byKey(TestKeys.bookingContactName('delivery')),
      'New Recipient',
    );
    await _tap(tester, TestKeys.bookingContactsSave);
    expect(api.writes.single.data, {'deliveryContactName': 'New Recipient'});
  });

  testWidgets('17: contact save displays the contact returned by the server', (
    tester,
  ) async {
    final api = _Api(_booking());
    api.returnedDetail = _booking()
      ..['recipientName'] = 'Server Recipient'
      ..['deliveryStop'] = {
        'contactName': 'Server Recipient',
        'contactNumber': '09170000002',
      };
    await _mount(tester, api);
    await _tap(tester, TestKeys.bookingDetailContacts);
    await tester.enterText(
      find.byKey(TestKeys.bookingContactName('delivery')),
      'Requested Recipient',
    );
    await _tap(tester, TestKeys.bookingContactsSave);
    expect(api.writes.single.data, {
      'deliveryContactName': 'Requested Recipient',
    });
    expect(find.text('Server Recipient'), findsWidgets);
    expect(find.text('Requested Recipient'), findsNothing);
  });

  for (final contacts in [false, true]) {
    testWidgets(
      '${contacts ? 17 : 16}: saving invalidates the cached booking detail',
      (tester) async {
        final api = _Api(_booking());
        api.returnedDetail = _booking()
          ..['recipientName'] = 'Refreshed Recipient';
        final repository = await _mount(tester, api);
        await _tap(
          tester,
          contacts
              ? TestKeys.bookingDetailContacts
              : TestKeys.bookingDetailReschedule,
        );
        if (contacts) {
          await tester.enterText(
            find.byKey(TestKeys.bookingContactName('delivery')),
            'New Recipient',
          );
        } else {
          await _chooseDate(
            tester,
            TestKeys.bookingRescheduleDelivery,
            _day(5),
          );
        }
        await _tap(
          tester,
          contacts
              ? TestKeys.bookingContactsSave
              : TestKeys.bookingRescheduleSave,
        );
        final refreshed = await repository.bookingDetail('token', 'booking-1');
        expect(refreshed.recipientName, 'Refreshed Recipient');
      },
    );
  }

  testWidgets('15: both locked sheets keep every leg read-only', (
    tester,
  ) async {
    final api = _Api(_booking(pickupLocked: true, deliveryLocked: true));
    final detail = BookingDetail.fromJson(api.detail);
    await _mount(
      tester,
      api,
      sheet: BookingRescheduleSheet(detail: detail, accessToken: 'token'),
    );
    expect(find.textContaining('Pickup:'), findsOneWidget);
    expect(find.textContaining('Delivery:'), findsOneWidget);
    expect(find.byKey(TestKeys.bookingReschedulePickup), findsNothing);
    expect(find.byKey(TestKeys.bookingRescheduleDelivery), findsNothing);
    await _mount(
      tester,
      api,
      sheet: BookingContactsSheet(detail: detail, accessToken: 'token'),
    );
    for (final leg in ['pickup', 'delivery']) {
      expect(_readOnly(tester, TestKeys.bookingContactName(leg)), isTrue);
      expect(_readOnly(tester, TestKeys.bookingContactNumber(leg)), isTrue);
    }
    expect(
      tester
          .widget<ElevatedButton>(find.byKey(TestKeys.bookingContactsSave))
          .onPressed,
      isNull,
    );
    expect(api.writes, isEmpty);
  });
}
