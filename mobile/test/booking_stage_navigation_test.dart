import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/providers/developer_mode_provider.dart';
import 'package:renier_express/screens/member/create_booking_screen.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';
import 'package:renier_express/utils/date_display.dart';
import 'package:renier_express/utils/philippine_time.dart';

import 'booking_test_support.dart';

class _Repository extends BackendRepository {
  _Repository() : super(ApiClient());
  CreateBookingInput? scheduled;
  CreateBookingInput? intraday;
  int scheduledAttempts = 0;
  int intradayAttempts = 0;
  bool failScheduled = false;
  bool failIntraday = false;
  final refreshRequests = <bool>[];

  @override
  Future<List<SavedAddress>> savedAddresses(
    String token, {
    required bool isSender,
    bool forceRefresh = false,
  }) async {
    refreshRequests.add(forceRefresh);
    return [
      SavedAddress(
        id: isSender ? 'sender-1' : 'recipient-1',
        label: isSender ? 'Home' : 'Office',
        personName: isSender ? 'Juan Dela Cruz' : 'Maria Santos',
        contactNumber: isSender ? '09171234567' : '09181234567',
        address: isSender
            ? '123 Valero Street, Makati'
            : '456 Ayala Avenue, Makati',
        lat: isSender ? 14.55 : 14.56,
        lng: isSender ? 121.02 : 121.03,
      ),
    ];
  }

  @override
  Future<BusinessSettings> businessSettings(
    String token, {
    bool forceRefresh = false,
  }) async => const BusinessSettings(
    deliveryFeePhp: 125,
    riderCommissionPhp: 50,
    cutoffTime: '20:00',
    dailyCapacity: 150,
  );

  BookingSummary _created(CreateBookingInput input) => BookingSummary(
    id: 'booking-1',
    referenceCode: 'RE-1',
    recipientName: input.recipientName,
    pickupDate: philippineDateKey(input.preferredPickupDate),
    deliveryDate: philippineDateKey(input.preferredDeliveryDate),
    status: 'confirmed',
  );

  @override
  Future<BookingSummary> createBooking(
    String token,
    CreateBookingInput input,
  ) async {
    scheduledAttempts++;
    scheduled = input;
    if (failScheduled) throw Exception('Creation failed');
    return _created(input);
  }

  @override
  Future<BookingSummary> createIntradayBooking(
    String token,
    CreateBookingInput input,
  ) async {
    intradayAttempts++;
    intraday = input;
    if (failIntraday) throw Exception('No nearby rider');
    return _created(input);
  }
}

class _Session extends SessionNotifier {
  _Session(super.repo, super.ref) {
    state = const SessionUser(
      id: 'member-1',
      fullName: 'Juan Dela Cruz',
      email: 'juan@example.test',
      contactNumber: '09171234567',
      role: UserRole.member,
      registrationStatus: RegistrationStatus.approved,
      isActive: true,
      accessToken: 'token',
    );
  }
}

