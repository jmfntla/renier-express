import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';
import 'package:renier_express/utils/api_exception.dart';

/// A decrypted archive with every field filled except the ones that test
/// the `None` fallback (handling notes, cancellation reason, pickup proof).
BookingArchive archiveFixture() => const BookingArchive(
  orderId: 'booking-1',
  referenceCode: 'RE-2026-0042',
  unlockedAt: '2026-11-12T02:00:00.000Z',
  order: ArchivedOrder(
    recipientName: 'Liza Real',
    recipientContact: '09171112222',
    pickupAddress: '12 Real Pickup St, Makati',
    dropoffAddress: '34 Real Dropoff Rd, Marilao',
    itemDescription: 'Real diecast cars',
    handlingNotes: '',
  ),
  stops: [
    ArchivedStop(
      stopId: 'stop-1',
      stopType: 'pickup',
      contactName: 'Sender Real',
      contactNumber: '09173334444',
      address: '12 Real Pickup St, Makati',
    ),
    ArchivedStop(
      stopId: 'stop-2',
      stopType: 'delivery',
      contactName: 'Liza Real',
      riderRemarks: 'Left with guard',
    ),
  ],
  statusHistory: [
    ArchivedStatusNote(
      id: 'h1',
      toStatus: 'confirmed',
      createdAt: '2026-01-02T01:00:00.000Z',
    ),
    ArchivedStatusNote(
      id: 'h2',
      toStatus: 'delivered',
      createdAt: '2026-01-03T05:30:00.000Z',
      remarks: 'Received by Liza at the gate',
    ),
  ],
  proofOfDelivery: ArchivedProof(remarks: 'Signed by Liza'),
);

BookingArchiveUnlock unlockEntry({
  String id = 'u1',
  String adminName = 'Ana Admin',
  String reason = 'Customer dispute about delivery',
  String outcome = 'opened',
  String createdAt = '2026-11-12T02:00:00.000Z',
}) => BookingArchiveUnlock(
  id: id,
  adminId: 'admin-1',
  adminName: adminName,
  reason: reason,
  outcome: outcome,
  createdAt: createdAt,
);

BookingDetail archivedBooking({
  String? anonymizedAt = '2026-11-01T00:00:00.000Z',
  bool hasArchive = true,
}) => BookingDetail(
  id: 'booking-1',
  referenceCode: 'RE-2026-0042',
  recipientName: 'Anonymized recipient',
  recipientContact: '',
  pickupAddress: 'Removed',
  pickupLatitude: 0,
  pickupLongitude: 0,
  dropoffAddress: 'Removed',
  dropoffLatitude: 0,
  dropoffLongitude: 0,
  pickupDate: '2026-01-01',
  deliveryDate: '2026-01-03',
  status: 'delivered',
  itemDescription: 'Removed',
  history: const [],
  anonymizedAt: anonymizedAt,
  hasArchive: hasArchive,
);

class ArchiveRepository extends BackendRepository {
  ArchiveRepository({BookingDetail? detail})
    : detail = detail ?? archivedBooking(),
      super(ApiClient());

  BookingDetail detail;
  List<BookingArchiveUnlock> history = [];

  /// Errors the next unlock calls throw, in order; empty means succeed.
  final List<Object> unlockErrors = [];
  final List<String> unlockReasons = [];
  int historyCalls = 0;

  /// When set, unlock waits for it so a test can see the loading state.
  Future<void>? unlockGate;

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
  ) async => null;

  @override
  Future<BookingArchive> unlockBookingArchive(
    String accessToken,
    String bookingId,
    String reason,
  ) async {
    unlockReasons.add(reason);
    final gate = unlockGate;
    if (gate != null) {
      await gate;
    }
    if (unlockErrors.isNotEmpty) {
      history = [
        unlockEntry(
          id: 'f${unlockReasons.length}',
          reason: reason,
          outcome: 'failed',
        ),
        ...history,
      ];
      throw unlockErrors.removeAt(0);
    }
    history = [
      unlockEntry(id: 'o${unlockReasons.length}', reason: reason),
      ...history,
    ];
    return archiveFixture();
  }

  @override
  Future<List<BookingArchiveUnlock>> bookingArchiveUnlocks(
    String accessToken,
    String bookingId,
  ) async {
    historyCalls++;
    return List.of(history);
  }
}

const notFoundError = ApiException(
  'This booking has no archived details.',
  statusCode: 404,
);
const keyMissingError = ApiException(
  'Archived details cannot be opened because the archive key is not set up.',
  statusCode: 503,
);
const decryptError = ApiException(
  'Archived details could not be decrypted.',
  statusCode: 500,
);

class ArchiveSession extends SessionNotifier {
  ArchiveSession(UserRole role, super.repo, super.ref) {
    state = SessionUser(
      id: '${role.name}-1',
      fullName: 'Ana ${role.name}',
      email: '${role.name}@example.test',
      role: role,
      registrationStatus: RegistrationStatus.approved,
      isActive: true,
      accessToken: 'token',
    );
  }
}

/// Pumps [screen] for [role] at a [width] x [height] view and [textScale].
Future<void> mountArchive(
  WidgetTester tester,
  ArchiveRepository repo,
  Widget screen, {
  UserRole role = UserRole.admin,
  double width = 390,
  double height = 2400,
  double textScale = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, height);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        backendRepositoryProvider.overrideWithValue(repo),
        sessionProvider.overrideWith((ref) => ArchiveSession(role, repo, ref)),
      ],
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: screen,
      ),
    ),
  );
  await tester.pumpAndSettle();
}
