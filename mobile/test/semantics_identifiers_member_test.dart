import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/providers/developer_mode_provider.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/screens/member/address_picker_screen.dart';
import 'package:renier_express/screens/member/booking_detail_screen.dart';
import 'package:renier_express/screens/member/create_booking_screen.dart';
import 'package:renier_express/screens/member/member_home_screen.dart';
import 'package:renier_express/screens/member/member_orders_screen.dart';
import 'package:renier_express/screens/member/address_form_screen.dart';
import 'package:renier_express/screens/member/saved_addresses_screen.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';
import 'package:renier_express/utils/simulated_clock.dart';

import 'booking_test_support.dart';
import 'support/semantics_assertions.dart';

/// Runtime half of the automation-id guard for the member screens.
///
/// Each screen is rendered with a fake repository (no network) and walked
/// through its main states; after every transition the rendered tree is
/// checked: every onstage TestKeys key reached the semantics tree, and no
/// identifier appears twice. The Google Maps key is not configured under
/// test, so every map surface renders its fallback; the ids that only exist
/// on a live map are listed as not reached where they are skipped below.

// ── Fakes ───────────────────────────────────────────────────────────────────

class _Repository extends BackendRepository {
  _Repository() : super(ApiClient());

  List<BookingSummary> bookings = [];
  bool failBookings = false;
  int bookingsCalls = 0;

  BookingDetail? detail;
  DeliveryTracking? tracking;
  bool failDetail = false;

  final senders = <SavedAddress>[];
  final recipients = <SavedAddress>[];
  bool failSavedAddresses = false;
  final deletedAddressIds = <String>[];

  @override
  Future<ResultPage<BookingSummary>> memberBookings(
    String accessToken, {
    bool forceRefresh = false,
    int? limit,
    int? offset,
    String? search,
  }) async {
    bookingsCalls++;
    if (failBookings) throw Exception('Bookings unavailable');
    return ResultPage(
      items: bookings,
      total: bookings.length,
      limit: 20,
      offset: 0,
      hasMore: false,
    );
  }

  @override
  Future<List<NotificationItem>> notifications(
    String accessToken, {
    bool forceRefresh = false,
    int? limit,
    int? offset,
  }) async => [];

  @override
  Future<void> preloadMemberPrimaryData(String accessToken) async {}

  @override
  Future<BookingDetail> bookingDetail(
    String accessToken,
    String bookingId, {
    bool forceRefresh = false,
  }) async {
    if (failDetail) throw Exception('Booking unavailable');
    return detail!;
  }

  @override
  Future<DeliveryTracking?> bookingTracking(
    String accessToken,
    String bookingId,
  ) async => tracking;

  @override
  Future<void> cancelBooking(String accessToken, String bookingId) async {}

  @override
  Future<List<SavedAddress>> savedAddresses(
    String token, {
    required bool isSender,
    bool forceRefresh = false,
  }) async {
    if (failSavedAddresses) throw Exception('Addresses unavailable');
    return List.of(isSender ? senders : recipients);
  }

  @override
  Future<SavedAddress> createSavedAddress(
    String token, {
    required SavedAddress address,
    required bool isSender,
  }) async {
    (isSender ? senders : recipients).add(address);
    return address;
  }

  @override
  Future<SavedAddress> updateSavedAddress(
    String token, {
    required String id,
    required SavedAddress address,
    required bool isSender,
  }) async {
    final entries = isSender ? senders : recipients;
    entries[entries.indexWhere((entry) => entry.id == id)] = address;
    return address;
  }

  @override
  Future<void> deleteSavedAddress(String accessToken, String id) async {
    deletedAddressIds.add(id);
    senders.removeWhere((entry) => entry.id == id);
    recipients.removeWhere((entry) => entry.id == id);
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
      emailVerifiedAt: '2026-10-01T00:00:00Z',
    );
  }
}

Widget Function(Widget app) _scope(_Repository repo) =>
    (app) => ProviderScope(
      overrides: [
        backendRepositoryProvider.overrideWithValue(repo),
        effectiveDeveloperModeProvider.overrideWithValue(false),
        sessionProvider.overrideWith((ref) => _Session(repo, ref)),
      ],
      child: app,
    );

// ── Data ────────────────────────────────────────────────────────────────────

