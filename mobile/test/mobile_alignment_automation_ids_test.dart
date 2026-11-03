import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/screens/member/address_picker_screen.dart';
import 'package:renier_express/screens/member/member_onboarding_screen.dart';
import 'package:renier_express/screens/member/member_profile_screen.dart';
import 'package:renier_express/screens/member/address_form_screen.dart';
import 'package:renier_express/screens/member/saved_addresses_screen.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';
import 'package:renier_express/services/places_service.dart';

class _Repository extends BackendRepository {
  _Repository() : super(ApiClient());
  final senders = <SavedAddress>[];
  final recipients = <SavedAddress>[];

  @override
  Future<List<SavedAddress>> savedAddresses(
    String token, {
    required bool isSender,
    bool forceRefresh = false,
  }) async => isSender ? senders : recipients;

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
  Future<ResultPage<BookingSummary>> memberBookings(
    String token, {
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
  Future<AccountProfile> me(String token) async => const AccountProfile(
    id: 'member-1',
    fullName: 'Alice Member',
    email: 'member@example.test',
    contactNumber: '09171234567',
  );
}

class _Session extends SessionNotifier {
  _Session(super.repo, super.ref) {
    state = const SessionUser(
      id: 'member-1',
      fullName: 'Alice Member',
      email: 'member@example.test',
      role: UserRole.member,
      registrationStatus: RegistrationStatus.approved,
      isActive: true,
      accessToken: 'token',
      emailVerifiedAt: '2026-10-01T00:00:00Z',
    );
  }
}

Future<void> _mount(
  WidgetTester tester,
  Widget screen,
  _Repository repo,
) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 850);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        backendRepositoryProvider.overrideWithValue(repo),
        sessionProvider.overrideWith((ref) => _Session(repo, ref)),
      ],
      child: MaterialApp(home: screen),
    ),
  );
  await tester.pumpAndSettle();
}

void _expectIds(List<Key> keys) {
  for (final key in keys) {
    expect(find.byKey(key), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Semantics &&
            widget.properties.identifier == TestKeys.identifierFor(key),
      ),
      findsOneWidget,
    );
  }
}

const _dialogKeys = [
  TestKeys.savedAddressesDialogLabel,
  TestKeys.savedAddressesDialogAddress,
  TestKeys.savedAddressesDialogName,
  TestKeys.savedAddressesDialogContact,
  TestKeys.savedAddressesDialogNotes,
  TestKeys.savedAddressesDialogCancel,
  TestKeys.savedAddressesDialogSave,
];

Future<void> _enter(WidgetTester tester, Key key, String text) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.enterText(find.byKey(key), text);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    dotenv.loadFromString(
      envString: 'API_BASE_URL=https://renier-api-staging.up.railway.app',
    );
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  for (final isSender in [true, false]) {
    testWidgets(
      'saved ${isSender ? "pickup" : "recipient"} add and edit expose ids',
      (tester) async {
        final repo = _Repository();
        await _mount(tester, const SavedAddressesScreen(), repo);
        if (!isSender) {
          await tester.tap(find.text('Recipients'));
          await tester.pumpAndSettle();
        }
        _expectIds([TestKeys.savedAddressesAdd]);
        await tester.tap(find.byKey(TestKeys.savedAddressesAdd));
        await tester.pumpAndSettle();
        _expectIds(_dialogKeys);
        expect(
          find.text(isSender ? 'Your name *' : 'Recipient name *'),
          findsOneWidget,
        );
        expect(find.text('Add'), findsOneWidget);
        await tester.tap(find.byKey(TestKeys.savedAddressesDialogCancel));
        await tester.pumpAndSettle();
        expect(find.byType(AddressFormScreen), findsNothing);
        expect(repo.senders, isEmpty);
        expect(repo.recipients, isEmpty);
        await tester.tap(find.byKey(TestKeys.savedAddressesAdd));
        await tester.pumpAndSettle();
        await _enter(tester, TestKeys.savedAddressesDialogLabel, 'Home');
        await _enter(tester, TestKeys.savedAddressesDialogName, 'Alice Member');
        await _enter(
          tester,
          TestKeys.savedAddressesDialogContact,
          '09171234567',
        );
        await _enter(tester, TestKeys.savedAddressesDialogNotes, 'Green gate');
        await tester.ensureVisible(
          find.byKey(TestKeys.savedAddressesDialogAddress),
        );
        await tester.tap(find.byKey(TestKeys.savedAddressesDialogAddress));
        await tester.pumpAndSettle();
        expect(find.byType(AddressPickerScreen), findsOneWidget);
        Navigator.of(tester.element(find.byType(AddressPickerScreen))).pop(
          const AddressSelection(
            address: '123 Valero Street, Makati',
            latitude: 14.55,
            longitude: 121.02,
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(TestKeys.savedAddressesDialogSave));
        await tester.pumpAndSettle();
        final entries = isSender ? repo.senders : repo.recipients;
        expect(entries, hasLength(1));
        expect(entries.single.remarks, 'Green gate');
        await tester.tap(find.byIcon(LucideIcons.pencil));
        await tester.pumpAndSettle();
        _expectIds(_dialogKeys);
        expect(find.text('Save'), findsOneWidget);
        await _enter(tester, TestKeys.savedAddressesDialogLabel, 'Office');
        await tester.tap(find.byKey(TestKeys.savedAddressesDialogSave));
        await tester.pumpAndSettle();
        expect(entries.single.label, 'Office');
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('onboarding exposes Next, Skip and both final actions', (
    tester,
  ) async {
    await _mount(tester, const MemberOnboardingScreen(), _Repository());
    _expectIds([TestKeys.onboardingNext, TestKeys.onboardingSkip]);
    await tester.tap(find.byKey(TestKeys.onboardingNext));
    await tester.pumpAndSettle();
    _expectIds([TestKeys.onboardingNext, TestKeys.onboardingSkip]);
    await tester.tap(find.byKey(TestKeys.onboardingNext));
    await tester.pumpAndSettle();
    _expectIds([
      TestKeys.onboardingBookDelivery,
      TestKeys.onboardingExploreFirst,
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'profile Sign Out retains its existing id and opens confirmation',
    (tester) async {
      await _mount(
        tester,
        const Scaffold(body: MemberProfileScreen()),
        _Repository(),
      );
      await tester.ensureVisible(find.byKey(TestKeys.memberProfileLogout));
      await tester.pumpAndSettle();
      _expectIds([TestKeys.memberProfileLogout]);
      expect(
        TestKeys.identifierFor(TestKeys.memberProfileLogout),
        'member.profile.logout',
      );
      expect(
        find.byKey(TestKeys.memberProfileLogout).hitTestable(),
        findsOneWidget,
      );
      await tester.tap(find.byKey(TestKeys.memberProfileLogout));
      await tester.pumpAndSettle();
      expect(
        find.text('Do you want to sign out of the member app?'),
        findsOneWidget,
      );
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
