import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:renier_express/config/app_theme.dart';
import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/screens/rider/delivery_execution_screen.dart';
import 'package:renier_express/screens/rider/delivery_pod_screen.dart';
import 'package:renier_express/screens/rider/pickup_proof_screen.dart';
import 'package:renier_express/screens/rider/rider_delivery_history_screen.dart';
import 'package:renier_express/screens/rider/rider_earnings_screen.dart';
import 'package:renier_express/screens/rider/rider_home_screen.dart';
import 'package:renier_express/screens/rider/rider_profile_screen.dart';
import 'package:renier_express/screens/rider/rider_route_screen.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';
import 'package:renier_express/widgets/app_ui.dart';

import 'support/form_test_fonts.dart';
import 'support/semantics_assertions.dart';

RouteStop _stop(
  int index, {
  String type = 'DELIVERY',
  String status = 'assigned',
  bool completed = false,
  String batch = 'batch-1',
}) => RouteStop(
  stopId: 'stop-$index',
  orderId: 'order-$index',
  sequence: index,
  type: type,
  contactName: 'Maria Santos $index',
  contactNumber: '09171234567',
  address: '24 Rizal Street, Malolos',
  status: status,
  orderStatus: status,
  referenceCode: 'RE-00$index',
  batchId: batch,
  batchCode: batch,
  scheduledDate: '2026-11-01',
  batchDate: '2026-11-01',
  isCompleted: completed,
  latitude: 0,
  longitude: 0,
);

class _Repository extends BackendRepository {
  _Repository() : super(ApiClient());
  List<RouteStop> stops = [_stop(1), _stop(2)];
  bool fail = false;
  bool failRoute = false;
  // Fail one of the two profile-screen loads on its own, to prove a failure in
  // either future keeps the rider able to sign out.
  bool failProfile = false;
  bool failHistory = false;
  int profileCalls = 0;
  bool bothContacts = false;
  bool sameOrderHistory = false;
  bool emptyHistory = false;
  bool emptyEarnings = false;
  bool insertion = false;
  bool available = true;
  String status = 'out_for_delivery';

  void _check() {
    if (fail) throw StateError('Fixture unavailable');
  }

  @override
  Future<List<RouteStop>> riderTodayRoute(
    String accessToken, {
    bool forceRefresh = false,
  }) async {
    _check();
    if (failRoute) throw StateError('Route unavailable');
    return stops;
  }

  @override
  Future<BookingDetail> bookingDetail(
    String accessToken,
    String bookingId, {
    bool forceRefresh = false,
  }) async {
    _check();
    return BookingDetail(
      id: bookingId,
      referenceCode: 'RE-001',
      recipientName: 'Maria Santos',
      recipientContact: '09171234567',
      pickupContactName: 'Juan Cruz',
      pickupContactNumber: bothContacts ? '09181234567' : null,
      pickupAddress: 'Makati City',
      pickupLatitude: 0,
      pickupLongitude: 0,
      dropoffAddress: 'Malolos',
      dropoffLatitude: 0,
      dropoffLongitude: 0,
      pickupDate: '2026-11-01',
      deliveryDate: '2026-11-01',
      status: status,
      itemDescription: 'Box of books',
      history: const [],
      paymentOnDelivery: true,
      totalCollectionAmount: 2600,
      paymentStatus: 'paid',
    );
  }

  @override
  Future<void> updateOrderStatus(
    String accessToken,
    String orderId, {
    required String toStatus,
    String? remarks,
  }) async {
    status = toStatus;
  }

  @override
  Future<RiderDeliveryHistory> riderDeliveries(
    String accessToken, {
    bool forceRefresh = false,
  }) async {
    _check();
    if (failHistory) throw StateError('History unavailable');
    return RiderDeliveryHistory(
      total: emptyHistory ? 0 : 2,
      completed: emptyHistory ? 0 : 2,
      failed: 0,
      deliveries: emptyHistory
          ? []
          : [
              for (var i = 1; i <= 2; i++)
                RiderDeliveryItem(
                  orderId: sameOrderHistory ? 'order-1' : 'order-$i',
                  stopId: 'stop-$i',
                  referenceCode: 'RE-00$i',
                  stopType: sameOrderHistory && i == 1 ? 'pickup' : 'delivery',
                  batchId: 'batch-$i',
                  batchCode: 'batch-$i',
                  batchDate: '2026-11-01',
                  pickupAddress: 'Makati City',
                  dropoffAddress: 'Malolos',
                  recipientName: 'Maria Santos $i',
                  status: 'delivered',
                  isCompleted: true,
                  completedAt: '2026-11-01T08:00:00Z',
                  earningsPhp: 50,
                ),
            ],
    );
  }