BookingSummary _summary(String id, String status) => BookingSummary(
  id: id,
  referenceCode: 'RE-$id',
  recipientName: 'Recipient $id',
  pickupDate: '2026-10-02',
  deliveryDate: '2026-10-03',
  status: status,
  pickupAddress: '123 Valero Street, Makati',
  dropoffAddress: '456 Ayala Avenue, Makati',
);

String _isoDate(int offsetDays) {
  final day = DateTime.now().add(Duration(days: offsetDays));
  return '${day.year.toString().padLeft(4, '0')}-'
      '${day.month.toString().padLeft(2, '0')}-'
      '${day.day.toString().padLeft(2, '0')}';
}

BookingDetail _detail({
  String status = 'confirmed',
  bool hasAssignedRider = false,
  PodSummary? pod,
  PickupProofSummary? pickupProof,
  bool canRate = false,
}) => BookingDetail(
  editability: status == 'confirmed'
      ? const BookingEditability(
          pickup: BookingLegEditability(locked: false),
          delivery: BookingLegEditability(locked: false),
        )
      : const BookingEditability(),
  id: 'booking-1',
  referenceCode: 'RE-2026-0042',
  recipientName: 'Liza Mendoza',
  recipientContact: '09170000001',
  pickupAddress: 'Salcedo Village, Makati',
  pickupLatitude: 14.5601,
  pickupLongitude: 121.0223,
  dropoffAddress: 'Marilao, Bulacan',
  dropoffLatitude: 14.7583,
  dropoffLongitude: 120.9481,
  pickupDate: _isoDate(1),
  deliveryDate: _isoDate(2),
  status: status,
  hasAssignedRider: hasAssignedRider,
  itemDescription: 'Diecast cars (x5)',
  history: const [],
  pod: pod,
  pickupProof: pickupProof,
  canRate: canRate,
  paymentOnDelivery: false,
  deliveryFeeAmount: 100,
  totalCollectionAmount: 100,
);

SavedAddress _address(String id, {required bool isSender}) => SavedAddress(
  id: id,
  label: isSender ? 'Shop $id' : 'Client $id',
  personName: isSender ? 'Sender $id' : 'Recipient $id',
  contactNumber: '0917000000${id.length}',
  address: '${id.length} Sample Street, Makati',
  lat: 14.55,
  lng: 121.02,
  remarks: isSender ? null : 'Gate $id',
);

void _seedAddresses(_Repository repo) {
  repo.senders.addAll([
    _address('s1', isSender: true),
    _address('s2', isSender: true),
  ]);
  repo.recipients.addAll([
    _address('r1', isSender: false),
    _address('r2', isSender: false),
  ]);
}

// ── Helpers ─────────────────────────────────────────────────────────────────

/// The full-screen guard: every rendered key is published, none twice.
void _expectClean(WidgetTester tester) {
  expectEveryRenderedKeyPublished(tester);
  expectNoDuplicateIdentifiers(tester);
}

