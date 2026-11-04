// Fixture-only detail screenshots. Run with --update-goldens, like shots_test.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/screens/admin/admin_rider_detail_screen.dart';
import 'package:renier_express/screens/admin/member_review_screen.dart';
import 'package:renier_express/screens/member/booking_detail_screen.dart';
import 'package:renier_express/utils/simulated_clock.dart';

import 'shot_support.dart';

class _BookingDetailShotRepo extends ShotRepo {
  _BookingDetailShotRepo({required this.detail, this.tracking});

  final BookingDetail detail;
  final DeliveryTracking? tracking;

  @override
  Future<BookingDetail> bookingDetail(
    String accessToken,
    String bookingId, {
    bool forceRefresh = false,
  }) async => detail;

  @override
  Future<DeliveryTracking?> bookingTracking(
    String accessToken,
    String bookingId,
  ) async => tracking;

  // The shots never submit actions; keep their callbacks offline as well.
  @override
  Future<void> cancelBooking(String accessToken, String bookingId) async {
    throw UnsupportedError('Screenshot fixtures are read-only.');
  }

  @override
  Future<BookingDetail> rescheduleBooking(
    String accessToken,
    String bookingId, {
    String? pickupDate,
    String? deliveryDate,
  }) async {
    throw UnsupportedError('Screenshot fixtures are read-only.');
  }

  @override
  Future<void> rateBooking(
    String accessToken,
    String bookingId, {
    required int stars,
    String? comment,
  }) async {
    throw UnsupportedError('Screenshot fixtures are read-only.');
  }
}

class _MemberReviewShotRepo extends ShotRepo {
  @override
  Future<String?> getMemberDcphPhotoUrl(
    String accessToken,
    String memberId,
  ) async => null;

  @override
  Future<void> approveMember(String accessToken, String memberId) async {
    throw UnsupportedError('Screenshot fixtures are read-only.');
  }

  @override
  Future<void> rejectMember(
    String accessToken,
    String memberId, {
    required String rejectionReason,
  }) async {
    throw UnsupportedError('Screenshot fixtures are read-only.');
  }
}

class _RiderDetailShotRepo extends ShotRepo {
  @override
  Future<RiderAnalyticsSummary> riderAnalytics(
    String accessToken,
    String riderId, {
    String? from,
    String? to,
    bool forceRefresh = false,
  }) async => RiderAnalyticsSummary(
    riderProfileId: riderId,
    riderName: 'Carlo Reyes',
    completedDeliveries: 48,
    failedAttempts: 2,
    completionRate: 96,
    batchesAssigned: 8,
    dateRangeFrom: from ?? '2026-10-29',
    dateRangeTo: to ?? '2026-11-02',
    deliveriesByDate: const [
      RiderDailyDelivery(date: '2026-10-29', count: 8),
      RiderDailyDelivery(date: '2026-10-30', count: 11),
      RiderDailyDelivery(date: '2026-10-31', count: 7),
      RiderDailyDelivery(date: '2026-11-01', count: 10),
      RiderDailyDelivery(date: '2026-11-02', count: 12),
    ],
  );
}

const _history = [
  BookingHistoryEntry(
    id: 'placed',
    toStatus: 'order_placed',
    createdAt: '2026-11-02T09:15:00+08:00',
    remarks: 'Booking received from Juan Dela Cruz.',
  ),
  BookingHistoryEntry(
    id: 'confirmed',
    fromStatus: 'order_placed',
    toStatus: 'confirmed',
    createdAt: '2026-11-02T09:30:00+08:00',
    remarks: 'Pickup scheduled for November 2.',
  ),
  BookingHistoryEntry(
    id: 'picked-up',
    fromStatus: 'confirmed',
    toStatus: 'picked_up',
    createdAt: '2026-11-02T14:10:00+08:00',
    remarks: 'Parcel collected in Quezon City.',
  ),
  BookingHistoryEntry(
    id: 'dispatched',
    fromStatus: 'picked_up',
    toStatus: 'out_for_delivery',
    createdAt: '2026-11-03T08:00:00+08:00',
    remarks: 'Carlo Reyes is on the way to Marilao.',
  ),
  BookingHistoryEntry(
    id: 'delivered',
    fromStatus: 'out_for_delivery',
    toStatus: 'delivered',
    createdAt: '2026-11-03T09:42:00+08:00',
    remarks: 'Received by Maria Santos. Payment collected.',
  ),
];

