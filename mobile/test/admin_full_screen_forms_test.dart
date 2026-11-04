import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/screens/admin/admin_orders_screen.dart';
import 'package:renier_express/screens/admin/member_review_screen.dart';
import 'package:renier_express/screens/admin/rider_form_screen.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';
import 'package:renier_express/utils/api_exception.dart';

/// The rider form and the member review used to be a dialog and a pair of
/// stacked bottom sheets that closed before their request went out. These
/// cover the full-screen versions: the save runs while the screen is open, a
/// failure keeps the input, and leaving with unsaved input asks first.
class _Repository extends BackendRepository {
  _Repository() : super(ApiClient());

  String? photoUrl;

  final List<AdminRiderSummary> riders = [
    AdminRiderSummary.fromJson({
      'id': 'rider-1',
      'profileId': 'profile-1',
      'fullName': 'Ramon Rider',
      'email': 'ramon@renierexpress.local',
      'contactNumber': '09180000001',
      'coverageZone': ['Makati'],
      'vehiclePlate': 'ABC 123',
    }),
  ];
  final List<AdminMemberSummary> members = [
    const AdminMemberSummary(
      id: 'member-2',
      fullName: 'Pending Member',
      email: 'pending@renierexpress.local',
      contactNumber: '09170000002',
      registrationStatus: 'pending',
      isActive: true,
      bookingCount: 0,
      createdAt: '2026-10-30T08:00:00Z',
    ),
  ];

  /// Failures still to throw from the write calls, one per call.
  int failingCreates = 0;
  int failingUpdates = 0;
  int failingApprovals = 0;
  int failingRejections = 0;

  final List<String> createdNames = [];
  final List<String> updatedNames = [];
  final List<String> approvals = [];
  final List<String> rejections = [];

  @override
  Future<Map<String, dynamic>> createRider(
    String accessToken, {
    required String fullName,
    required String contactNumber,
    required String email,
    required List<String> coverageZone,
    String? vehiclePlate,
  }) async {
    if (failingCreates > 0) {
      failingCreates--;
      throw ApiException('The server could not be reached.');
    }
    createdNames.add(fullName);
    riders.add(
      AdminRiderSummary.fromJson({
        'id': 'rider-new',
        'fullName': fullName,
        'email': email,
        'contactNumber': contactNumber,
        'coverageZone': coverageZone,
      }),
    );
    return {'id': 'rider-new', 'temporaryPassword': 'Temporary123!'};
  }

  @override
  Future<void> updateRider(
    String accessToken,
    String riderId, {
    String? fullName,
    String? contactNumber,
    String? vehiclePlate,
  }) async {
    if (failingUpdates > 0) {
      failingUpdates--;
      throw ApiException('The server could not be reached.');
    }
    updatedNames.add(fullName!);
  }

  @override
  Future<String?> getMemberDcphPhotoUrl(
    String accessToken,
    String memberId,
  ) async => photoUrl;

  @override
  Future<void> approveMember(String accessToken, String memberId) async {
    if (failingApprovals > 0) {
      failingApprovals--;
      throw ApiException('The server could not be reached.');
    }
    approvals.add(memberId);
  }

  @override
  Future<void> rejectMember(
    String accessToken,
    String memberId, {
    required String rejectionReason,
  }) async {
    if (failingRejections > 0) {
      failingRejections--;
      throw ApiException('The server could not be reached.');
    }
    rejections.add(rejectionReason);
  }

  @override
  Future<ResultPage<BookingSummary>> adminBookings(
    String accessToken, {
    bool forceRefresh = false,
    int? limit,
    int? offset,
    String? search,
  }) async => const ResultPage(
    items: [],
    total: 0,
    limit: 20,
    offset: 0,
    hasMore: false,
  );

  @override
  Future<List<AdminMemberSummary>> adminMembers(
    String accessToken, {
    bool forceRefresh = false,
  }) async => members;

  @override
  Future<List<AdminRiderSummary>> adminRiders(
    String accessToken, {
    bool forceRefresh = false,
  }) async => riders;

