import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:renier_express/config/test_keys.dart';
import 'package:renier_express/models/app_models.dart';
import 'package:renier_express/providers/session_provider.dart';
import 'package:renier_express/screens/member/address_form_screen.dart';
import 'package:renier_express/screens/member/address_picker_screen.dart';
import 'package:renier_express/screens/member/create_booking_screen.dart';
import 'package:renier_express/screens/member/saved_addresses_screen.dart';
import 'package:renier_express/services/api_client.dart';
import 'package:renier_express/services/backend_repository.dart';
import 'package:renier_express/services/places_service.dart';
import 'package:renier_express/utils/api_exception.dart';

import 'booking_test_support.dart';

SavedAddress _address(
  String id,
  String label, {
  double lat = 14.55,
  double lng = 121.02,
}) => SavedAddress(
  id: id,
  label: label,
  personName: 'Juan Dela Cruz',
  contactNumber: '09171234567',
  address: '123 Valero Street, Makati',
  lat: lat,
  lng: lng,
);

const _pickedAddress = AddressSelection(
  address: '456 Ayala Avenue, Makati',
  latitude: 14.56,
  longitude: 121.03,
);

class _Repository extends BackendRepository {
  _Repository({this.senders = const [], this.recipients = const []})
    : super(ApiClient());

  final List<SavedAddress> senders;
  final List<SavedAddress> recipients;
  final List<SavedAddress> created = [];
  final List<SavedAddress> updated = [];
  final List<bool> refreshRequests = [];

  /// Failures still to throw from [createSavedAddress], one per call.
  int failingCreates = 0;

  @override
  Future<List<SavedAddress>> savedAddresses(
    String accessToken, {
    required bool isSender,
    bool forceRefresh = false,
  }) async {
    refreshRequests.add(forceRefresh);
    return isSender ? [...senders, ...created] : recipients;
  }

  @override
  Future<SavedAddress> createSavedAddress(
    String accessToken, {
    required SavedAddress address,
    required bool isSender,
  }) async {
    if (failingCreates > 0) {
      failingCreates--;
      throw const ApiException("Can't reach the server.");
    }
    created.add(address);
    return address;
  }

  @override
  Future<SavedAddress> updateSavedAddress(
    String accessToken, {
    required String id,
    required SavedAddress address,
    required bool isSender,
  }) async {
    updated.add(address);
    return address;
  }

  @override
  Future<BusinessSettings> businessSettings(
    String accessToken, {
    bool forceRefresh = false,
  }) async => const BusinessSettings(
    deliveryFeePhp: 100,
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
      accessToken: 'test-token',
    );
  }
}