BookingDetail _booking(String status) => BookingDetail(
  id: 'booking-$status',
  referenceCode: 'RE-2026-1042',
  recipientName: 'Maria Santos',
  recipientContact: '09181234567',
  orderedByName: 'Juan Dela Cruz',
  orderedByContact: '09171234567',
  pickupContactName: 'Juan Dela Cruz',
  pickupContactNumber: '09171234567',
  deliveryContactName: 'Maria Santos',
  deliveryContactNumber: '09181234567',
  pickupAddress: '123 Quezon Avenue, Quezon City',
  pickupLatitude: 14.6372,
  pickupLongitude: 121.0225,
  dropoffAddress: '28 Sampaguita St, Abangan Norte, Marilao, Bulacan',
  dropoffLatitude: 14.7583,
  dropoffLongitude: 120.9481,
  pickupDate: '2026-11-02',
  deliveryDate: '2026-11-03',
  status: status,
  itemDescription: 'Five boxed diecast model cars, securely packed.',
  timeWindowPreference: 'morning',
  paymentOnDelivery: true,
  codAmount: 1250,
  deliveryFeeAmount: 125,
  totalCollectionAmount: 1375,
  paymentStatus: status == 'delivered' ? 'paid' : 'pending',
  hasAssignedRider: status != 'confirmed',
  estimatedDeliveryMinutes: status == 'out_for_delivery' ? 42 : null,
  etaComputedAt: status == 'out_for_delivery'
      ? '2026-11-03T09:55:00+08:00'
      : null,
  etaSource: status == 'out_for_delivery' ? 'xgboost' : null,
  history: _history.take(
    status == 'confirmed' ? 2 : (status == 'delivered' ? 5 : 4),
  ).toList(),
);

void main() {
  setUp(() {
    // Keep date-sensitive ETA wording stable across screenshot runs.
    SimulatedClock.adopt(
      DateTime.utc(2026, 11, 3, 2).difference(DateTime.now().toUtc()),
    );
  });
  tearDown(SimulatedClock.reset);

  const variants = {
    'booking_detail_ofd': 'out_for_delivery',
    'booking_detail_confirmed': 'confirmed',
    'booking_detail_delivered': 'delivered',
  };
  for (final variant in variants.entries) {
    testWidgets(variant.key, (tester) async {
      await setupShot(tester, height: 1700);
      final detail = _booking(variant.value);
      final repo = _BookingDetailShotRepo(
        detail: detail,
        tracking: variant.value == 'out_for_delivery'
            ? const DeliveryTracking(
                available: true,
                status: 'out_for_delivery',
                rider: TrackedRider(
                  firstName: 'Carlo',
                  fullName: 'Carlo Reyes',
                  contactNumber: '09192223344',
                  vehiclePlate: '123 ABC',
                  ratingAverage: 4.9,
                  ratingCount: 128,
                ),
                // No GPS fix or photo URL: no native map or network image.
              )
            : null,
      );
      await tester.pumpWidget(
        routedApp(
          repo,
          shotUser(UserRole.member, 'Juan Dela Cruz'),
          BookingDetailScreen(bookingId: detail.id),
          '/member/bookings/${detail.id}',
        ),
      );
      await shot(tester, variant.key);
      expect(find.byKey(TestKeys.bookingDetailError), findsNothing);
      expect(find.byKey(TestKeys.bookingDetailStatus), findsOneWidget);
      if (variant.value == 'out_for_delivery') {
        expect(find.text('Estimated delivery time'), findsOneWidget);
        expect(find.text('Carlo Reyes'), findsOneWidget);
      } else if (variant.value == 'confirmed') {
        expect(find.byKey(TestKeys.bookingDetailReschedule), findsOneWidget);
        expect(find.byKey(TestKeys.bookingCancel), findsOneWidget);
      } else {
        for (final entry in detail.history) {
          expect(
            find.byKey(ValueKey('booking.detail.timeline_dot.${entry.id}')),
            findsOneWidget,
          );
        }
      }
      expect(tester.takeException(), isNull);
      // Dispose BookingDetailScreen's live-refresh timer before test teardown.
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets('admin_member_review', (tester) async {
    await setupShot(tester, height: 1700);
    final repo = _MemberReviewShotRepo();
    final user = shotUser(UserRole.admin, 'Renier Admin');
    await tester.pumpWidget(
      routedApp(
        repo,
        user,
        MemberReviewScreen(
          member: const AdminMemberSummary(
            id: 'member-pending-1',
            fullName: 'Angela Mendoza',
            email: 'angela.mendoza@example.test',
            contactNumber: '09175556677',
            registrationStatus: 'pending',
            isActive: true,
            bookingCount: 0,
            createdAt: '2026-11-02T15:20:00+08:00',
            dcphIdPhotoPath: 'member-pending-1/dcph-id.jpg',
            verificationMethod: 'dcph_id',
          ),
          repository: repo,
          accessToken: user.accessToken!,
        ),
        '/admin/members/member-pending-1/review',
      ),
    );
    await shot(tester, 'admin_member_review');
    expect(find.text('Angela Mendoza'), findsOneWidget);
    expect(find.text('Photo not available'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('admin_rider_detail', (tester) async {
    await setupShot(tester, height: 1700);
    final repo = _RiderDetailShotRepo();
    await tester.pumpWidget(
      routedApp(
        repo,
        shotUser(UserRole.admin, 'Renier Admin'),
        const AdminRiderDetailScreen(
          riderId: 'rider-1',
          riderName: 'Carlo Reyes',
          from: '2026-10-29',
          to: '2026-11-02',
        ),
        '/admin/riders/rider-1',
      ),
    );
    await shot(tester, 'admin_rider_detail');
    expect(find.byKey(TestKeys.adminRiderDetailError), findsNothing);
    expect(find.text('Deliveries per day'), findsOneWidget);
    expect(find.text('48'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