  @override
  Future<RiderEarningsSummary> riderEarnings(
    String accessToken, {
    bool forceRefresh = false,
  }) async {
    _check();
    return RiderEarningsSummary(
      totalCompleted: 2,
      totalEarningsPhp: 100,
      todayCompleted: 1,
      todayEarningsPhp: 50,
      history: emptyEarnings
          ? []
          : const [
              RiderEarningsDay(
                date: '2026-11-01',
                completed: 1,
                earningsPhp: 50,
              ),
              RiderEarningsDay(
                date: '2026-10-31',
                completed: 1,
                earningsPhp: 50,
              ),
            ],
    );
  }

  @override
  Future<RiderProfileSummary> riderProfile(
    String accessToken, {
    bool forceRefresh = false,
  }) async {
    profileCalls++;
    _check();
    if (failProfile) throw StateError('Profile unavailable');
    return RiderProfileSummary(
      id: 'rider-1',
      profileId: 'user-1',
      coverageZone: const ['makati', 'north_metro', 'bulacan', 'south_metro'],
      isAvailable: available,
      vehiclePlate: 'ABC 1234',
      ratingAverage: 4.8,
      ratingCount: 2,
    );
  }

  @override
  Future<void> acceptIntradayInsertion(
    String accessToken, {
    required String batchId,
    required String orderId,
  }) async {
    insertion = false;
  }

  @override
  Future<AccountProfile> me(String accessToken) async => const AccountProfile(
    id: 'user-1',
    fullName: 'Dino Rider',
    email: 'rider@example.com',
    contactNumber: '09171234567',
  );

  @override
  Future<void> setRiderAvailability(
    String accessToken,
    bool isAvailable,
  ) async {
    available = isAvailable;
  }

  @override
  Future<BusinessSettings> businessSettings(
    String accessToken, {
    bool forceRefresh = false,
  }) async => const BusinessSettings(
    deliveryFeePhp: 100,
    riderCommissionPhp: 50,
    cutoffTime: '17:00',
    dailyCapacity: 150,
  );

  @override
  Future<List<NotificationItem>> notifications(
    String accessToken, {
    bool forceRefresh = false,
    int? limit,
    int? offset,
  }) async => insertion
      ? [
          NotificationItem.fromJson({
            'id': 'notice-1',
            'title': 'New pickup',
            'body': 'Nearby pickup',
            'isRead': false,
            'data': {
              'type': 'intraday_insertion',
              'orderId': 'order-3',
              'batchId': 'batch-1',
              'pickupAddress': 'Makati City',
            },
          }),
        ]
      : [];
}

class _Session extends SessionNotifier {
  _Session(super.repo, super.ref) {
    state = const SessionUser(
      id: 'user-1',
      email: 'rider@example.com',
      fullName: 'Dino Rider',
      role: UserRole.rider,
      registrationStatus: RegistrationStatus.approved,
      isActive: true,
      accessToken: 'fake-token',
      contactNumber: '09171234567',
      emailVerifiedAt: '2026-10-01T00:00:00Z',
    );
  }
}

