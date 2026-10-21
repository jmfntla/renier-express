import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/screens/admin/admin_create_order_screen.dart';
import 'package:renier_express/screens/admin/admin_profile_screen.dart';
import 'package:renier_express/screens/auth/forgot_password_screen.dart';
import 'package:renier_express/screens/auth/register_screen.dart';
import 'package:renier_express/screens/auth/verify_email_screen.dart';
import 'package:renier_express/screens/common/account_settings_screens.dart';
import 'package:renier_express/screens/member/create_booking_screen.dart';
import 'package:renier_express/screens/member/saved_addresses_screen.dart';
import 'package:renier_express/screens/rider/delivery_pod_screen.dart';
import 'package:renier_express/screens/rider/pickup_proof_screen.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';
import 'package:renier_express/widgets/app_ui.dart';

class _CopyRepository extends BackendRepository {
  _CopyRepository() : super(ApiClient());

  @override
  Future<AccountProfile> me(String accessToken) async => const AccountProfile(
    id: 'user-1',
    fullName: 'Test User',
    email: 'test@example.com',
    contactNumber: '09171234567',
  );

  @override
  Future<List<SavedAddress>> savedAddresses(
    String accessToken, {
    required bool isSender,
    bool forceRefresh = false,
  }) async => [];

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
  Future<BookingDetail> bookingDetail(
    String accessToken,
    String bookingId, {
    bool forceRefresh = false,
  }) async => const BookingDetail(
    id: 'order-1',
    referenceCode: 'RE-1',
    recipientName: 'Maria Santos',
    recipientContact: '09171234567',
    pickupAddress: 'Makati City',
    pickupLatitude: 0,
    pickupLongitude: 0,
    dropoffAddress: 'Malolos',
    dropoffLatitude: 0,
    dropoffLongitude: 0,
    pickupDate: '2026-10-04',
    deliveryDate: '2026-10-05',
    status: 'out_for_delivery',
    itemDescription: 'Boxed cars',
    history: [],
    paymentOnDelivery: true,
    paymentStatus: 'paid',
    codAmount: 2500,
    deliveryFeeAmount: 100,
    totalCollectionAmount: 2600,
  );
}

class _CopySession extends SessionNotifier {
  _CopySession(super.repo, super.ref) {
    state = const SessionUser(
      id: 'user-1',
      email: 'test@example.com',
      fullName: 'Test User',
      role: UserRole.admin,
      registrationStatus: RegistrationStatus.approved,
      isActive: true,
      accessToken: 'fake-token',
      contactNumber: '09171234567',
      emailVerifiedAt: '2026-10-01T00:00:00Z',
    );
  }
}

/// Pumps a fixed budget rather than waiting for a settled frame.
///
/// [DeliveryPodScreen] starts a `Timer.periodic` for a COD order
/// (`_startGpsTracking`), and a live timer means `pumpAndSettle` never settles
/// - it times out after its own deadline instead of failing on the copy under
/// test.
Future<void> _pumpFrames(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

Future<void> _pump(
  WidgetTester tester,
  Widget screen, {
  bool settle = true,
}) async {
  tester.view.physicalSize = const Size(600, 3200);
  tester.view.devicePixelRatio = 1;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
  final repo = _CopyRepository();
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => Scaffold(body: screen),
      ),
      GoRoute(path: '/login', builder: (_, _) => const SizedBox()),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        backendRepositoryProvider.overrideWithValue(repo),
        sessionProvider.overrideWith((ref) => _CopySession(repo, ref)),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await _pumpFrames(tester);
  }
}

// Target the field's stable label; helper copy must never identify the field.
bool _hasFieldLabel(Widget widget, String label) =>
    widget is TextField && widget.decoration?.labelText == label;

Finder _field(String label) =>
    find.byWidgetPredicate((w) => _hasFieldLabel(w, label));

// Remarks has no key or in-field label; it is the only unkeyed two-line input.
// The keyed handling-notes input must not be mistaken for Remarks.
bool _isUnkeyedFormField(Widget widget) =>
    widget is TextFormField && widget.key == null;

// Inspect the rendered input because TextFormField does not expose maxLines.
bool _isTwoLineTextField(Widget widget) =>
    widget is TextField && widget.maxLines == 2;

Finder _keyedTextField(Key key) =>
    find.descendant(of: find.byKey(key), matching: find.byType(TextField));