Future<void> _pump(WidgetTester tester, Widget screen, _Repository repo) async {
  tester.view.physicalSize = const Size(600, 3200);
  tester.view.devicePixelRatio = 1;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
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

Finder _field(String label) => find.byWidgetPredicate(
  (widget) => widget is TextField && widget.decoration?.labelText == label,
);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _enter(WidgetTester tester, Finder finder, String value) async {
  await tester.ensureVisible(finder);
  await tester.enterText(finder, value);
  await tester.pumpAndSettle();
}

Future<void> _pick(
  WidgetTester tester,
  Finder field, {
  AddressSelection selection = _pickedAddress,
}) async {
  await _tap(tester, field);
  expect(find.byType(AddressPickerScreen), findsOneWidget);
  Navigator.of(tester.element(find.byType(AddressPickerScreen))).pop(selection);
  await tester.pumpAndSettle();
}

Future<void> _fillNewAddress(
  WidgetTester tester, {
  String label = 'Home',
}) async {
  await _enter(tester, _field('Label *'), label);
  await _enter(tester, _field('Your name *'), 'Juan Dela Cruz');
  await _enter(tester, _field('Your contact *'), '09171234567');
}

Future<void> _openNewPickupAddress(WidgetTester tester) async {
  final addPickup = find.byWidgetPredicate(
    (widget) =>
        widget is FloatingActionButton && widget.heroTag == 'fab_sender',
  );
  expect(addPickup.hitTestable(), findsOneWidget);
  // The button is already visible. ensureVisible can scroll its horizontal
  // TabBarView to Recipients before an icon finder is evaluated again.
  await tester.tap(addPickup);
  await tester.pumpAndSettle();
  expect(find.text('Add Pickup Location'), findsOneWidget);
  expect(_field('Your name *'), findsOneWidget);
  expect(_field('Your contact *'), findsOneWidget);
}

void main() {
  testWidgets(
    'new saved address requires a map selection and saves its coordinates',
    (tester) async {
      final repo = _Repository();
      await _pump(tester, const SavedAddressesScreen(), repo);
      await _openNewPickupAddress(tester);
      await _fillNewAddress(tester);
      expect(tester.widget<TextField>(_field('Address *')).readOnly, isTrue);
      await _tap(tester, find.widgetWithText(FilledButton, 'Add'));
      expect(
        find.text('Pick this address on the map before saving.'),
        findsOneWidget,
      );
      expect(repo.created, isEmpty);

      await _pick(
        tester,
        _field('Address *'),
        selection: const AddressSelection(
          address: '123 Valero Street, Makati',
          latitude: 0,
          longitude: 0,
        ),
      );
      await _tap(tester, find.widgetWithText(FilledButton, 'Add'));
      expect(repo.created, isEmpty);
      expect(
        find.text('Pick this address on the map before saving.'),
        findsOneWidget,
      );
      await _pick(tester, _field('Address *'));
      await _tap(tester, find.widgetWithText(FilledButton, 'Add'));
      expect(repo.created, hasLength(1));
      expect(repo.created.single.label, 'Home');
      expect(repo.created.single.address, _pickedAddress.address);
      expect(repo.created.single.lat, _pickedAddress.latitude);
      expect(repo.created.single.lng, _pickedAddress.longitude);
    },
  );

  testWidgets(
    'saved address rejects a trimmed case-insensitive label in its tab',
    (tester) async {
      final repo = _Repository(senders: [_address('home', 'Home')]);
      await _pump(tester, const SavedAddressesScreen(), repo);
      await _openNewPickupAddress(tester);
      await _fillNewAddress(tester, label: '  hOmE  ');
      await _pick(tester, _field('Address *'));
      await _tap(tester, find.widgetWithText(FilledButton, 'Add'));
      expect(
        find.text(
          'You already have an address called Home. Use a different name, such as Home, Malolos.',
        ),
        findsOneWidget,
      );
      expect(repo.created, isEmpty);
    },
  );

  testWidgets('same label in another tab is allowed', (tester) async {
    final repo = _Repository(recipients: [_address('recipient-home', 'Home')]);
    await _pump(tester, const SavedAddressesScreen(), repo);
    await _openNewPickupAddress(tester);
    await _fillNewAddress(tester);
    await _pick(tester, _field('Address *'));
    await _tap(tester, find.widgetWithText(FilledButton, 'Add'));
    expect(repo.created.single.label, 'Home');
  });

  testWidgets('editing keeps coordinates and allows the address own label', (
    tester,
  ) async {
    final existing = _address('home', 'Home');
    final repo = _Repository(senders: [existing]);
    await _pump(tester, const SavedAddressesScreen(), repo);
    await _tap(tester, find.byIcon(LucideIcons.pencil).first);
    await _enter(tester, _field('Label *'), ' HOME ');
    await _tap(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(repo.updated.single.id, existing.id);
    expect(repo.updated.single.lat, existing.lat);
    expect(repo.updated.single.lng, existing.lng);
    expect(repo.updated.single.address, existing.address);
  });

  testWidgets('editing rejects a different address label', (tester) async {
    final repo = _Repository(
      senders: [_address('home', 'Home'), _address('office', 'Office')],
    );
    await _pump(tester, const SavedAddressesScreen(), repo);
    await _tap(tester, find.byIcon(LucideIcons.pencil).first);
    await _enter(tester, _field('Label *'), ' office ');
    await _tap(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(
      find.textContaining('You already have an address called Office.'),
      findsOneWidget,
    );
    expect(repo.updated, isEmpty);
  });

  testWidgets('editing an address with zero coordinates requires repicking', (
    tester,
  ) async {
    final repo = _Repository(
      senders: [_address('home', 'Home', lat: 0, lng: 0)],
    );
    await _pump(tester, const SavedAddressesScreen(), repo);
    await _tap(tester, find.byIcon(LucideIcons.pencil).first);
    await _tap(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(
      find.text('Pick this address on the map before saving.'),
      findsOneWidget,
    );
    expect(repo.updated, isEmpty);
    await _pick(tester, _field('Address *'));
    await _tap(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(repo.updated.single.lat, _pickedAddress.latitude);
    expect(repo.updated.single.lng, _pickedAddress.longitude);
  });

  testWidgets('booking shows preselected pickup and opens its change chooser', (
    tester,
  ) async {
    final home = _address('home', 'Home');
    final office = _address('office', 'Office');
    final repo = _Repository(senders: [office, home]);
    await _pump(tester, const CreateBookingScreen(), repo);
    expect(find.text('Preselected: Home - Change'), findsOneWidget);
    expect(find.text('Default'), findsNothing);
    expect(repo.refreshRequests, [true, true]);
    await _tap(tester, find.text('Preselected: Home - Change'));
    expect(find.text('Office'), findsOneWidget);
    await _tap(tester, find.text('Office'));
    expect(find.text('Preselected: Home - Change'), findsNothing);
    expect(find.text('Office - Change'), findsOneWidget);
    expect(repo.refreshRequests, [true, true]);
  });

  testWidgets(
    'booking labels required and optional inputs and preserves hints and keys',
    (tester) async {
      await _pump(tester, const CreateBookingScreen(), _Repository());
      expect(find.text('* Required'), findsOneWidget);
      for (final label in [
        'Sender Name *',
        'Sender Phone *',
        'Pickup Address *',
        'Recipient Name *',
        'Recipient Phone *',
        'Delivery Address *',
      ]) {
        expect(find.text(label), findsOneWidget);
      }
      expect(find.text('Remarks (optional)'), findsOneWidget);
      final name = find.descendant(
        of: find.byKey(TestKeys.bookingRecipientName),
        matching: find.byType(TextField),
      );
      expect(
        tester.widget<TextField>(name).decoration?.hintText,
        'Maria Santos',
      );
      await reachBookingParcel(tester);
      expect(find.text('Item Description *'), findsOneWidget);
      for (final label in [
        'Length (cm) *',
        'Width (cm) *',
        'Height (cm) *',
        'Weight (kg) *',
        'Handling notes (optional)',
      ]) {
        expect(_field(label), findsOneWidget);
        expect(
          tester
              .widget<TextField>(_field(label))
              .decoration
              ?.floatingLabelBehavior,
          FloatingLabelBehavior.always,
        );
      }

      await _tap(
        tester,
        find.widgetWithText(SwitchListTile, 'Cash on Delivery'),
      );
      expect(find.text('Item Amount to Collect *'), findsOneWidget);
      await enterBooking(tester, TestKeys.bookingCodAmount, '250');
      await fillBookingParcel(tester);
      await tapBooking(tester, TestKeys.bookingNext);
      expect(find.text('Preferred Time Window (optional)'), findsOneWidget);
      final date = find.descendant(
        of: find.byKey(TestKeys.bookingPickupDate),
        matching: find.byType(Text),
      );
      final texts = tester.widgetList<Text>(date).map((text) => text.data);
      expect(
        texts.any(
          (value) => RegExp(r'^[A-Z][a-z]{2} \d{1,2}$').hasMatch(value ?? ''),
        ),
        isTrue,
      );
    },
  );

  testWidgets('booking save requires a unique nonempty label', (tester) async {
    final repo = _Repository(senders: [_address('home', 'Home')]);
    await _pump(tester, const CreateBookingScreen(), repo);
    await _pick(tester, find.byKey(TestKeys.bookingPickupAddress));
    await _tap(
      tester,
      find.widgetWithText(OutlinedButton, 'Save Sender Address'),
    );
    await _enter(tester, _field('Label *'), ' home ');
    await _tap(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(
      find.textContaining('You already have an address called Home.'),
      findsOneWidget,
    );
    expect(repo.created, isEmpty);
    await _enter(tester, _field('Label *'), '');
    await _tap(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(find.text('Label is required'), findsOneWidget);
    await _enter(tester, _field('Label *'), 'Home, Malolos');
    await _tap(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(repo.created.single.label, 'Home, Malolos');
    expect(repo.created.single.lat, _pickedAddress.latitude);
  });

  testWidgets('saved address outside the service area is refused', (
    tester,
  ) async {
    final repo = _Repository();
    await _pump(tester, const SavedAddressesScreen(), repo);
    await _openNewPickupAddress(tester);
    await _fillNewAddress(tester);
    // Cebu City: a real street address, far outside every coverage area.
    await _pick(
      tester,
      _field('Address *'),
      selection: const AddressSelection(
        address: 'Osmena Boulevard, Cebu City',
        latitude: 10.2966,
        longitude: 123.8974,
      ),
    );
    await _tap(tester, find.widgetWithText(FilledButton, 'Add'));
    expect(find.textContaining('not covered by Renier Express'), findsOneWidget);
    expect(repo.created, isEmpty);

    await _pick(tester, _field('Address *'));
    expect(find.text('Inside the Renier Express service area'), findsOneWidget);
    await _tap(tester, find.widgetWithText(FilledButton, 'Add'));
    expect(repo.created, hasLength(1));
  });

  testWidgets('a failed save keeps the form open with the input intact', (
    tester,
  ) async {
    final repo = _Repository()..failingCreates = 1;
    await _pump(tester, const SavedAddressesScreen(), repo);
    await _openNewPickupAddress(tester);
    await _fillNewAddress(tester);
    await _pick(tester, _field('Address *'));
    await _tap(tester, find.widgetWithText(FilledButton, 'Add'));

    expect(find.byType(AddressFormScreen), findsOneWidget);
    expect(find.text("Can't reach the server."), findsOneWidget);
    expect(
      tester.widget<TextField>(_field('Your name *')).controller!.text,
      'Juan Dela Cruz',
    );
    expect(repo.created, isEmpty);

    await _tap(tester, find.widgetWithText(FilledButton, 'Add'));
    expect(find.byType(AddressFormScreen), findsNothing);
    expect(repo.created.single.label, 'Home');
    expect(find.text('Home saved.'), findsOneWidget);
  });

  testWidgets('an empty field scrolled out of view still blocks saving', (
    tester,
  ) async {
    final repo = _Repository();
    await _pump(tester, const SavedAddressesScreen(), repo);
    await _openNewPickupAddress(tester);
    await _enter(tester, _field('Your name *'), 'Juan Dela Cruz');
    await _enter(tester, _field('Your contact *'), '09171234567');
    await _pick(tester, _field('Address *'));

    // A phone-sized screen, scrolled back to the top: the empty Label field
    // at the bottom is now far out of view.
    tester.view.physicalSize = const Size(360, 400);
    await tester.pumpAndSettle();
    await tester.drag(
      find.descendant(
        of: find.byType(AddressFormScreen),
        matching: find.byType(Scrollable),
      ).first,
      const Offset(0, 3000),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(TestKeys.savedAddressesDialogSave));
    await tester.pumpAndSettle();

    expect(repo.created, isEmpty);
    expect(find.byType(AddressFormScreen), findsOneWidget);
    // Scrolled down to the field that stopped the save.
    expect(find.text('Label is required'), findsOneWidget);
  });

  testWidgets('leaving with unsaved input asks before discarding it', (
    tester,
  ) async {
    final repo = _Repository();
    await _pump(tester, const SavedAddressesScreen(), repo);
    await _openNewPickupAddress(tester);
    await _enter(tester, _field('Label *'), 'Home');

    await _tap(tester, find.byKey(TestKeys.savedAddressesDialogCancel));
    expect(find.text('Discard this address?'), findsOneWidget);
    await _tap(tester, find.text('Keep editing'));
    expect(find.byType(AddressFormScreen), findsOneWidget);
    expect(
      tester.widget<TextField>(_field('Label *')).controller!.text,
      'Home',
    );

    // System back takes the same route as the close button.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Discard this address?'), findsOneWidget);
    await _tap(tester, find.text('Discard'));
    expect(find.byType(AddressFormScreen), findsNothing);
    expect(repo.created, isEmpty);
  });

  testWidgets('pickup label suggestions skip labels already in use', (
    tester,
  ) async {
    final repo = _Repository(senders: [_address('home', 'Home')]);
    await _pump(tester, const SavedAddressesScreen(), repo);
    await _openNewPickupAddress(tester);
    expect(find.widgetWithText(ChoiceChip, 'Home'), findsNothing);
    await _tap(tester, find.widgetWithText(ChoiceChip, 'Office'));
    expect(
      tester.widget<TextField>(_field('Label *')).controller!.text,
      'Office',
    );
  });

  testWidgets('deleting a saved address asks first', (tester) async {
    final repo = _DeletingRepository(senders: [_address('home', 'Home')]);
    await _pump(tester, const SavedAddressesScreen(), repo);
    await _tap(tester, find.byKey(TestKeys.savedAddressDelete('home')));
    expect(find.text('Delete Home?'), findsOneWidget);
    await _tap(tester, find.text('Cancel'));
    expect(repo.deleted, isEmpty);
    await _tap(tester, find.byKey(TestKeys.savedAddressDelete('home')));
    await _tap(tester, find.widgetWithText(ElevatedButton, 'Delete'));
    expect(repo.deleted, ['home']);
  });

  testWidgets('booking picker adds a new pickup and fills it into the booking', (
    tester,
  ) async {
    final repo = _Repository(senders: [_address('office', 'Office')]);
    await _pump(tester, const CreateBookingScreen(), repo);
    await _tap(tester, find.text('Preselected: Office - Change'));
    await _tap(tester, find.byKey(TestKeys.bookingSavedAddressAddNew));
    expect(find.byType(AddressFormScreen), findsOneWidget);
    expect(find.text('Add Pickup Location'), findsOneWidget);

    await _fillNewAddress(tester, label: 'Warehouse');
    await _pick(tester, _field('Address *'));
    await _tap(tester, find.widgetWithText(FilledButton, 'Add'));

    expect(find.byType(AddressFormScreen), findsNothing);
    expect(repo.created.single.label, 'Warehouse');
    expect(find.text('Warehouse - Change'), findsOneWidget);
    expect(find.text(_pickedAddress.address), findsWidgets);
  });
}

class _DeletingRepository extends _Repository {
  _DeletingRepository({super.senders});

  final List<String> deleted = [];

  @override
  Future<void> deleteSavedAddress(String accessToken, String id) async {
    deleted.add(id);
  }
}