// A valid local JPEG avoids camera channels and network image requests.
class _Camera extends ImagePickerPlatform {
  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async => XFile.fromData(
    base64Decode(
      '/9j/4AAQSkZJRgABAQAASABIAAD/4QBMRXhpZgAATU0AKgAAAAgAAYdpAAQAAAABAAAAGgAAAAAAA6ABAAMAAAABAAEAAKACAAQAAAABAAAAAaADAAQAAAABAAAAAQAAAAD/7QA4UGhvdG9zaG9wIDMuMAA4QklNBAQAAAAAAAA4QklNBCUAAAAAABDUHYzZjwCyBOmACZjs+EJ+/8AAEQgAAQABAwEiAAIRAQMRAf/EAB8AAAEFAQEBAQEBAAAAAAAAAAABAgMEBQYHCAkKC//EALUQAAIBAwMCBAMFBQQEAAABfQECAwAEEQUSITFBBhNRYQcicRQygZGhCCNCscEVUtHwJDNicoIJChYXGBkaJSYnKCkqNDU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6g4SFhoeIiYqSk5SVlpeYmZqio6Slpqeoqaqys7S1tre4ubrCw8TFxsfIycrS09TV1tfY2drh4uPk5ebn6Onq8fLz9PX29/j5+v/EAB8BAAMBAQEBAQEBAQEAAAAAAAABAgMEBQYHCAkKC//EALURAAIBAgQEAwQHBQQEAAECdwABAgMRBAUhMQYSQVEHYXETIjKBCBRCkaGxwQkjM1LwFWJy0QoWJDThJfEXGBkaJicoKSo1Njc4OTpDREVGR0hJSlNUVVZXWFlaY2RlZmdoaWpzdHV2d3h5eoKDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uLj5OXm5+jp6vLz9PX29/j5+v/bAEMAAgICAgICAwICAwUDAwMFBgUFBQUGCAYGBgYGCAoICAgICAgKCgoKCgoKCgwMDAwMDA4ODg4ODw8PDw8PDw8PD//bAEMBAgICBAQEBwQEBxALCQsQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEP/dAAQAAf/aAAwDAQACEQMRAD8A/fyiiigD/9k=',
    ),
    name: 'proof.jpg',
  );
}

Future<void> _frames(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
  await tester.pump(const Duration(milliseconds: 350));
}

Future<void> _mount(
  WidgetTester tester,
  Widget screen,
  _Repository repo,
) async {
  // These screens put keyed controls in long Column children of a ListView.
  // A tall viewport keeps all built controls inside the real semantics clip.
  await pumpScreenForSemantics(
    tester,
    Scaffold(body: screen),
    height: 4000,
    settle: false,
    wrap: (app) => ProviderScope(
      overrides: [
        backendRepositoryProvider.overrideWithValue(repo),
        sessionProvider.overrideWith((ref) => _Session(repo, ref)),
      ],
      child: MaterialApp(
        home: (app as MaterialApp).home,
        theme: buildAppTheme(),
      ),
    ),
  );
  await _frames(tester);
  // Unmount while still inside testWidgets' fake async zone: home countdown,
  // live-refresh polling and POD GPS timers must all be cancelled by dispose.
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 5));
  });
}

void _verify(WidgetTester tester) {
  expectEveryRenderedKeyPublished(tester);
  expectNoDuplicateIdentifiers(tester);
}

Future<void> _tap(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.tap(find.byKey(key));
  await _frames(tester);
}

void _dialog(WidgetTester tester) {
  // The modal barrier hides page identifiers, so inspect only this dialog.
  final dialog = find.byType(AppConfirmationDialog);
  expect(dialog, findsOneWidget);
  for (final element
      in find
          .descendant(
            of: dialog,
            matching: find.byWidgetPredicate((w) => w.key is ValueKey<String>),
          )
          .evaluate()) {
    expectPublished(tester, element.widget.key!);
  }
  expectNoDuplicateIdentifiers(tester);
}