// Exclude page headers when checking the text beside account form fields.
List<String?> _cardText(WidgetTester tester, String label) => tester
    .widgetList<Text>(
      find.descendant(
        of: find.widgetWithText(SurfaceCard, label),
        matching: find.byType(Text),
      ),
    )
    .map((w) => w.data)
    .toList();

void main() {
  // DeliveryPodScreen awaits the POD photo draft store while it loads, and the
  // store calls SharedPreferences.getInstance(). Without the mock that channel
  // has no implementation, the detail future ends in an error, and the screen
  // shows "Unable to load delivery" instead of the copy under test.
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('RegisterScreen keeps email label without helper narration', (
    tester,
  ) async {
    await _pump(tester, const RegisterScreen());
    expect(find.text('Email *'), findsOneWidget);
    final email = find.descendant(
      of: find.byKey(TestKeys.registerEmail),
      matching: find.byType(TextField),
    );
    expect(tester.widget<TextField>(email).decoration?.helperText, isNull);
    expect(find.text('11 digits, starting with 09'), findsOneWidget);
  });

  testWidgets('ForgotPasswordScreen keeps the registered email constraint', (
    tester,
  ) async {
    await _pump(tester, const ForgotPasswordScreen());
    expect(find.text('Email'), findsOneWidget);
    final email = find.descendant(
      of: find.byKey(TestKeys.forgotPasswordEmail),
      matching: find.byType(TextField),
    );
    expect(
      tester.widget<TextField>(email).decoration?.helperText,
      'Registered email',
    );
  });

  testWidgets('VerifyEmailScreen keeps the code destination', (tester) async {
    await _pump(tester, const VerifyEmailScreen());
    expect(find.text('6-digit code'), findsOneWidget);
    expect(find.text('6-digit code sent to test@example.com'), findsOneWidget);
  });

  testWidgets('EditProfileScreen keeps field labels without field notes', (
    tester,
  ) async {
    await _pump(tester, const EditProfileScreen());
    expect(find.text('Your details'), findsOneWidget);
    expect(
      _cardText(tester, 'Contact number'),
      unorderedEquals([
        'Full name',
        'Juan Dela Cruz',
        'Contact number',
        '09171234567',
      ]),
    );
  });

  testWidgets('ChangeEmailScreen keeps password label without justification', (
    tester,
  ) async {
    await _pump(tester, const ChangeEmailScreen());
    expect(find.text('New email'), findsOneWidget);
    expect(
      _cardText(tester, 'Current password'),
      unorderedEquals([
        'New email',
        'juan.delacruz@gmail.com',
        'Current password',
        'The password you sign in with',
      ]),
    );
  });

  testWidgets('ChangePasswordScreen keeps composition rules by new password', (
    tester,
  ) async {
    await _pump(tester, const ChangePasswordScreen());
    expect(find.text('New password'), findsOneWidget);
    expect(
      find.text('Uppercase, lowercase, number, special character'),
      findsOneWidget,
    );
  });

  testWidgets(
    'SavedAddressesScreen labels required fields and keeps map picker',
    (tester) async {
      await _pump(tester, const SavedAddressesScreen());
      await tester.tap(find.byIcon(Icons.add).first);
      await tester.pumpAndSettle();
      expect(find.text('Label *'), findsOneWidget);
      expect(
        tester.widget<TextField>(_field('Label *')).decoration?.helperText,
        isNull,
      );
      expect(
        tester.widget<TextField>(_field('Address *')).decoration?.helperText,
        isNull,
      );
    },
  );

  testWidgets(
    'AdminCreateOrderScreen keeps address constraints without COD narration',
    (tester) async {
      await _pump(tester, const AdminCreateOrderScreen());
      expect(find.text('Sender'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(_field('Sender Contact'))
            .decoration
            ?.helperText,
        isNull,
      );
      expect(
        tester
            .widget<TextField>(_field('Dropoff Address'))
            .decoration
            ?.helperText,
        'Different from pickup address',
      );
      expect(
        find.text('Rider collects item amount from recipient'),
        findsNothing,
      );
      await tester.tap(find.widgetWithText(SwitchListTile, 'Cash on Delivery'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextField>(_field('Item Amount to Collect'))
            .decoration
            ?.helperText,
        'Excludes delivery fee; max PHP 1,000,000',
      );
    },
  );

  testWidgets('CreateBookingScreen drops field example hints', (tester) async {
    await _pump(tester, const CreateBookingScreen());
    expect(find.text('Remarks (optional)'), findsOneWidget);
    expect(find.text('Item Description *'), findsOneWidget);
    expect(find.text('Special Handling (optional)'), findsOneWidget);
    final remarks = find.descendant(
      of: find.byWidgetPredicate(_isUnkeyedFormField),
      matching: find.byWidgetPredicate(_isTwoLineTextField),
    );
    for (final field in [
      remarks,
      _keyedTextField(TestKeys.bookingItemDescription),
      _keyedTextField(TestKeys.bookingHandlingNotes),
    ]) {
      expect(field, findsOneWidget);
      expect(tester.widget<TextField>(field).decoration?.hintText, isNull);
    }
  });

  testWidgets(
    'CreateBookingScreen keeps the map affordance without an example address',
    (tester) async {
      await _pump(tester, const CreateBookingScreen());
      for (final key in [
        TestKeys.bookingPickupAddress,
        TestKeys.bookingDropoffAddress,
      ]) {
        final decorator = find.descendant(
          of: find.byKey(key),
          matching: find.byType(InputDecorator),
        );
        expect(decorator, findsOneWidget);
        final field = tester.widget<InputDecorator>(decorator);
        expect(field.isEmpty, isTrue);
        expect(field.decoration.hintText, 'Tap to pick on the map');
        expect(
          find.descendant(
            of: decorator,
            matching: find.text('Tap to pick on the map'),
          ),
          findsOneWidget,
        );
      }
    },
  );

  testWidgets(
    'CreateBookingScreen states the dimension rule only through validation',
    (tester) async {
      await _pump(tester, const CreateBookingScreen());
      expect(find.text('Parcel Size & Weight'), findsOneWidget);
      expect(find.text('Enter all three, or clear them all'), findsNothing);
      final length = find.byKey(TestKeys.bookingItemLength);
      await tester.ensureVisible(length);
      await tester.pumpAndSettle();
      await tester.enterText(length, '30');
      await tester.pumpAndSettle();
      expect(find.text('Enter all three, or clear them all'), findsOneWidget);
      expect(find.text('All three dimensions or none'), findsNothing);
    },
  );

  testWidgets('DeliveryPodScreen keeps paid amount requirement and shortfall', (
    tester,
  ) async {
    await _pump(
      tester,
      const DeliveryPodScreen(orderId: 'order-1', stopId: 'stop-1'),
      settle: false,
    );
    expect(find.text('POD Details'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(_field('Amount Collected'))
          .decoration
          ?.helperText,
      'Required when marked Paid',
    );
    await tester.ensureVisible(_field('Amount Collected'));
    await tester.enterText(_field('Amount Collected'), '2500');
    await _pumpFrames(tester);
    expect(find.text('Reason for short payment'), findsOneWidget);
    expect(
      tester
          .widget<TextField>(_field('Reason for short payment'))
          .decoration
          ?.helperText,
      'Shortfall: PHP 100.00',
    );
    await tester.ensureVisible(find.text('Unpaid'));
    await tester.tap(find.text('Unpaid'));
    await _pumpFrames(tester);
    expect(
      tester
          .widget<TextField>(_field('Amount Collected'))
          .decoration
          ?.helperText,
      'Optional when no payment collected',
    );
  });

  testWidgets('PickupProofScreen keeps photo requirement by capture control', (
    tester,
  ) async {
    await _pump(
      tester,
      const PickupProofScreen(orderId: 'order-1', stopId: 'stop-1'),
    );
    expect(find.text('Capture a clear pickup photo'), findsOneWidget);
    expect(find.text('Pickup photo required'), findsOneWidget);
  });

  testWidgets('AdminProfileScreen keeps capacity label without explanation', (
    tester,
  ) async {
    await _pump(tester, const AdminProfileScreen());
    await tester.ensureVisible(find.byKey(TestKeys.adminProfileCapacity));
    await tester.tap(find.byKey(TestKeys.adminProfileCapacity));
    await tester.pumpAndSettle();
    expect(find.text('Max stops / day'), findsOneWidget);
    final text = tester
        .widgetList<Text>(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(Text),
          ),
        )
        .map((w) => w.data);
    expect(
      text,
      unorderedEquals([
        'Daily Capacity',
        'Max stops / day',
        'stops',
        'Cancel',
        'Save',
      ]),
    );
  });
}