  @override
  Future<List<BatchSummary>> batches(
    String accessToken, {
    String? date,
    bool forceRefresh = false,
  }) async => const [];
}

class _FakeSessionNotifier extends SessionNotifier {
  _FakeSessionNotifier(super.repo, super.ref) {
    state = const SessionUser(
      id: 'admin-1',
      email: 'admin@renierexpress.local',
      fullName: 'Admin User',
      role: UserRole.admin,
      registrationStatus: RegistrationStatus.approved,
      isActive: true,
      accessToken: 'fake-token',
    );
  }
}

Future<void> _pump(WidgetTester tester, _Repository repo, String tab) async {
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        backendRepositoryProvider.overrideWithValue(repo),
        sessionProvider.overrideWith((ref) => _FakeSessionNotifier(repo, ref)),
      ],
      child: MaterialApp.router(
        routerConfig: GoRouter(
          initialLocation: '/admin/orders?tab=$tab',
          routes: [
            GoRoute(
              path: '/admin/orders',
              builder: (context, state) => AdminOrdersScreen(
                initialTab: state.uri.queryParameters['tab'] ?? 'batches',
              ),
            ),
          ],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

const _name = ValueKey('rider-fullName');
const _contact = ValueKey('rider-contactNumber');
const _email = ValueKey('rider-email');
const _zones = ValueKey('rider-coverageZone');

Future<void> _fillNewRider(WidgetTester tester) async {
  await tester.enterText(find.byKey(_name), 'New Rider');
  await tester.enterText(find.byKey(_contact), '09171234567');
  await tester.enterText(find.byKey(_email), 'new.rider@example.test');
  await tester.enterText(find.byKey(_zones), 'Makati, Pasay');
  await tester.pumpAndSettle();
}

String _fieldText(WidgetTester tester, Key key) =>
    tester.widget<TextFormField>(find.byKey(key)).controller!.text;

Future<void> _openReview(WidgetTester tester) async {
  final review = find.byKey(TestKeys.adminPendingApprove('member-2'));
  await tester.ensureVisible(review);
  await tester.pumpAndSettle();
  await tester.tap(review);
  await tester.pumpAndSettle();
  expect(find.byType(MemberReviewScreen), findsOneWidget);
}

Future<void> _tapKey(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

void main() {
  group('RiderFormScreen', () {
    testWidgets('a failed create keeps the input and a retry succeeds', (
      tester,
    ) async {
      final repo = _Repository()..failingCreates = 1;
      await _pump(tester, repo, 'riders');

      await _tapKey(tester, TestKeys.adminRidersAdd);
      expect(find.byType(RiderFormScreen), findsOneWidget);
      expect(find.text('Coverage areas'), findsOneWidget);
      expect(find.text('Coverage areas *'), findsOneWidget);
      await _fillNewRider(tester);
      await _tapKey(tester, TestKeys.adminRiderFormSubmit);

      expect(find.byType(RiderFormScreen), findsOneWidget);
      expect(find.text('The server could not be reached.'), findsOneWidget);
      expect(_fieldText(tester, _name), 'New Rider');
      expect(_fieldText(tester, _contact), '09171234567');
      expect(_fieldText(tester, _email), 'new.rider@example.test');
      expect(_fieldText(tester, _zones), 'Makati, Pasay');
      expect(repo.createdNames, isEmpty);

      await _tapKey(tester, TestKeys.adminRiderFormSubmit);

      expect(repo.createdNames, ['New Rider']);
      expect(find.byType(RiderFormScreen), findsNothing);
      // The password is shown once, before anything else can fail.
      expect(find.text('Temporary123!'), findsOneWidget);
      await _tapKey(tester, TestKeys.adminRiderPasswordDone);

      expect(find.text('New Rider added as a rider'), findsOneWidget);
      expect(find.text('New Rider'), findsOneWidget);
    });

    testWidgets('editing returns to the list with a snackbar', (tester) async {
      final repo = _Repository()..failingUpdates = 1;
      await _pump(tester, repo, 'riders');

      await _tapKey(tester, TestKeys.adminRiderMenu('rider-1'));
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      expect(find.byType(RiderFormScreen), findsOneWidget);
      // Zones and the sign-in email are fixed after creation.
      expect(find.byKey(_email), findsNothing);
      expect(find.byKey(_zones), findsNothing);
      expect(find.text('ramon@renierexpress.local'), findsOneWidget);
      expect(find.text('Areas are set when a rider is added and cannot be changed here.'), findsOneWidget);

      await tester.enterText(find.byKey(_name), 'Edited Rider');
      await _tapKey(tester, TestKeys.adminRiderFormSubmit);
      expect(find.byType(RiderFormScreen), findsOneWidget);
      expect(_fieldText(tester, _name), 'Edited Rider');

      await _tapKey(tester, TestKeys.adminRiderFormSubmit);
      expect(repo.updatedNames, ['Edited Rider']);
      expect(find.byType(RiderFormScreen), findsNothing);
      // An edit has no password to show.
      expect(find.text('Temporary password'), findsNothing);
      expect(find.text('Changes to Edited Rider saved'), findsOneWidget);
    });

    testWidgets('the close button asks before discarding input', (
      tester,
    ) async {
      final repo = _Repository();
      await _pump(tester, repo, 'riders');

      await _tapKey(tester, TestKeys.adminRidersAdd);
      await tester.enterText(find.byKey(_name), 'Half Typed');
      await tester.pumpAndSettle();

      await _tapKey(tester, TestKeys.adminRiderFormCancel);
      expect(find.text('Discard this rider?'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(find.byType(RiderFormScreen), findsOneWidget);
      expect(_fieldText(tester, _name), 'Half Typed');

      await _tapKey(tester, TestKeys.adminRiderFormCancel);
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(find.byType(RiderFormScreen), findsNothing);
      expect(repo.createdNames, isEmpty);
    });

    testWidgets('system back asks only when there is input to lose', (
      tester,
    ) async {
      final repo = _Repository();
      await _pump(tester, repo, 'riders');

      // Nothing typed: back simply closes.
      await _tapKey(tester, TestKeys.adminRidersAdd);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(RiderFormScreen), findsNothing);
      expect(find.text('Discard this rider?'), findsNothing);

      await _tapKey(tester, TestKeys.adminRidersAdd);
      await tester.enterText(find.byKey(_name), 'Half Typed');
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Discard this rider?'), findsOneWidget);
      expect(find.byType(RiderFormScreen), findsOneWidget);

      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(find.byType(RiderFormScreen), findsNothing);
    });
  });

  group('MemberReviewScreen', () {
    testWidgets('ID photo load failure explains the existing retry', (
      tester,
    ) async {
      final repo = _Repository();
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: MemberReviewScreen(
              member: const AdminMemberSummary(
                id: 'member-photo',
                fullName: 'Pending Member',
                email: 'pending@example.test',
                contactNumber: '09170000002',
                registrationStatus: 'pending',
                isActive: true,
                bookingCount: 0,
                createdAt: '2026-10-30T08:00:00Z',
                dcphIdPhotoPath: 'dcph/photo.jpg',
              ),
              repository: repo,
              accessToken: 'fake-token',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text("We couldn't load the ID photo. Tap Try again."),
        findsOneWidget,
      );
      expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets('ID image failure explains how to reopen it', (tester) async {
      final repo = _Repository()..photoUrl = 'https://example.test/photo.jpg';
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: MemberReviewScreen(
              member: const AdminMemberSummary(
                id: 'member-photo',
                fullName: 'Pending Member',
                email: 'pending@example.test',
                contactNumber: '09170000002',
                registrationStatus: 'pending',
                isActive: true,
                bookingCount: 0,
                createdAt: '2026-10-30T08:00:00Z',
                dcphIdPhotoPath: 'dcph/photo.jpg',
              ),
              repository: repo,
              accessToken: 'fake-token',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text("We couldn't load the ID photo. Go back and open it again."),
        findsOneWidget,
      );
    });

    testWidgets('a failed approval stays open and a retry succeeds', (
      tester,
    ) async {
      final repo = _Repository()..failingApprovals = 1;
      await _pump(tester, repo, 'members');
      await _openReview(tester);
      expect(
        find.text('No ID photo submitted. Go back to the member list.'),
        findsOneWidget,
      );

      await _tapKey(tester, TestKeys.adminMemberApproveConfirm);
      expect(find.byType(MemberReviewScreen), findsOneWidget);
      expect(find.text('The server could not be reached.'), findsOneWidget);
      expect(repo.approvals, isEmpty);

      await _tapKey(tester, TestKeys.adminMemberApproveConfirm);
      expect(repo.approvals, ['member-2']);
      expect(find.byType(MemberReviewScreen), findsNothing);
      expect(find.text('Pending Member approved'), findsOneWidget);
    });

    testWidgets(
      'rejecting needs a reason, keeps it on failure, then succeeds',
      (tester) async {
        final repo = _Repository()..failingRejections = 1;
        await _pump(tester, repo, 'members');
        await _openReview(tester);

        // Reject Registration opens the reason step on the same screen rather
        // than rejecting; Confirm Rejection stays off until a reason is chosen.
        await _tapKey(tester, TestKeys.adminMemberRejectConfirm);
        expect(find.byType(MemberReviewScreen), findsOneWidget);
        expect(find.byType(BottomSheet), findsNothing);
        expect(find.byKey(TestKeys.adminMemberApproveConfirm), findsNothing);
        FilledButton confirm() => tester.widget<FilledButton>(
          find.byKey(TestKeys.adminConfirmRejection),
        );
        expect(confirm().onPressed, isNull);

        const reason = 'ID document appears expired';
        await _tapKey(tester, TestKeys.adminRejectReason(reason));
        expect(confirm().onPressed, isNotNull);

        await _tapKey(tester, TestKeys.adminConfirmRejection);
        expect(find.byType(MemberReviewScreen), findsOneWidget);
        expect(find.text('The server could not be reached.'), findsOneWidget);
        expect(repo.rejections, isEmpty);
        // The chosen reason survived the failure.
        expect(confirm().onPressed, isNotNull);

        await _tapKey(tester, TestKeys.adminConfirmRejection);
        expect(repo.rejections, [reason]);
        expect(find.byType(MemberReviewScreen), findsNothing);
        expect(find.text('Pending Member rejected'), findsOneWidget);
      },
    );

    testWidgets('back to review drops the reason step', (tester) async {
      final repo = _Repository();
      await _pump(tester, repo, 'members');
      await _openReview(tester);

      await _tapKey(tester, TestKeys.adminMemberRejectConfirm);
      await _tapKey(
        tester,
        TestKeys.adminRejectReason('ID document appears expired'),
      );
      await _tapKey(tester, TestKeys.adminRejectionBack);

      expect(find.byKey(TestKeys.adminConfirmRejection), findsNothing);
      expect(find.byKey(TestKeys.adminMemberApproveConfirm), findsOneWidget);
      // Nothing is pending any more, so leaving does not ask.
      await _tapKey(tester, TestKeys.adminMemberReviewClose);
      expect(find.byType(MemberReviewScreen), findsNothing);
      expect(repo.rejections, isEmpty);
    });

    testWidgets('leaving with a chosen reason asks first', (tester) async {
      final repo = _Repository();
      await _pump(tester, repo, 'members');
      await _openReview(tester);

      await _tapKey(tester, TestKeys.adminMemberRejectConfirm);
      await _tapKey(
        tester,
        TestKeys.adminRejectReason('ID document appears expired'),
      );

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Discard this rejection?'), findsOneWidget);
      await tester.tap(find.text('Keep editing'));
      await tester.pumpAndSettle();
      expect(find.byType(MemberReviewScreen), findsOneWidget);

      await _tapKey(tester, TestKeys.adminMemberReviewClose);
      expect(find.text('Discard this rejection?'), findsOneWidget);
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();
      expect(find.byType(MemberReviewScreen), findsNothing);
      expect(repo.rejections, isEmpty);
      expect(repo.approvals, isEmpty);
    });
  });
}