void _historySheet(WidgetTester tester) {
  final sheet = find.byType(BottomSheet);
  expect(sheet, findsOneWidget);
  final ids = publishedIdentifiers(tester);
  for (final element
      in find
          .descendant(
            of: sheet,
            matching: find.byWidgetPredicate(
              (w) =>
                  w.key is ValueKey<String> &&
                  (w.key! as ValueKey<String>).value.startsWith(
                    'rider.history.filter.',
                  ),
            ),
          )
          .evaluate()) {
    expect(ids, contains(TestKeys.identifierFor(element.widget.key!)));
  }
  expectNoDuplicateIdentifiers(tester);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(installFormTestFonts);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    // Exercise proof test controls but keep native Maps disabled. Map gestures,
    // fullscreen and external launching require a platform view/device.
    dotenv.loadFromString(envString: 'ENV=test\nGOOGLE_MAPS_API_KEY=maps-key');
    final previous = ImagePickerPlatform.instance;
    ImagePickerPlatform.instance = _Camera();
    addTearDown(() {
      ImagePickerPlatform.instance = previous;
      dotenv.clean();
    });
    const channel = MethodChannel('flutter.baseflow.com/geolocator');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'isLocationServiceEnabled') return false;
          throw StateError('Unexpected GPS call: ${call.method}');
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
  });

  testWidgets(
    'Rider home publishes a two-stop batch, continue and insertion actions',
    (tester) async {
      final repo = _Repository()
        ..stops = [_stop(1), _stop(2)]
        ..insertion = true;
      await _mount(tester, const RiderHomeScreen(), repo);
      _verify(tester);
      for (final key in [
        TestKeys.riderContinueDelivery,
        TestKeys.riderHomeActiveBatchOpen,
        TestKeys.riderHomeEarningsCard,
        TestKeys.riderBatchCard('batch-1'),
        TestKeys.riderHomeAccept,
        TestKeys.riderHomeDecline,
      ]) {
        expectPublished(tester, key);
      }
      await _tap(tester, TestKeys.riderHomeDecline);
      expect(find.byType(SimpleDialog), findsOneWidget);
      expectNoDuplicateIdentifiers(tester);
      await tester.binding.handlePopRoute();
      await _frames(tester);
      _verify(tester);
      await _tap(tester, TestKeys.riderHomeAccept);
      _verify(tester);
      expect(find.byKey(TestKeys.riderHomeAccept), findsNothing);
      // Route, batch and earnings actions require go_router; publication is
      // checked without navigating out of this bare MaterialApp.
    },
  );

  testWidgets('Rider home publishes no route today and load error', (
    tester,
  ) async {
    await _mount(tester, const RiderHomeScreen(), _Repository()..stops = []);
    _verify(tester);
    expectPublished(tester, TestKeys.riderHomeNoActiveBatch);
    expectPublished(tester, TestKeys.riderHomeNoBatches);
    await tester.pumpWidget(const SizedBox.shrink());
    await _mount(
      tester,
      const RiderHomeScreen(),
      _Repository()..failRoute = true,
    );
    _verify(tester);
    expectPublished(tester, TestKeys.riderHomeError);
  });

  testWidgets('Rider route publishes two stop rows and bulk hub confirmation', (
    tester,
  ) async {
    final repo = _Repository()
      ..stops = [
        _stop(1),
        _stop(2, type: 'PICKUP', status: 'picked_up', completed: true),
      ];
    await _mount(tester, const RiderRouteScreen(), repo);
    _verify(tester);
    for (final key in [
      TestKeys.riderStopItem('stop-1'),
      TestKeys.riderStopItem('stop-2'),
      TestKeys.riderRouteStopAction,
      TestKeys.riderRouteArrivedAtHub,
      TestKeys.riderRoutePreviewEmpty,
    ]) {
      expectPublished(tester, key);
    }
    await _tap(tester, TestKeys.riderRouteArrivedAtHub);
    _dialog(tester);
    await _tap(tester, const ValueKey('dialog.cancel'));
    _verify(tester);
    // Opening an individual stop requires the app router.
  });

  for (final state in ['empty', 'error', 'missing batch']) {
    testWidgets('Rider route publishes $state state', (tester) async {
      final repo = _Repository();
      if (state == 'empty') repo.stops = [];
      if (state == 'error') repo.fail = true;
      await _mount(
        tester,
        RiderRouteScreen(
          initialBatchId: state == 'missing batch' ? 'gone' : null,
        ),
        repo,
      );
      _verify(tester);
      expectPublished(tester, TestKeys.riderRouteBack);
      expectPublished(
        tester,
        state == 'empty'
            ? TestKeys.riderRouteNoRoute
            : state == 'error'
            ? TestKeys.riderRouteError
            : TestKeys.riderRouteBatchUnavailable,
      );
    });
  }

  testWidgets(
    'Delivery execution publishes delivery start, POD, failure and retry steps',
    (tester) async {
      final repo = _Repository()..status = 'assigned';
      await _mount(
        tester,
        DeliveryExecutionScreen(
          orderId: 'order-1',
          stopId: 'stop-1',
          routeStop: _stop(1),
        ),
        repo,
      );
      _verify(tester);
      expectPublished(tester, TestKeys.riderPrimaryAction);
      for (final key in [
        TestKeys.riderStopInfo('Pickup'),
        TestKeys.riderStopInfo('Delivery'),
        TestKeys.riderExecCall('delivery'),
        TestKeys.riderExecMessage('delivery'),
      ]) {
        expectPublished(tester, key);
      }
      await _tap(tester, TestKeys.riderPrimaryAction);
      _dialog(tester);
      await _tap(tester, const ValueKey('dialog.confirm'));
      expect(repo.status, 'out_for_delivery');
      _verify(tester);
      expectPublished(tester, TestKeys.riderPrimaryAction);
      expectPublished(tester, TestKeys.riderSecondaryAction);
      await _tap(tester, TestKeys.riderSecondaryAction);
      _dialog(tester);
      await _tap(tester, const ValueKey('dialog.confirm'));
      expect(repo.status, 'failed_attempt');
      _verify(tester);
      expectPublished(tester, TestKeys.riderPrimaryAction);
      await _tap(tester, TestKeys.riderPrimaryAction);
      _dialog(tester);
      await _tap(tester, const ValueKey('dialog.confirm'));
      expect(repo.status, 'rescheduled');
      _verify(tester);
      // Capture POD/POP navigation and call/SMS launch require the app router
      // or platform launcher; the controls are checked without invoking them.
    },
  );

  for (final status in [
    'assigned',
    'out_for_pickup',
    'picked_up',
    'arrived_at_hub',
    'delivered',
  ]) {
    testWidgets('Delivery execution publishes pickup $status step', (
      tester,
    ) async {
      await _mount(
        tester,
        DeliveryExecutionScreen(
          orderId: 'order-1',
          stopId: 'stop-1',
          routeStop: _stop(1, type: 'PICKUP', status: status),
        ),
        _Repository()..status = status,
      );
      _verify(tester);
      expectPublished(tester, TestKeys.riderExecBack);
      if (['assigned', 'out_for_pickup', 'picked_up'].contains(status)) {
        expectPublished(tester, TestKeys.riderPrimaryAction);
      }
    });
  }

  testWidgets('Delivery execution publishes load error', (tester) async {
    await _mount(
      tester,
      const DeliveryExecutionScreen(orderId: 'order-1', stopId: 'stop-1'),
      _Repository()..fail = true,
    );
    _verify(tester);
    expectPublished(tester, TestKeys.riderExecError);
    // Not-found branches require null from a non-nullable repository contract.
  });

  testWidgets(
    'Delivery POD publishes capture, signature, paid, shortfall and unpaid states',
    (tester) async {
      await _mount(
        tester,
        const DeliveryPodScreen(orderId: 'order-1', stopId: 'stop-1'),
        _Repository(),
      );
      _verify(tester);
      for (final key in [
        TestKeys.podSubmit,
        TestKeys.podCameraButton,
        TestKeys.podUseTestPhoto,
        TestKeys.podUseTestSignature,
      ]) {
        expectPublished(tester, key);
      }
      await _tap(tester, TestKeys.podCameraButton);
      _verify(tester);
      expectPublished(tester, TestKeys.riderPodRetake);
      await _tap(tester, TestKeys.riderPodRetake);
      _verify(tester);
      await _tap(tester, TestKeys.podUseTestSignature);
      _verify(tester);
      await _tap(tester, TestKeys.riderPodClearSignature);
      _verify(tester);
      await _tap(tester, TestKeys.podUseTestSignature);
      await tester.enterText(find.byKey(TestKeys.riderPodAmount), '2500');
      await _frames(tester);
      _verify(tester);
      expectPublished(tester, TestKeys.riderPodShortReason);
      await tester.enterText(
        find.byKey(TestKeys.riderPodShortReason),
        'Recipient short of cash',
      );
      await _frames(tester);
      _verify(tester);
      await _tap(tester, TestKeys.podPaymentStatus);
      // Dropdown entries have no TestKeys. The popup hides the page semantics.
      await tester.tap(find.text('Unpaid').last);
      await _frames(tester);
      _verify(tester);
      await _tap(tester, TestKeys.podPaymentStatus);
      await tester.tap(find.text('Paid').last);
      await _frames(tester);
      await tester.enterText(find.byKey(TestKeys.riderPodAmount), '2600');
      await _frames(tester);
      _verify(tester);
      expectPublished(tester, TestKeys.podSubmit);
      await _tap(tester, TestKeys.podSubmit);
      _dialog(tester);
      await _tap(tester, const ValueKey('dialog.cancel'));
      _verify(tester);
      // Upload/submission and exit navigation are covered by POD draft tests;
      // cancel the review dialog here to keep this guard on the form.
    },
  );

  testWidgets('Delivery POD publishes load error', (tester) async {
    await _mount(
      tester,
      const DeliveryPodScreen(orderId: 'order-1', stopId: 'stop-1'),
      _Repository()..fail = true,
    );
    _verify(tester);
    expectPublished(tester, TestKeys.riderPodError);
  });

  testWidgets(
    'Pickup proof publishes photo, remarks and submit review states',
    (tester) async {
      await _mount(
        tester,
        const PickupProofScreen(orderId: 'order-1', stopId: 'stop-1'),
        _Repository()..status = 'out_for_pickup',
      );
      _verify(tester);
      for (final key in [
        TestKeys.popCameraButton,
        TestKeys.popUseTestPhoto,
        TestKeys.popRemarks,
        TestKeys.popSubmit,
      ]) {
        expectPublished(tester, key);
      }
      await _tap(tester, TestKeys.popUseTestPhoto);
      _verify(tester);
      await tester.enterText(
        find.byKey(TestKeys.popRemarks),
        'Collected from sender',
      );
      await _frames(tester);
      await _tap(tester, TestKeys.popSubmit);
      _dialog(tester);
      await _tap(tester, const ValueKey('dialog.cancel'));
      _verify(tester);
      // Confirming uploads proof and pops a router-owned page; review is enough
      // to cover this screen's ids without navigating from a bare MaterialApp.
    },
  );

  testWidgets('Pickup proof publishes load error', (tester) async {
    await _mount(
      tester,
      const PickupProofScreen(orderId: 'order-1', stopId: 'stop-1'),
      _Repository()..fail = true,
    );
    _verify(tester);
    expectPublished(tester, TestKeys.riderPickupError);
  });

  // Each batch publishes its own View Batch identifier.
  testWidgets('Rider home two batches publish unique identifiers', (
    tester,
  ) async {
    await _mount(
      tester,
      const RiderHomeScreen(),
      _Repository()..stops = [_stop(1), _stop(2, batch: 'batch-2')],
    );
    _verify(tester);
    for (final batch in ['batch-1', 'batch-2']) {
      expectPublished(tester, TestKeys.riderHomeViewBatch(batch));
    }
  });

  // Pickup and delivery contacts publish distinct action identifiers.
  testWidgets('Delivery execution two contacts publish unique identifiers', (
    tester,
  ) async {
    await _mount(
      tester,
      const DeliveryExecutionScreen(orderId: 'order-1', stopId: 'stop-1'),
      _Repository()..bothContacts = true,
    );
    _verify(tester);
    for (final role in ['pickup', 'delivery']) {
      expectPublished(tester, TestKeys.riderExecCall(role));
      expectPublished(tester, TestKeys.riderExecMessage(role));
    }
  });

  // Each history filter chip publishes its own identifier.
  testWidgets('Rider history filter chips publish unique identifiers', (
    tester,
  ) async {
    await _mount(tester, const RiderDeliveryHistoryScreen(), _Repository());
    _verify(tester);
    for (final slot in ['batch', 'status', 'assignment']) {
      expectPublished(tester, TestKeys.riderHistoryFilterChip(slot));
    }
  });

  // Pickup and delivery stops publish distinct history identifiers.
  testWidgets(
    'Rider history pickup and delivery rows have distinct identifiers',
    (tester) async {
      await _mount(
        tester,
        const RiderDeliveryHistoryScreen(),
        _Repository()..sameOrderHistory = true,
      );
      final rowIds = publishedIdentifiers(
        tester,
      ).where((id) => id.startsWith('rider.history.card.')).toList();
      expect(rowIds, hasLength(2));
      expect(
        rowIds.toSet(),
        hasLength(2),
        reason: 'Each stop must have its own history identifier',
      );
    },
  );

  testWidgets('Rider history publishes two rows and filtered empty state', (
    tester,
  ) async {
    await _mount(tester, const RiderDeliveryHistoryScreen(), _Repository());
    _verify(tester);
    for (var i = 1; i <= 2; i++) {
      expectPublished(tester, TestKeys.riderHistoryCard('stop-$i'));
    }
    await tester.tap(find.byKey(TestKeys.riderHistoryFilterChip('status')));
    await _frames(tester);
    _historySheet(tester);
    for (final value in ['all', 'active', 'completed', 'failed']) {
      expectPublished(tester, TestKeys.riderHistoryFilter(value));
      expect(find.byKey(TestKeys.riderHistoryFilter(value)), findsOneWidget);
    }
    await tester.tap(find.byKey(TestKeys.riderHistoryFilter('active')));
    await _frames(tester);
    _verify(tester);
    expectPublished(tester, TestKeys.riderHistoryRangeEmpty);
    for (final chip in ['batch', 'assignment']) {
      await tester.tap(find.byKey(TestKeys.riderHistoryFilterChip(chip)));
      await _frames(tester);
      _historySheet(tester);
      await tester.tap(
        find.byKey(
          TestKeys.riderHistoryFilter(
            chip == 'batch' ? 'batch-1|2026-11-01' : 'pickup',
          ),
        ),
      );
      await _frames(tester);
      _verify(tester);
      expectPublished(tester, TestKeys.riderHistoryRangeEmpty);
    }
    for (final chip in ['batch', 'status', 'assignment']) {
      await tester.tap(find.byKey(TestKeys.riderHistoryFilterChip(chip)));
      await _frames(tester);
      _historySheet(tester);
      await tester.tap(find.byKey(TestKeys.riderHistoryFilter('all')));
      await _frames(tester);
      _verify(tester);
    }
    for (var i = 1; i <= 2; i++) {
      expectPublished(tester, TestKeys.riderHistoryCard('stop-$i'));
    }
    // Row navigation requires go_router.
  });

  // riderHistoryEmpty needs null from a non-nullable repository Future.
  for (final state in ['empty', 'error']) {
    testWidgets('Rider history publishes $state state', (tester) async {
      await _mount(
        tester,
        const RiderDeliveryHistoryScreen(),
        _Repository()
          ..emptyHistory = true
          ..fail = state == 'error',
      );
      _verify(tester);
      expectPublished(
        tester,
        state == 'error'
            ? TestKeys.riderHistoryError
            : TestKeys.riderHistoryRangeEmpty,
      );
    });
  }

  // Each filter option publishes its own identifier.
  testWidgets('Rider history filter options publish unique identifiers', (
    tester,
  ) async {
    await _mount(tester, const RiderDeliveryHistoryScreen(), _Repository());
    await tester.tap(find.text('All statuses'));
    await _frames(tester);
    expectNoDuplicateIdentifiers(tester);
  });

  testWidgets('Rider earnings publishes two daily rows and back action', (
    tester,
  ) async {
    await _mount(tester, const RiderEarningsScreen(), _Repository());
    _verify(tester);
    expectPublished(tester, TestKeys.riderEarningsBack);
    expect(find.text('1 deliveries'), findsNWidgets(2));
  });

  testWidgets('Rider earnings publishes empty history and load error', (
    tester,
  ) async {
    await _mount(
      tester,
      const RiderEarningsScreen(),
      _Repository()..emptyEarnings = true,
    );
    _verify(tester);
    expectPublished(tester, TestKeys.riderEarningsBack);
    await tester.pumpWidget(const SizedBox.shrink());
    await _mount(
      tester,
      const RiderEarningsScreen(),
      _Repository()..fail = true,
    );
    _verify(tester);
    expectPublished(tester, TestKeys.riderEarningsError);
    // riderEarningsEmpty requires a null summary from a non-nullable Future.
  });

  testWidgets(
    'Rider profile publishes availability, zones, ranges and sign-out review',
    (tester) async {
      final repo = _Repository();
      await _mount(tester, const RiderProfileScreen(), repo);
      _verify(tester);
      for (final key in [
        TestKeys.riderProfileEdit,
        TestKeys.riderProfileAvailabilityToggle,
        TestKeys.riderProfileChangeEmail,
        TestKeys.downloadMyData,
        TestKeys.riderProfileHelpFaqs,
        TestKeys.riderProfileHelp,
        TestKeys.riderProfileLogout,
      ]) {
        expectPublished(tester, key);
      }
      await _tap(tester, TestKeys.riderProfileAvailabilityToggle);
      expect(repo.available, isFalse);
      _verify(tester);
      await _tap(tester, TestKeys.riderProfileZonesExpand);
      _verify(tester);
      expectPublished(tester, TestKeys.riderProfileZonesCollapse);
      await _tap(tester, TestKeys.riderProfileZonesCollapse);
      _verify(tester);
      for (final range in ['daily', 'weekly', 'monthly', 'yearly', 'all']) {
        await _tap(tester, TestKeys.riderProfileRangeTab(range));
        _verify(tester);
        if (range != 'all') {
          expectPublished(tester, TestKeys.riderProfileCalendarPrev);
          expectPublished(tester, TestKeys.riderProfileCalendarNext);
          await _tap(tester, TestKeys.riderProfileCalendarPrev);
          _verify(tester);
          await _tap(tester, TestKeys.riderProfileCalendarNext);
          _verify(tester);
        }
      }
      await _tap(tester, TestKeys.riderProfileLogout);
      _dialog(tester);
      await _tap(tester, const ValueKey('dialog.cancel'));
      _verify(tester);
      // Account editing, help and confirmed logout leave this screen and need
      // the app router/session persistence; their controls are published above.
    },
  );

  // Only the availability switch publishes the toggle identifier.
  testWidgets('Rider profile availability publishes one unique identifier', (
    tester,
  ) async {
    await _mount(tester, const RiderProfileScreen(), _Repository());
    _verify(tester);
    expectPublished(tester, TestKeys.riderProfileAvailabilityToggle);
  });

  testWidgets('Rider profile publishes load error', (tester) async {
    await _mount(
      tester,
      const RiderProfileScreen(),
      _Repository()..fail = true,
    );
    _verify(tester);
    expectPublished(tester, TestKeys.riderProfileError);
  });

  // A rider can always sign out: a failed load must not take Sign Out with it,
  // or a rider on a shared phone or broken connection is stuck signed in.
  testWidgets('Rider profile load error still offers Sign Out', (tester) async {
    await _mount(
      tester,
      const RiderProfileScreen(),
      _Repository()..fail = true,
    );
    _verify(tester);
    expectPublished(tester, TestKeys.riderProfileError);
    expectPublished(tester, TestKeys.riderProfileLogout);
    await _tap(tester, TestKeys.riderProfileLogout);
    _dialog(tester);
    await _tap(tester, const ValueKey('dialog.cancel'));
    _verify(tester);
  });

  testWidgets('Rider profile load error offers a retry that reloads', (
    tester,
  ) async {
    final repo = _Repository()..failProfile = true;
    await _mount(tester, const RiderProfileScreen(), repo);
    _verify(tester);
    expectPublished(tester, TestKeys.riderProfileRetry);
    // A retry that fails again lands back on the error card, still offering
    // retry and Sign Out, rather than throwing out of the button.
    var callsBefore = repo.profileCalls;
    await _tap(tester, TestKeys.riderProfileRetry);
    _verify(tester);
    expect(repo.profileCalls, greaterThan(callsBefore));
    expectPublished(tester, TestKeys.riderProfileRetry);
    expectPublished(tester, TestKeys.riderProfileLogout);
    callsBefore = repo.profileCalls;
    repo.failProfile = false;
    await _tap(tester, TestKeys.riderProfileRetry);
    _verify(tester);
    expect(repo.profileCalls, greaterThan(callsBefore));
    expect(find.byKey(TestKeys.riderProfileError), findsNothing);
    expect(find.byKey(TestKeys.riderProfileRetry), findsNothing);
    expectPublished(tester, TestKeys.riderProfileAvailabilityToggle);
    expectPublished(tester, TestKeys.riderProfileLogout);
  });

  testWidgets('history failure alone still shows Sign Out', (tester) async {
    await _mount(
      tester,
      const RiderProfileScreen(),
      _Repository()..failHistory = true,
    );
    _verify(tester);
    expectPublished(tester, TestKeys.riderProfileError);
    expectPublished(tester, TestKeys.riderProfileLogout);
  });
}
