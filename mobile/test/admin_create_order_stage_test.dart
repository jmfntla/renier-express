import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:renier_express/config/maps_config.dart';
import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/providers/developer_mode_provider.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/screens/admin/admin_create_order_screen.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';
import 'package:renier_express/utils/date_display.dart';
import 'package:renier_express/utils/philippine_time.dart';
import 'package:renier_express/utils/validators.dart';

class _Api extends ApiClient {
  final requests = <Map<String, dynamic>>[];
  bool fail = false;

  @override
  Future<dynamic> post(
    String path, {
    Object? data,
    String? accessToken,
    Duration? receiveTimeout,
  }) async {
    expect(path, '/admin/bookings');
    expect(accessToken, 'admin-token');
    final payload = Map<String, dynamic>.from(data! as Map);
    requests.add(payload);
    if (fail) throw Exception('Could not create order');
    return {
      'order': {
        'id': 'order-1',
        'referenceCode': 'RE-1',
        'recipientName': payload['recipientName'],
        'preferredPickupDate': payload['preferredPickupDate'],
        'preferredDeliveryDate': payload['preferredDeliveryDate'],
        'currentStatus': 'order_placed',
      },
    };
  }
}

class _Session extends SessionNotifier {
  _Session(super.repository, super.ref) {
    state = const SessionUser(
      id: 'admin-1',
      fullName: 'Admin User',
      email: 'admin@example.test',
      contactNumber: '09171234567',
      role: UserRole.admin,
      registrationStatus: RegistrationStatus.approved,
      isActive: true,
      accessToken: 'admin-token',
    );
  }
}

Future<GoRouter> _mount(WidgetTester tester, _Api api) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 850);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  final repository = BackendRepository(api);
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => Scaffold(
          body: TextButton(
            onPressed: () async {
              final result = await context.push<bool>('/new');
              if (context.mounted) {
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(SnackBar(content: Text('Returned: $result')));
              }
            },
            child: const Text('Open order'),
          ),
        ),
      ),
      GoRoute(path: '/new', builder: (_, _) => const AdminCreateOrderScreen()),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        backendRepositoryProvider.overrideWithValue(repository),
        effectiveDeveloperModeProvider.overrideWithValue(false),
        sessionProvider.overrideWith((ref) => _Session(repository, ref)),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.tap(find.text('Open order'));
  await tester.pumpAndSettle();
  return router;
}