Future<void> _pump(
  WidgetTester tester,
  _Repository repo, {
  Size size = const Size(600, 2400),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        backendRepositoryProvider.overrideWithValue(repo),
        effectiveDeveloperModeProvider.overrideWithValue(false),
        sessionProvider.overrideWith((ref) => _Session(repo, ref)),
      ],
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              child: const Text('Open booking'),
              onPressed: () => Navigator.of(context).push<bool>(
                MaterialPageRoute(builder: (_) => const CreateBookingScreen()),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open booking'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('grams review submits kilograms', (tester) async {
    final repo = _Repository();
    await _pump(tester, repo);
    await reachBookingParcel(tester);
    await fillBookingParcel(tester);
    final toggle = find.byKey(TestKeys.bookingItemWeightUnit);
    await tester.ensureVisible(toggle);
    await tester.tap(find.descendant(of: toggle, matching: find.text('g')));
    await tester.pumpAndSettle();
    await enterBooking(tester, TestKeys.bookingItemWeight, '0850');
    await tapBooking(tester, TestKeys.bookingNext);
    await tapBooking(tester, TestKeys.bookingNext);
    expect(find.text('Weight: 850 g'), findsOneWidget);
    await tapBooking(tester, TestKeys.bookingSubmit);
    expect(repo.scheduled!.toJson()['itemWeightKg'], 0.85);
  });

  testWidgets('Next validates only Addresses and scrolls to its first error', (
    tester,
  ) async {
    final repo = _Repository();
    await _pump(tester, repo, size: const Size(360, 740));
    await enterBooking(tester, TestKeys.bookingSenderName, '');
    await tapBooking(tester, TestKeys.bookingNext);
    expect(find.text('Step 1 of 4: Addresses'), findsOneWidget);
    expect(find.text('Sender name is required'), findsOneWidget);
    expect(find.text('Length is required.'), findsNothing);
    expect(find.text('Item description is required'), findsNothing);
    final fieldRect = tester.getRect(find.byKey(TestKeys.bookingSenderName));
    expect(fieldRect.top, greaterThan(0));
    expect(fieldRect.bottom, lessThan(740));
    expect(repo.scheduled, isNull);
    expect(repo.refreshRequests, [true, true]);
  });

  testWidgets('Back retains addresses, parcel values and flags', (
    tester,
  ) async {
    await _pump(tester, _Repository());
    await reachBookingParcel(tester);
    await fillBookingParcel(tester);
    await tapBooking(tester, TestKeys.bookingFragileToggle);
    await tapBooking(tester, TestKeys.bookingBack);
    expect(find.text('Step 1 of 4: Addresses'), findsOneWidget);
    expect(
      tester
          .widget<TextFormField>(find.byKey(TestKeys.bookingRecipientName))
          .controller
          ?.text,
      'Maria Santos',
    );
    await tapBooking(tester, TestKeys.bookingNext);
    expect(
      tester
          .widget<TextFormField>(find.byKey(TestKeys.bookingItemLength))
          .controller
          ?.text,
      '30',
    );
    expect(
      tester
          .widget<FilterChip>(find.byKey(TestKeys.bookingFragileToggle))
          .selected,
      isTrue,
    );
  });

  testWidgets(
    'review groups values and every Edit saves directly back to review',
    (tester) async {
      await _pump(tester, _Repository());
      await reachBookingReview(tester);
      expect(find.text('Sender: Juan Dela Cruz'), findsOneWidget);
      expect(find.text('Recipient: Maria Santos'), findsOneWidget);
      expect(find.text('Size: 30 x 20 x 15 cm'), findsOneWidget);
      expect(find.text('Weight: 1.5 kg'), findsOneWidget);
      expect(find.text('Flat delivery fee: PHP 125.00'), findsOneWidget);
      for (final (editKey, step) in [
        (TestKeys.bookingReviewEditAddresses, 'Step 1 of 4: Addresses'),
        (TestKeys.bookingReviewEditParcel, 'Step 2 of 4: Parcel'),
        (TestKeys.bookingReviewEditSchedule, 'Step 3 of 4: Schedule'),
      ]) {
        await tapBooking(tester, editKey);
        expect(find.text(step), findsOneWidget);
        expect(find.text('Save and review'), findsOneWidget);
        if (editKey == TestKeys.bookingReviewEditParcel) {
          await enterBooking(tester, TestKeys.bookingItemWeight, '');
          await tapBooking(tester, TestKeys.bookingNext);
          expect(find.text('Weight is required.'), findsOneWidget);
          await enterBooking(tester, TestKeys.bookingItemWeight, '2');
        }
        await tapBooking(tester, TestKeys.bookingNext);
        expect(find.text('Step 4 of 4: Review'), findsOneWidget);
      }
      expect(find.text('Weight: 2 kg'), findsOneWidget);
      expect(find.byKey(TestKeys.bookingSubmit), findsOneWidget);
    },
  );

  testWidgets('system back moves through stages before leaving Addresses', (
    tester,
  ) async {
    await _pump(tester, _Repository());
    await reachBookingReview(tester);
    for (final title in [
      'Step 3 of 4: Schedule',
      'Step 2 of 4: Parcel',
      'Step 1 of 4: Addresses',
    ]) {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text(title), findsOneWidget);
    }
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Open booking'), findsOneWidget);
    expect(find.byType(CreateBookingScreen), findsNothing);
  });

  testWidgets(
    'scheduled submit keeps the payload, fee calculation and success navigation',
    (tester) async {
      final repo = _Repository();
      await _pump(tester, repo);
      await reachBookingParcel(tester);
      await fillBookingParcel(tester);
      await tapBooking(tester, TestKeys.bookingCodToggle);
      await enterBooking(tester, TestKeys.bookingCodAmount, '250');
      await enterBooking(
        tester,
        TestKeys.bookingHandlingNotes,
        'Lift from underneath',
      );
      await tapBooking(tester, TestKeys.bookingUprightToggle);
      await tapBooking(tester, TestKeys.bookingNext);
      await tapBooking(tester, TestKeys.bookingNext);
      expect(find.text('Recipient total due: PHP 375.00'), findsOneWidget);
      await tapBooking(tester, TestKeys.bookingSubmit);
      final input = repo.scheduled!;
      expect(input.toJson(), {
        'pickupAddress': '123 Valero Street, Makati',
        'pickupLat': 14.55,
        'pickupLng': 121.02,
        'dropoffAddress': '456 Ayala Avenue, Makati',
        'dropoffLat': 14.56,
        'dropoffLng': 121.03,
        'recipientName': 'Maria Santos',
        'recipientContact': '09181234567',
        'preferredPickupDate': input.preferredPickupDate.toIso8601String(),
        'preferredDeliveryDate': input.preferredDeliveryDate.toIso8601String(),
        'itemDescription': 'Boxed cars',
        'itemLengthCm': 30.0,
        'itemWidthCm': 20.0,
        'itemHeightCm': 15.0,
        'itemWeightKg': 1.5,
        'keepUpright': true,
        'isFragile': false,
        'isPerishable': false,
        'handlingNotes': 'Lift from underneath',
        'paymentOnDelivery': true,
        'codAmount': 250.0,
        'timeWindowPreference': 'morning',
      });
      expect(repo.intraday, isNull);
      expect(find.byType(CreateBookingScreen), findsNothing);
      expect(find.text('Booking created successfully.'), findsOneWidget);
    },
  );

  testWidgets(
    'same-day submit uses the intraday path and keeps the delivery date',
    (tester) async {
      final repo = _Repository();
      await _pump(tester, repo);
      await tapBooking(tester, TestKeys.bookingIntradayToggle);
      await reachBookingReview(tester);
      await tapBooking(tester, TestKeys.bookingSubmit);
      expect(repo.scheduled, isNull);
      final input = repo.intraday!;
      expect(
        input.toIntradayJson()['preferredDeliveryDate'],
        input.preferredDeliveryDate.toIso8601String(),
      );
      expect(input.toIntradayJson()['itemWeightKg'], 1.5);
      expect(find.byType(CreateBookingScreen), findsNothing);
      expect(
        find.text('Same-day pickup request sent to a nearby rider.'),
        findsOneWidget,
      );
    },
  );

  testWidgets('failed submission retains review data and permits retry', (
    tester,
  ) async {
    final repo = _Repository()..failScheduled = true;
    await _pump(tester, repo);
    await reachBookingReview(tester);
    await tapBooking(tester, TestKeys.bookingSubmit);
    expect(find.text('Step 4 of 4: Review'), findsOneWidget);
    expect(find.text('Size: 30 x 20 x 15 cm'), findsOneWidget);
    expect(
      tester
          .widget<ElevatedButton>(find.byKey(TestKeys.bookingSubmit))
          .onPressed,
      isNotNull,
    );
    expect(repo.scheduledAttempts, 1);
    // Retry while the error snackbar is still visible: it must not cover the
    // persistent action or require waiting for its timeout.
    expect(find.byType(SnackBar), findsOneWidget);
    expect(
      tester.getBottomLeft(find.byType(SnackBar)).dy,
      lessThanOrEqualTo(
        tester.getTopLeft(find.byKey(TestKeys.bookingSubmit)).dy,
      ),
    );
    repo.failScheduled = false;
    await tapBooking(tester, TestKeys.bookingSubmit);
    expect(repo.scheduledAttempts, 2);
    expect(find.byType(CreateBookingScreen), findsNothing);
    expect(find.text('Booking created successfully.'), findsOneWidget);
  });

  testWidgets(
    'same-day refusal switches review to scheduled pickup without discarding fields',
    (tester) async {
      final repo = _Repository()..failIntraday = true;
      await _pump(tester, repo);
      await tapBooking(tester, TestKeys.bookingIntradayToggle);
      await reachBookingReview(tester);
      await tapBooking(tester, TestKeys.bookingSubmit);
      expect(find.text('Pickup: Scheduled'), findsOneWidget);
      expect(find.text('Size: 30 x 20 x 15 cm'), findsOneWidget);
      await tapBooking(tester, TestKeys.bookingReviewEditSchedule);
      final earliest = addPhilippineDays(philippineToday(), 1);
      expect(find.text(formatShortDate(earliest)), findsAtLeastNWidgets(1));
      expect(find.byType(SnackBar), findsOneWidget);
      await tapBooking(tester, TestKeys.bookingNext);
      expect(find.text('Step 4 of 4: Review'), findsOneWidget);
      await tapBooking(tester, TestKeys.bookingSubmit);
      expect(repo.intradayAttempts, 1);
      expect(repo.scheduledAttempts, 1);
      expect(repo.scheduled!.itemDescription, repo.intraday!.itemDescription);
      expect(repo.scheduled!.toJson()['itemLengthCm'], 30);
      expect(find.byType(CreateBookingScreen), findsNothing);
    },
  );
}
