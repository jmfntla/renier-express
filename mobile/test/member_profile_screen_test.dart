import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/screens/member/member_profile_screen.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';

class _Repository extends BackendRepository {
  _Repository(this.statuses) : super(ApiClient());

  final List<String> statuses;

  @override
  Future<ResultPage<BookingSummary>> memberBookings(
    String accessToken, {
    bool forceRefresh = false,
    int? limit,
    int? offset,
    String? search,
  }) async => ResultPage(
    items: [
      for (final status in statuses)
        BookingSummary(
          id: status,
          referenceCode: 'REF-$status',
          recipientName: 'Recipient',
          pickupDate: '2026-10-02',
          deliveryDate: '2026-10-03',
          status: status,
        ),
    ],
    total: statuses.length,
    limit: statuses.length,
    offset: 0,
    hasMore: false,
  );

  @override
  Future<AccountProfile> me(String accessToken) async => const AccountProfile(
    id: 'member-1',
    fullName: 'Alice Member',
    email: 'member@example.test',
    contactNumber: '',
  );
}

class _Session extends SessionNotifier {
  _Session(super.repo, super.ref, RegistrationStatus status) {
    state = SessionUser(
      id: 'member-1',
      fullName: 'Alice Member',
      email: 'member@example.test',
      role: UserRole.member,
      registrationStatus: status,
      isActive: true,
      accessToken: 'token',
      emailVerifiedAt: '2026-10-01T00:00:00Z',
    );
  }
}

Future<void> _mount(
  WidgetTester tester,
  List<String> statuses, {
  RegistrationStatus registrationStatus = RegistrationStatus.approved,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(360, 1800);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  final repo = _Repository(statuses);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        backendRepositoryProvider.overrideWithValue(repo),
        sessionProvider.overrideWith(
          (ref) => _Session(repo, ref, registrationStatus),
        ),
      ],
      child: const MaterialApp(home: Scaffold(body: MemberProfileScreen())),
    ),
  );
  await tester.pumpAndSettle();
}

void _expectStat(WidgetTester tester, String label, String value) {
  // Scope the value to the stat's own column; multiple counters can be zero.
  final stat = find
      .ancestor(of: find.text(label), matching: find.byType(Column))
      .first;
  expect(find.descendant(of: stat, matching: find.text(value)), findsOneWidget);
}

void main() {
  testWidgets(
    'QA mix counts delivered only and keeps six open bookings active',
    (tester) async {
      await _mount(tester, [
        'delivered',
        'cancelled',
        'order_placed',
        'confirmed',
        'out_for_pickup',
        'in_transit',
        'out_for_delivery',
        'failed_attempt',
      ]);
      _expectStat(tester, 'Total Bookings', '8');
      _expectStat(tester, 'Completed', '1');
      _expectStat(tester, 'Active', '6');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('returned parcels are closed without counting as completed', (
    tester,
  ) async {
    await _mount(tester, [
      'delivered',
      'cancelled',
      'returned_to_sender',
      'failed_attempt',
      'out_for_delivery',
    ]);
    _expectStat(tester, 'Total Bookings', '5');
    _expectStat(tester, 'Completed', '1');
    _expectStat(tester, 'Active', '2');
    expect(tester.takeException(), isNull);
  });

  testWidgets('an empty booking list has zero counters', (tester) async {
    await _mount(tester, []);
    for (final label in ['Total Bookings', 'Completed', 'Active']) {
      _expectStat(tester, label, '0');
    }
    expect(tester.takeException(), isNull);
  });

  // The router's pending branch only lets a pending account reach /member and
  // /member/profile, so a Saved Addresses link would bounce straight back to
  // the Registration Submitted screen with no message (SQA BUG-004).
  testWidgets('pending member does not see Saved Addresses', (tester) async {
    await _mount(tester, [], registrationStatus: RegistrationStatus.pending);
    expect(find.byKey(TestKeys.memberProfileSavedAddresses), findsNothing);
    expect(find.text('Saved Addresses'), findsNothing);
    // The rest of Account Settings is still offered.
    expect(find.byKey(TestKeys.memberProfileEditProfile), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('approved member still sees Saved Addresses', (tester) async {
    await _mount(tester, []);
    expect(find.byKey(TestKeys.memberProfileSavedAddresses), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