Future<void> _tap(WidgetTester tester, Key key) async {
  final target = find.byKey(key);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _enter(WidgetTester tester, Key key, String text) async {
  final target = find.byKey(key);
  await tester.ensureVisible(target);
  await tester.enterText(target, text);
  await tester.pumpAndSettle();
}

String _value(WidgetTester tester, Key key) => tester
    .widget<EditableText>(
      find.descendant(of: find.byKey(key), matching: find.byType(EditableText)),
    )
    .controller
    .text;

Future<void> _addresses(WidgetTester tester) async {
  await _enter(tester, TestKeys.adminCreateOrderSenderName, 'Juan Dela Cruz');
  await _enter(tester, TestKeys.adminCreateOrderSenderContact, '09171234567');
  await _enter(
    tester,
    TestKeys.adminCreateOrderPickupAddress,
    '24 Rizal Street, Malolos, Bulacan',
  );
  await _enter(
    tester,
    TestKeys.adminCreateOrderDropoffAddress,
    '88 Katipunan Avenue, Quezon City',
  );
  await _enter(tester, TestKeys.adminCreateOrderRecipientName, 'Maria Santos');
  await _enter(
    tester,
    TestKeys.adminCreateOrderRecipientContact,
    '09181234567',
  );
}

Future<void> _parcel(WidgetTester tester) async {
  await _enter(tester, TestKeys.adminCreateOrderItemLength, '30');
  await _enter(tester, TestKeys.adminCreateOrderItemWidth, '20');
  await _enter(tester, TestKeys.adminCreateOrderItemHeight, '15');
  await _enter(tester, TestKeys.adminCreateOrderItemWeight, '1.5');
}

Future<void> _review(WidgetTester tester, {bool cod = false}) async {
  await _addresses(tester);
  await _tap(tester, TestKeys.adminCreateOrderNext);
  await _parcel(tester);
  if (cod) {
    await _tap(tester, TestKeys.adminCreateOrderPaymentOnDelivery);
    await _enter(tester, TestKeys.adminCreateOrderCodAmount, '2500.50');
  }
  await _tap(tester, TestKeys.adminCreateOrderNext);
  await _tap(tester, TestKeys.adminCreateOrderNext);
  expect(find.text('Step 4 of 4: Review'), findsOneWidget);
  expect(find.text('Create booking'), findsOneWidget);
}

void main() {
  setUp(() {
    dotenv.loadFromString(
      envString: 'API_BASE_URL=https://renier-api-staging.up.railway.app',
    );
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  testWidgets(
    'Addresses validates alone and retains manually entered customer',
    (tester) async {
      final api = _Api();
      await _mount(tester, api);
      for (final key in [
        TestKeys.adminCreateOrderStepIndicator,
        TestKeys.adminCreateOrderNext,
        TestKeys.adminCreateOrderHeaderBack,
        TestKeys.adminCreateOrderSenderName,
      ]) {
        expect(
          find.byWidgetPredicate(
            (widget) =>
                widget is Semantics &&
                widget.properties.identifier == TestKeys.identifierFor(key),
          ),
          findsOneWidget,
        );
      }
      expect(_value(tester, TestKeys.adminCreateOrderSenderName), 'Admin User');
      await _tap(tester, TestKeys.adminCreateOrderNext);
      expect(find.text('Step 1 of 4: Addresses'), findsOneWidget);
      expect(find.text('Create delivery booking'), findsOneWidget);
      expect(find.text('Length is required.'), findsNothing);
      expect(find.byKey(TestKeys.adminCreateOrderSubmit), findsNothing);
      expect(api.requests, isEmpty);
      await _addresses(tester);
      await _tap(tester, TestKeys.adminCreateOrderNext);
      expect(find.text('Step 2 of 4: Parcel'), findsOneWidget);
      await _tap(tester, TestKeys.adminCreateOrderBack);
      expect(
        _value(tester, TestKeys.adminCreateOrderSenderName),
        'Juan Dela Cruz',
      );
      expect(
        _value(tester, TestKeys.adminCreateOrderPickupAddress),
        '24 Rizal Street, Malolos, Bulacan',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('duplicate pickup and dropoff blocks Addresses', (tester) async {
    await _mount(tester, _Api());
    await _addresses(tester);
    await _enter(
      tester,
      TestKeys.adminCreateOrderDropoffAddress,
      '24 Rizal Street, Malolos, Bulacan',
    );
    await _tap(tester, TestKeys.adminCreateOrderNext);
    expect(find.text('Step 1 of 4: Addresses'), findsOneWidget);
    expect(find.text(sameAddressMessage), findsOneWidget);
    await _enter(
      tester,
      TestKeys.adminCreateOrderPickupAddress,
      '123 Valero Street, Makati',
    );
    expect(find.text(sameAddressMessage), findsNothing);
    await _tap(tester, TestKeys.adminCreateOrderNext);
    expect(find.text('Step 2 of 4: Parcel'), findsOneWidget);
  });

  testWidgets('Parcel requires all four measurements and enforces limits', (
    tester,
  ) async {
    await _mount(tester, _Api());
    await _addresses(tester);
    await _tap(tester, TestKeys.adminCreateOrderNext);
    await _tap(tester, TestKeys.adminCreateOrderNext);
    for (final label in ['Length', 'Width', 'Height', 'Weight']) {
      expect(find.text('$label is required.'), findsOneWidget);
    }
    await _enter(tester, TestKeys.adminCreateOrderItemLength, '101');
    await _enter(tester, TestKeys.adminCreateOrderItemWidth, '101');
    await _enter(tester, TestKeys.adminCreateOrderItemHeight, '101');
    await _enter(tester, TestKeys.adminCreateOrderItemWeight, '2.01');
    await _tap(tester, TestKeys.adminCreateOrderNext);
    expect(find.text('Step 2 of 4: Parcel'), findsOneWidget);
    expect(find.text('Each side can be at most 100 cm.'), findsNWidgets(3));
    expect(find.text('Weight can be at most 2 kg.'), findsOneWidget);
    await _enter(tester, TestKeys.adminCreateOrderItemLength, '100');
    await _enter(tester, TestKeys.adminCreateOrderItemWidth, '100');
    await _enter(tester, TestKeys.adminCreateOrderItemHeight, '100');
    await _enter(tester, TestKeys.adminCreateOrderItemWeight, '2');
    await _tap(tester, TestKeys.adminCreateOrderNext);
    expect(find.text('Step 3 of 4: Schedule'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Android and header Back return to previous stages with data', (
    tester,
  ) async {
    await _mount(tester, _Api());
    await _review(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Step 3 of 4: Schedule'), findsOneWidget);
    await _tap(tester, TestKeys.adminCreateOrderHeaderBack);
    expect(find.text('Step 2 of 4: Parcel'), findsOneWidget);
    expect(_value(tester, TestKeys.adminCreateOrderItemWeight), '1.5');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Step 1 of 4: Addresses'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Open order'), findsOneWidget);
  });

  testWidgets(
    'Review edits save directly back to review and show fees and values',
    (tester) async {
      await _mount(tester, _Api());
      await _review(tester, cod: true);
      for (final value in [
        'Sender: Juan Dela Cruz',
        'Recipient: Maria Santos',
        'Pickup: 24 Rizal Street, Malolos, Bulacan',
        'Dropoff: 88 Katipunan Avenue, Quezon City',
        'Size: 30 x 20 x 15 cm',
        'Weight: 1.5 kg',
        'Item amount: PHP 2500.50',
        'Flat delivery fee: PHP 100.00',
        'Recipient total due: PHP 2600.50',
        'Pickup: ${formatShortDate(philippineToday())}',
        'Delivery: ${formatShortDate(philippineToday())}',
        'Preferred time of day: Morning',
      ]) {
        expect(find.text(value), findsOneWidget);
      }
      await _tap(tester, TestKeys.adminCreateOrderReviewEditAddresses);
      expect(find.text('Save and review'), findsOneWidget);
      await _enter(
        tester,
        TestKeys.adminCreateOrderRecipientName,
        'Rosa Reyes',
      );
      await _tap(tester, TestKeys.adminCreateOrderNext);
      expect(find.text('Recipient: Rosa Reyes'), findsOneWidget);
      await _tap(tester, TestKeys.adminCreateOrderReviewEditParcel);
      await _enter(
        tester,
        TestKeys.adminCreateOrderItemDescription,
        'Boxed cars',
      );
      await _enter(tester, TestKeys.adminCreateOrderCodAmount, '');
      await _tap(tester, TestKeys.adminCreateOrderNext);
      expect(find.text('Step 2 of 4: Parcel'), findsOneWidget);
      expect(find.text('Enter the item amount to collect'), findsOneWidget);
      await _enter(tester, TestKeys.adminCreateOrderCodAmount, '50');
      await _tap(tester, TestKeys.adminCreateOrderNext);
      expect(find.text('Boxed cars'), findsOneWidget);
      expect(find.text('Recipient total due: PHP 150.00'), findsOneWidget);
      await _tap(tester, TestKeys.adminCreateOrderReviewEditSchedule);
      await _tap(
        tester,
        TestKeys.adminCreateOrderTimeWindowOption('afternoon'),
      );
      await _tap(tester, TestKeys.adminCreateOrderNext);
      expect(find.text('Preferred time of day: Afternoon'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('grams review submits kilograms', (tester) async {
    final api = _Api();
    await _mount(tester, api);
    await _addresses(tester);
    await _tap(tester, TestKeys.adminCreateOrderNext);
    await _parcel(tester);
    final toggle = find.byKey(TestKeys.adminCreateOrderItemWeightUnit);
    await tester.ensureVisible(toggle);
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: toggle, matching: find.text('g')));
    await tester.pumpAndSettle();
    expect(find.text('Weight (g) *'), findsOneWidget);
    await _enter(tester, TestKeys.adminCreateOrderItemWeight, '0850');
    await _tap(tester, TestKeys.adminCreateOrderNext);
    await _tap(tester, TestKeys.adminCreateOrderNext);
    expect(find.text('Weight: 850 g'), findsOneWidget);
    await _tap(tester, TestKeys.adminCreateOrderSubmit);
    expect(api.requests, hasLength(1));
    expect(api.requests.single['itemWeightKg'], 0.85);
  });

  testWidgets(
    'Review submits the admin API payload with parcel measurements and returns true',
    (tester) async {
      final api = _Api();
      await _mount(tester, api);
      final today = philippineToday();
      await _review(tester, cod: true);
      await _tap(tester, TestKeys.adminCreateOrderReviewEditParcel);
      await _enter(
        tester,
        TestKeys.adminCreateOrderItemDescription,
        'Boxed cars',
      );
      await _enter(tester, TestKeys.adminCreateOrderItemLength, '30.25');
      await _enter(tester, TestKeys.adminCreateOrderItemWidth, '20.50');
      await _enter(tester, TestKeys.adminCreateOrderItemHeight, '15.75');
      await _enter(tester, TestKeys.adminCreateOrderItemWeight, '1.23');
      await _tap(tester, TestKeys.adminCreateOrderNext);
      expect(api.requests, isEmpty);
      await _tap(tester, TestKeys.adminCreateOrderSubmit);
      expect(api.requests, hasLength(1));
      final payload = api.requests.single;
      for (final key in [
        'itemLengthCm',
        'itemWidthCm',
        'itemHeightCm',
        'itemWeightKg',
      ]) {
        expect(payload[key], isA<num>(), reason: key);
      }
      final pickupLat = payload.remove('pickupLat') as double;
      final pickupLng = payload.remove('pickupLng') as double;
      expect(
        (pickupLat - MapsConfig.fallbackPickup.latitude).abs(),
        lessThanOrEqualTo(0.0012),
      );
      expect(
        (pickupLng - MapsConfig.fallbackPickup.longitude).abs(),
        lessThanOrEqualTo(0.0012),
      );
      expect(payload, {
        'senderName': 'Juan Dela Cruz',
        'senderContact': '09171234567',
        'pickupAddress': '24 Rizal Street, Malolos, Bulacan',
        'dropoffAddress': '88 Katipunan Avenue, Quezon City',
        'dropoffLat': MapsConfig.fallbackDropoff.latitude,
        'dropoffLng': MapsConfig.fallbackDropoff.longitude,
        'recipientName': 'Maria Santos',
        'recipientContact': '09181234567',
        'preferredPickupDate': today.toIso8601String(),
        'preferredDeliveryDate': today.toIso8601String(),
        'itemDescription': 'Boxed cars',
        'itemLengthCm': 30.25,
        'itemWidthCm': 20.50,
        'itemHeightCm': 15.75,
        'itemWeightKg': 1.23,
        'paymentOnDelivery': true,
        'codAmount': 2500.50,
        'timeWindowPreference': 'morning',
      });
      expect(find.byType(AdminCreateOrderScreen), findsNothing);
      expect(find.text('Open order'), findsOneWidget);
      expect(
        find.text(
          'Booking created. Its stops will be batched with the others for its dates.',
        ),
        findsOneWidget,
      );
      // The preexisting success message is queued before the caller's result.
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(find.text('Returned: true'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'failure stays on Review and retry keeps default non-COD payload',
    (tester) async {
      final api = _Api()..fail = true;
      await _mount(tester, api);
      await _review(tester);
      await _tap(tester, TestKeys.adminCreateOrderSubmit);
      expect(find.text('Step 4 of 4: Review'), findsOneWidget);
      expect(find.text('Could not create order'), findsOneWidget);
      expect(api.requests.single['itemDescription'], 'Admin-created delivery');
      expect(api.requests.single['paymentOnDelivery'], isFalse);
      expect(api.requests.single.containsKey('codAmount'), isFalse);
      expect(api.requests.single['itemLengthCm'], 30.0);
      expect(api.requests.single['itemWidthCm'], 20.0);
      expect(api.requests.single['itemHeightCm'], 15.0);
      expect(api.requests.single['itemWeightKg'], 1.5);
      api.fail = false;
      await _tap(tester, TestKeys.adminCreateOrderSubmit);
      expect(api.requests, hasLength(2));
      expect(api.requests.last, api.requests.first);
      expect(find.byType(AdminCreateOrderScreen), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