/// Every TestKeys key under [scope] is published.
///
/// A modal route (dialog, bottom sheet) blocks the semantics of the page
/// beneath it, exactly as TalkBack and uiautomator see it, so while one is
/// open only the modal's own keys can be expected in the tree.
void _expectPublishedWithin(WidgetTester tester, Finder scope) {
  expect(scope, findsOneWidget);
  final published = publishedIdentifiers(tester).toSet();
  final missing = <String>{};
  final seen = <String>[];
  for (final element
      in find
          .descendant(of: scope, matching: find.byWidgetPredicate((w) => true))
          .evaluate()) {
    final key = element.widget.key;
    if (key is! ValueKey<String> || !isVocabularyId(key.value)) continue;
    seen.add(key.value);
    if (!published.contains(key.value)) missing.add(key.value);
  }
  expect(seen, isNotEmpty, reason: 'the modal should carry TestKeys ids');
  expect(missing, isEmpty, reason: 'modal ids never reached semantics');
  expectNoDuplicateIdentifiers(tester);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Taps without [WidgetTester.ensureVisible]. On the saved-addresses screen
/// ensureVisible also drives the TabBarView's PageView and lands on the other
/// tab, so these taps rely on a viewport tall enough to show every target.
Future<void> _tapInPlace(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  tearDown(SimulatedClock.reset);

  // ── Member home ───────────────────────────────────────────────────────────

  group('member home', () {
    Future<void> mountHome(WidgetTester tester, _Repository repo) =>
        pumpScreenForSemantics(
          tester,
          const Scaffold(body: MemberHomeScreen()),
          // Tall enough that the attention, ongoing and recent groups are
          // all laid out; the lazy list would not build rows below the fold.
          height: 2400,
          wrap: _scope(repo),
        );

    testWidgets('populated home publishes sections, rows and actions', (
      tester,
    ) async {
      final repo = _Repository()
        ..bookings = [
          _summary('attn-failed', 'failed_attempt'),
          _summary('attn-ofd', 'out_for_delivery'),
          _summary('ongoing-1', 'confirmed'),
          _summary('ongoing-2', 'in_transit'),
          _summary('recent-1', 'delivered'),
          _summary('recent-2', 'cancelled'),
        ];
      await mountHome(tester, repo);
      _expectClean(tester);
      for (final key in [
        TestKeys.memberHomeBookDelivery,
        TestKeys.memberHomeActiveSection,
        TestKeys.memberHomeRecentSection,
        TestKeys.memberHomeViewAllActive,
        TestKeys.memberHomeViewAllRecent,
      ]) {
        expectPublished(tester, key);
      }
      for (final id in [
        'attn-failed',
        'attn-ofd',
        'ongoing-1',
        'ongoing-2',
        'recent-1',
        'recent-2',
      ]) {
        expectPublished(tester, TestKeys.memberHomeOrderItem(id));
      }
      expectPublished(tester, TestKeys.memberHomeTrackOrder('attn-failed'));
      expectPublished(tester, TestKeys.memberHomeTrackOrder('ongoing-1'));
      expectPublished(tester, TestKeys.memberHomeTrackOrder('ongoing-2'));
    });

    testWidgets('first-run home publishes both empty states', (tester) async {
      await mountHome(tester, _Repository());
      _expectClean(tester);
      expectPublished(tester, TestKeys.memberHomeBookDelivery);
      expectPublished(tester, TestKeys.memberHomeEmptyActive);
      expectPublished(tester, TestKeys.memberHomeEmptyRecent);
    });

    testWidgets('failed load publishes the error state', (tester) async {
      await mountHome(tester, _Repository()..failBookings = true);
      _expectClean(tester);
      expectPublished(tester, TestKeys.memberHomeError);
    });
  });

  // ── Member orders ─────────────────────────────────────────────────────────

  group('member orders', () {
    Future<void> mountOrders(WidgetTester tester, _Repository repo) =>
        pumpScreenForSemantics(
          tester,
          const Scaffold(body: MemberOrdersScreen()),
          height: 2000,
          wrap: _scope(repo),
        );

    testWidgets('every filter and the search field publish their ids', (
      tester,
    ) async {
      final repo = _Repository()
        ..bookings = [
          _summary('o1', 'confirmed'),
          _summary('o2', 'out_for_delivery'),
          _summary('o3', 'delivered'),
          _summary('o4', 'delivered'),
          _summary('o5', 'cancelled'),
          _summary('o6', 'cancelled'),
        ];
      await mountOrders(tester, repo);
      _expectClean(tester);
      for (final key in [
        TestKeys.memberOrdersHeader,
        TestKeys.memberOrdersRefresh,
        TestKeys.memberOrdersFilterAll,
        TestKeys.memberOrdersFilterActive,
        TestKeys.memberOrdersFilterDelivered,
        TestKeys.memberOrdersFilterCancelled,
      ]) {
        expectPublished(tester, key);
      }
      for (final id in ['o1', 'o2', 'o3', 'o4', 'o5', 'o6']) {
        expectPublished(tester, TestKeys.memberOrderItem(id));
      }
      expectPublished(tester, TestKeys.memberOrderTrack('o1'));
      expectPublished(tester, TestKeys.memberOrderTrack('o2'));

      for (final (filter, visible) in [
        (TestKeys.memberOrdersFilterActive, ['o1', 'o2']),
        (TestKeys.memberOrdersFilterDelivered, ['o3', 'o4']),
        (TestKeys.memberOrdersFilterCancelled, ['o5', 'o6']),
        (TestKeys.memberOrdersFilterAll, ['o1', 'o6']),
      ]) {
        await _tap(tester, find.byKey(filter));
        _expectClean(tester);
        for (final id in visible) {
          expectPublished(tester, TestKeys.memberOrderItem(id));
        }
      }

      // The header's trailing control opens the search field.
      await _tap(tester, find.byKey(TestKeys.memberOrdersRefresh));
      _expectClean(tester);
      expectPublished(tester, TestKeys.memberOrdersSearch);

      await tester.enterText(find.byKey(TestKeys.memberOrdersSearch), 'RE-o3');
      await tester.pumpAndSettle();
      _expectClean(tester);
      expectPublished(tester, TestKeys.memberOrdersSearchClear);
      expectPublished(tester, TestKeys.memberOrderItem('o3'));

      await tester.enterText(
        find.byKey(TestKeys.memberOrdersSearch),
        'no such order',
      );
      await tester.pumpAndSettle();
      _expectClean(tester);
      expectPublished(tester, TestKeys.memberOrdersEmpty);

      await _tap(tester, find.byKey(TestKeys.memberOrdersSearchClear));
      _expectClean(tester);
      expectPublished(tester, TestKeys.memberOrderItem('o1'));
    });

    testWidgets('first-run orders publish the first-booking state', (
      tester,
    ) async {
      await mountOrders(tester, _Repository());
      _expectClean(tester);
      expectPublished(tester, TestKeys.memberOrdersEmptyFirstRun);
      expectPublished(tester, TestKeys.memberOrdersBookFirst);
    });

    testWidgets('failed load publishes the error state', (tester) async {
      await mountOrders(tester, _Repository()..failBookings = true);
      _expectClean(tester);
      expectPublished(tester, TestKeys.memberOrdersError);
    });

    testWidgets('failed load offers a retry that reloads', (tester) async {
      final repo = _Repository()..failBookings = true;
      await mountOrders(tester, repo);
      _expectClean(tester);
      expectPublished(tester, TestKeys.memberOrdersRetry);

      // Still offline: the retry fails again and the error card stays, with
      // no uncaught error escaping the button.
      final callsBeforeFailedRetry = repo.bookingsCalls;
      await _tap(tester, find.byKey(TestKeys.memberOrdersRetry));
      expect(repo.bookingsCalls, callsBeforeFailedRetry + 1);
      expect(find.byKey(TestKeys.memberOrdersError), findsOneWidget);

      // Back online: the retry reloads and the list replaces the error card.
      repo
        ..failBookings = false
        ..bookings = [_summary('o1', 'confirmed')];
      final callsBeforeRetry = repo.bookingsCalls;
      await _tap(tester, find.byKey(TestKeys.memberOrdersRetry));
      expect(repo.bookingsCalls, callsBeforeRetry + 1);
      expect(find.byKey(TestKeys.memberOrdersError), findsNothing);
      expect(find.byKey(TestKeys.memberOrdersRetry), findsNothing);
      _expectClean(tester);
      expectPublished(tester, TestKeys.memberOrderItem('o1'));
    });
  });

  // ── Booking detail ────────────────────────────────────────────────────────
  //
  // Not reached: bookingDetailMapFullscreen, bookingDetailMapOpen,
  // bookingDetailMapZoomIn, bookingDetailMapZoomOut and
  // bookingDetailPodOpenMaps exist only on a live GoogleMap, which needs a
  // configured Maps key and a platform view; under test the map renders its
  // fallback. bookingDetailNotFound needs the detail future to complete with
  // no data and no error, which a non-nullable Future<BookingDetail> cannot.

  group('booking detail', () {
    Future<void> mountDetail(WidgetTester tester, _Repository repo) =>
        pumpScreenForSemantics(
          tester,
          const BookingDetailScreen(bookingId: 'booking-1'),
          height: 2400,
          wrap: _scope(repo),
        );

    testWidgets('cancellable booking publishes reschedule and cancel', (
      tester,
    ) async {
      final repo = _Repository()..detail = _detail(status: 'confirmed');
      await mountDetail(tester, repo);
      _expectClean(tester);
      expectPublished(tester, TestKeys.bookingDetailBack);
      expectPublished(tester, TestKeys.bookingDetailStatus);
      expectPublished(tester, TestKeys.bookingDetailReschedule);
      expectPublished(tester, TestKeys.bookingCancel);

      // The confirmation dialog carries no TestKeys ids of its own; dismissing
      // it must leave the page's ids intact.
      await _tap(tester, find.byKey(TestKeys.bookingCancel));
      expect(find.byType(AlertDialog), findsOneWidget);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      _expectClean(tester);
      expectPublished(tester, TestKeys.bookingCancel);
    });

    testWidgets('out for delivery publishes the call-rider action', (
      tester,
    ) async {
      final repo = _Repository()
        ..detail = _detail(status: 'out_for_delivery', hasAssignedRider: true)
        ..tracking = const DeliveryTracking(
          available: true,
          status: 'out_for_delivery',
          rider: TrackedRider(
            firstName: 'Rico',
            fullName: 'Rico Rider',
            contactNumber: '09170000002',
          ),
        );
      await mountDetail(tester, repo);
      _expectClean(tester);
      expectPublished(tester, TestKeys.bookingDetailStatus);
      expectPublished(tester, TestKeys.bookingDetailCallRider);
      expect(find.byKey(TestKeys.bookingCancel), findsNothing);
    });

    testWidgets('delivered booking publishes proof and rating controls', (
      tester,
    ) async {
      final repo = _Repository()
        ..detail = _detail(
          status: 'delivered',
          canRate: true,
          pod: const PodSummary(
            id: 'pod',
            photoPath: '',
            signaturePath: '',
            paymentStatus: 'paid',
            capturedAt: '2026-10-02T02:25:00.000Z',
            latitude: 14.7583,
            longitude: 120.9481,
          ),
        );
      await mountDetail(tester, repo);
      _expectClean(tester);
      expectPublished(tester, TestKeys.bookingDetailStatus);
      expectPublished(tester, TestKeys.bookingDetailPodSection);
      expectPublished(tester, TestKeys.bookingDetailPodOpenLink);
      expectPublished(tester, TestKeys.bookingDetailRatingComment);
      expectPublished(tester, TestKeys.bookingDetailRatingSubmit);
      for (var value = 1; value <= 5; value++) {
        expectPublished(tester, TestKeys.bookingDetailRatingStar(value));
      }
      for (final slot in ['delivery_photo', 'signature']) {
        expectPublished(tester, TestKeys.bookingDetailPhotoOpen(slot));
      }
      expect(find.byKey(TestKeys.bookingCancel), findsNothing);
      expect(find.byKey(TestKeys.bookingDetailReschedule), findsNothing);

      await enterBooking(
        tester,
        TestKeys.bookingDetailRatingComment,
        'Careful rider',
      );
      _expectClean(tester);
    });

    // Each star value remains individually selectable.
    testWidgets('rating stars publish one selectable id each', (tester) async {
      final repo = _Repository()
        ..detail = _detail(status: 'delivered', canRate: true);
      await mountDetail(tester, repo);
      expectNoDuplicateIdentifiers(tester);
      for (var value = 1; value <= 5; value++) {
        expectPublished(tester, TestKeys.bookingDetailRatingStar(value));
        await _tap(tester, find.byKey(TestKeys.bookingDetailRatingStar(value)));
        _expectClean(tester);
      }
      expectNoDuplicateIdentifiers(tester);
    });

    // Delivery, signature and pickup thumbnails keep distinct ids.
    testWidgets('proof thumbnails publish one selectable id each', (
      tester,
    ) async {
      final repo = _Repository()
        ..detail = _detail(
          status: 'delivered',
          pickupProof: const PickupProofSummary(
            id: 'pickup-proof',
            photoPath: '',
            capturedAt: '2026-10-01T02:25:00.000Z',
          ),
          pod: const PodSummary(
            id: 'pod',
            photoPath: '',
            signaturePath: '',
            paymentStatus: 'paid',
            capturedAt: '2026-10-02T02:25:00.000Z',
          ),
        );
      await mountDetail(tester, repo);
      expectNoDuplicateIdentifiers(tester);
      for (final slot in ['delivery_photo', 'signature', 'pickup_photo']) {
        expectPublished(tester, TestKeys.bookingDetailPhotoOpen(slot));
      }
      _expectClean(tester);
    });

    testWidgets('proof photo opens a full-screen page with a close id', (
      tester,
    ) async {
      final repo = _Repository()
        ..detail = _detail(
          status: 'picked_up',
          pickupProof: const PickupProofSummary(
            id: 'pickup-proof',
            photoPath: 'proofs/pickup.jpg',
            photoUrl: 'https://example.test/pickup.jpg',
            capturedAt: '2026-10-01T02:25:00.000Z',
          ),
        );
      await mountDetail(tester, repo);
      _expectClean(tester);
      expectPublished(tester, TestKeys.bookingDetailPhotoOpen('pickup_photo'));

      await _tap(
        tester,
        find.byKey(TestKeys.bookingDetailPhotoOpen('pickup_photo')),
      );
      _expectClean(tester);
      expectPublished(tester, TestKeys.bookingDetailRatingClose);

      await _tap(tester, find.byKey(TestKeys.bookingDetailRatingClose));
      _expectClean(tester);
      expectPublished(tester, TestKeys.bookingDetailPhotoOpen('pickup_photo'));
    });

    testWidgets('failed load publishes the error state', (tester) async {
      await mountDetail(tester, _Repository()..failDetail = true);
      _expectClean(tester);
      expectPublished(tester, TestKeys.bookingDetailBack);
      expectPublished(tester, TestKeys.bookingDetailError);
    });
  });

  // ── Create booking ────────────────────────────────────────────────────────

  group('create booking', () {
    Future<_Repository> mountCreate(WidgetTester tester) async {
      final repo = _Repository();
      _seedAddresses(repo);
      await pumpScreenForSemantics(
        tester,
        const CreateBookingScreen(),
        height: 2400,
        wrap: _scope(repo),
      );
      return repo;
    }

    testWidgets('every stage publishes its fields and navigation', (
      tester,
    ) async {
      await mountCreate(tester);

      // Stage 1: Addresses.
      expect(find.text('Step 1 of 4: Addresses'), findsOneWidget);
      _expectClean(tester);
      for (final key in [
        TestKeys.bookingHeaderBack,
        TestKeys.bookingStepIndicator,
        TestKeys.bookingIntradayToggle,
        TestKeys.bookingSavedSender,
        TestKeys.bookingSenderName,
        TestKeys.bookingSenderContact,
        TestKeys.bookingPickupAddress,
        TestKeys.bookingSaveSender,
        TestKeys.bookingSavedRecipient,
        TestKeys.bookingRecipientName,
        TestKeys.bookingRecipientContact,
        TestKeys.bookingDropoffAddress,
        TestKeys.bookingRemarks,
        TestKeys.bookingSaveRecipient,
        TestKeys.bookingNext,
      ]) {
        expectPublished(tester, key);
      }

      await tapBooking(tester, TestKeys.bookingIntradayToggle);
      _expectClean(tester);
      await tapBooking(tester, TestKeys.bookingIntradayToggle);

      // Stage 2: Parcel.
      await reachBookingParcel(tester);
      _expectClean(tester);
      for (final key in [
        TestKeys.bookingItemDescription,
        TestKeys.bookingItemLength,
        TestKeys.bookingItemWidth,
        TestKeys.bookingItemHeight,
        TestKeys.bookingItemWeight,
        TestKeys.bookingFragileToggle,
        TestKeys.bookingUprightToggle,
        TestKeys.bookingHandlingNotes,
        TestKeys.bookingCodToggle,
        TestKeys.bookingBack,
        TestKeys.bookingNext,
      ]) {
        expectPublished(tester, key);
      }
      await fillBookingParcel(tester);
      await tapBooking(tester, TestKeys.bookingCodToggle);
      _expectClean(tester);
      expectPublished(tester, TestKeys.bookingCodAmount);
      await enterBooking(tester, TestKeys.bookingCodAmount, '250');

      // Stage 3: Schedule.
      await tapBooking(tester, TestKeys.bookingNext);
      expect(find.text('Step 3 of 4: Schedule'), findsOneWidget);
      _expectClean(tester);
      for (final key in [
        TestKeys.bookingTimeWindow,
        TestKeys.bookingTimeWindowOption('morning'),
        TestKeys.bookingTimeWindowOption('afternoon'),
        TestKeys.bookingTimeWindowOption('evening'),
        TestKeys.bookingPickupDate,
        TestKeys.bookingDeliveryDate,
      ]) {
        expectPublished(tester, key);
      }
      await tapBooking(tester, TestKeys.bookingTimeWindowOption('evening'));
      _expectClean(tester);

      // Stage 4: Review. The submit id replaces the next id on this stage.
      await tapBooking(tester, TestKeys.bookingNext);
      expect(find.text('Step 4 of 4: Review'), findsOneWidget);
      _expectClean(tester);
      for (final key in [
        TestKeys.bookingReviewEditAddresses,
        TestKeys.bookingReviewEditParcel,
        TestKeys.bookingReviewEditSchedule,
        TestKeys.bookingSubmit,
        TestKeys.bookingBack,
      ]) {
        expectPublished(tester, key);
      }
      expect(find.byKey(TestKeys.bookingNext), findsNothing);

      // An Edit round trip lands on the stage, then back on review.
      await tapBooking(tester, TestKeys.bookingReviewEditParcel);
      expect(find.text('Step 2 of 4: Parcel'), findsOneWidget);
      _expectClean(tester);
      await tapBooking(tester, TestKeys.bookingNext);
      expect(find.text('Step 4 of 4: Review'), findsOneWidget);
      _expectClean(tester);
      expectPublished(tester, TestKeys.bookingSubmit);
    });

    // Pickup and dropoff map fields remain individually selectable.
    testWidgets('address stage publishes each map field under its own id', (
      tester,
    ) async {
      await mountCreate(tester);
      expectNoDuplicateIdentifiers(tester);
      for (final slot in ['pickup', 'dropoff']) {
        expectPublished(tester, TestKeys.bookingPickAddress(slot));
      }
      _expectClean(tester);
    });

    testWidgets('saved-address sheet publishes every row and delete id', (
      tester,
    ) async {
      await mountCreate(tester);
      await tapBooking(tester, TestKeys.bookingSavedSender);
      final sheet = find.byType(BottomSheet);
      _expectPublishedWithin(tester, sheet);
      for (final id in ['s1', 's2']) {
        expectPublished(
          tester,
          TestKeys.bookingSavedAddress(id, isSender: true),
        );
        expectPublished(
          tester,
          TestKeys.bookingDeleteSavedAddress(id, isSender: true),
        );
      }
      await tapBooking(
        tester,
        TestKeys.bookingSavedAddress('s2', isSender: true),
      );
      expect(sheet, findsNothing);
      _expectClean(tester);

      await tapBooking(tester, TestKeys.bookingSavedRecipient);
      _expectPublishedWithin(tester, find.byType(BottomSheet));
      for (final id in ['r1', 'r2']) {
        expectPublished(
          tester,
          TestKeys.bookingSavedAddress(id, isSender: false),
        );
        expectPublished(
          tester,
          TestKeys.bookingDeleteSavedAddress(id, isSender: false),
        );
      }
    });

    testWidgets('save-address dialog publishes label, cancel and confirm', (
      tester,
    ) async {
      await mountCreate(tester);
      await enterBooking(tester, TestKeys.bookingSenderName, 'New Sender');
      await enterBooking(tester, TestKeys.bookingSenderContact, '09179999999');
      await pickBookingAddress(tester, pickup: true);
      await tapBooking(tester, TestKeys.bookingSaveSender);
      final dialog = find.byType(AlertDialog);
      _expectPublishedWithin(tester, dialog);
      expectPublished(tester, TestKeys.bookingSaveAddressLabel);
      expectPublished(tester, TestKeys.bookingSaveAddressCancel);
      expectPublished(tester, TestKeys.bookingSaveAddressConfirm);
      await tapBooking(tester, TestKeys.bookingSaveAddressCancel);
      expect(dialog, findsNothing);
      _expectClean(tester);
    });
  });

  // ── Address picker ────────────────────────────────────────────────────────
  //
  // Not reached: addressSuggestion(i) needs Places autocomplete results, and
  // addressMapZoomIn / addressMapZoomOut sit on the live GoogleMap. Both need
  // a configured Maps key; the screen builds its own GooglePlacesService, so
  // there is no seam to fake the predictions without a lib change.

  group('address picker', () {
    testWidgets('picker publishes its header, search and confirm ids', (
      tester,
    ) async {
      await pumpScreenForSemantics(
        tester,
        const AddressPickerScreen(
          title: 'Pickup Address',
          initialAddress: '123 Valero St, Makati, Metro Manila',
          initialLatitude: 14.4081,
          initialLongitude: 121.0415,
        ),
        height: 2000,
        wrap: (app) => ProviderScope(child: app),
      );
      _expectClean(tester);
      for (final key in [
        TestKeys.addressPickerClose,
        TestKeys.addressPickerUse,
        TestKeys.addressSearch,
        TestKeys.addressClearSearch,
        TestKeys.addressUseLocation,
        TestKeys.addressUseAddress,
      ]) {
        expectPublished(tester, key);
      }

      await _tap(tester, find.byKey(TestKeys.addressClearSearch));
      // Let the search debounce fire so no timer outlives the test.
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      _expectClean(tester);
      expect(find.byKey(TestKeys.addressClearSearch), findsNothing);

      await tester.enterText(find.byKey(TestKeys.addressSearch), 'Ayala');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      _expectClean(tester);
      expectPublished(tester, TestKeys.addressClearSearch);
    });

    testWidgets('an unnamed pin keeps every id published', (tester) async {
      await pumpScreenForSemantics(
        tester,
        const AddressPickerScreen(
          title: 'Dropoff Address',
          initialAddress: '',
          initialLatitude: 14.4081,
          initialLongitude: 121.0415,
        ),
        height: 2000,
        wrap: (app) => ProviderScope(child: app),
      );
      _expectClean(tester);
      expect(find.byKey(TestKeys.addressClearSearch), findsNothing);
      expectPublished(tester, TestKeys.addressUseAddress);
      await _tap(tester, find.byKey(TestKeys.addressUseAddress));
      _expectClean(tester);
      expectPublished(tester, TestKeys.addressUseAddress);
    });
  });

  // ── Saved addresses ───────────────────────────────────────────────────────

  group('saved addresses', () {
    Future<void> mountSaved(WidgetTester tester, _Repository repo) =>
        pumpScreenForSemantics(
          tester,
          const SavedAddressesScreen(),
          height: 1600,
          wrap: _scope(repo),
        );

    testWidgets('both tabs, both dialogs and delete publish their ids', (
      tester,
    ) async {
      final repo = _Repository();
      _seedAddresses(repo);
      await mountSaved(tester, repo);
      _expectClean(tester);
      expectPublished(tester, TestKeys.savedAddressesBack);
      expectPublished(tester, TestKeys.savedAddressesAdd);
      for (final id in ['s1', 's2']) {
        expectPublished(tester, TestKeys.savedAddressEdit(id));
        expectPublished(tester, TestKeys.savedAddressDelete(id));
      }

      const dialogKeys = [
        TestKeys.savedAddressesDialogLabel,
        TestKeys.savedAddressesDialogAddress,
        TestKeys.savedAddressesDialogName,
        TestKeys.savedAddressesDialogContact,
        TestKeys.savedAddressesDialogNotes,
        TestKeys.savedAddressesDialogCancel,
        TestKeys.savedAddressesDialogSave,
      ];
      await _tapInPlace(tester, find.byKey(TestKeys.savedAddressesAdd));
      _expectPublishedWithin(tester, find.byType(AddressFormScreen));
      for (final key in dialogKeys) {
        expectPublished(tester, key);
      }
      await _tapInPlace(
        tester,
        find.byKey(TestKeys.savedAddressesDialogCancel),
      );
      _expectClean(tester);
      await _tapInPlace(tester, find.byKey(TestKeys.savedAddressEdit('s2')));
      _expectPublishedWithin(tester, find.byType(AddressFormScreen));
      for (final key in dialogKeys) {
        expectPublished(tester, key);
      }
      await _tapInPlace(
        tester,
        find.byKey(TestKeys.savedAddressesDialogCancel),
      );
      _expectClean(tester);

      await _tapInPlace(tester, find.byKey(TestKeys.savedAddressDelete('s1')));
      expect(repo.deletedAddressIds, isEmpty);
      await _tapInPlace(tester, find.byKey(const ValueKey('dialog.confirm')));
      expect(repo.deletedAddressIds, ['s1']);
      _expectClean(tester);
      expect(find.byKey(TestKeys.savedAddressEdit('s1')), findsNothing);
      expectPublished(tester, TestKeys.savedAddressEdit('s2'));

      await _tapInPlace(tester, find.text('Recipients'));
      _expectClean(tester);
      expectPublished(tester, TestKeys.savedAddressesAdd);
      for (final id in ['r1', 'r2']) {
        expectPublished(tester, TestKeys.savedAddressEdit(id));
        expectPublished(tester, TestKeys.savedAddressDelete(id));
      }
    });

    testWidgets('empty tabs publish the empty state', (tester) async {
      await mountSaved(tester, _Repository());
      _expectClean(tester);
      expectPublished(tester, TestKeys.savedAddressesEmpty);
      expectPublished(tester, TestKeys.savedAddressesAdd);
      await _tapInPlace(tester, find.text('Recipients'));
      _expectClean(tester);
      expectPublished(tester, TestKeys.savedAddressesEmpty);
    });

    testWidgets('failed load publishes the retry action', (tester) async {
      await mountSaved(tester, _Repository()..failSavedAddresses = true);
      _expectClean(tester);
      expectPublished(tester, TestKeys.savedAddressesBack);
      expectPublished(tester, TestKeys.savedAddressesRetry);
    });
  });
}
