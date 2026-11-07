import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/design_tokens.dart';
import '../../config/maps_config.dart';
import '../../config/runtime_env.dart';
import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../services/places_service.dart';
import '../../utils/coverage_zone.dart';
import '../../utils/error_messages.dart';
import '../../utils/date_display.dart';
import '../../utils/philippine_time.dart';
import '../../utils/validators.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/form_scroll.dart';
import '../../widgets/booking_steps/booking_step_header.dart';
import '../../widgets/booking_steps/booking_stage_scaffold.dart';
import '../../widgets/booking_steps/booking_review_section.dart';
import '../../widgets/booking_steps/parcel_measurements.dart';
import 'address_form_screen.dart';
import 'address_picker_screen.dart';

class CreateBookingScreen extends ConsumerStatefulWidget {
  const CreateBookingScreen({super.key});

  @override
  ConsumerState<CreateBookingScreen> createState() =>
      _CreateBookingScreenState();
}

class _CreateBookingScreenState extends ConsumerState<CreateBookingScreen> {
  double _flatDeliveryFeePhp = 100;
  String _cutoffTime = '20:00';
  bool _isPastCutoff = false;
  DateTime? _serverEarliestPickupDate;

  static const _stepTitles = ['Addresses', 'Parcel', 'Schedule', 'Review'];
  final _formKeys = List.generate(3, (_) => GlobalKey<FormState>());
  final _scrollControllers = List.generate(4, (_) => ScrollController());
  int _step = 0;
  bool _editingFromReview = false;
  final _pickupAddressController = TextEditingController();
  final _dropoffAddressController = TextEditingController();
  final _senderNameController = TextEditingController();
  final _senderContactController = TextEditingController();
  final _recipientNameController = TextEditingController();
  final _recipientContactController = TextEditingController();
  final _itemDescriptionController = TextEditingController();
  final _itemLengthController = TextEditingController();
  final _itemWidthController = TextEditingController();
  final _itemHeightController = TextEditingController();
  WeightUnit _weightUnit = WeightUnit.kg;
  final _itemWeightController = TextEditingController();
  final _handlingNotesController = TextEditingController();
  final _codAmountController = TextEditingController();
  final _remarksController = TextEditingController();

  bool _isFragile = false;
  bool _keepUpright = false;

  double _pickupLat = MapsConfig.fallbackPickup.latitude;
  double _pickupLng = MapsConfig.fallbackPickup.longitude;
  double _dropoffLat = MapsConfig.fallbackDropoff.latitude;
  double _dropoffLng = MapsConfig.fallbackDropoff.longitude;
  late DateTime _pickupDate;
  late DateTime _deliveryDate;
  TimeWindowPreference? _timeWindowPreference = TimeWindowPreference.morning;
  bool _isSubmitting = false;
  bool _isIntraday = false;

  /// The server's own reason for turning down the last same-day request, kept
  /// so the member reads why instead of a generic "unavailable" line. Cleared
  /// when they switch the toggle back on, because a rider moving into range or
  /// a different pickup address changes the answer.
  String? _intradayRefusalReason;
  bool _paymentOnDelivery = false;
  String? _pickupCoverageError;
  String? _dropoffCoverageError;

  /// Set when the pickup and delivery addresses resolve to one place. Kept in
  /// state rather than computed inside a single field's validator because
  /// either address can create the clash, so changing either one has to be
  /// able to clear it.
  String? _sameAddressError;

  List<SavedAddress> _senderAddresses = [];
  List<SavedAddress> _recipientAddresses = [];
  SavedAddress? _selectedSenderAddress;
  String? _preselectedPickupLabel;
  SavedAddress? _selectedRecipientAddress;

  bool get _isTestMode => RuntimeEnv.env == 'test';

  String? get _userId => ref.read(sessionProvider)?.id;
  String? get _token => ref.read(sessionProvider)?.accessToken;

  String get _cutoffLabel {
    final parts = _cutoffTime.split(':');
    final hour = int.tryParse(parts.first) ?? 20;
    final minute = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    return formatPhilippineCalendarDate(
      DateTime(2000, 1, 1, hour, minute),
      'h:mm a',
    );
  }

  DateTime get _earliestPickupDate {
    final today = philippineToday();
    if (_isTestMode && _intradayRefusalReason == null) {
      return today;
    }
    // The backend computes the cutoff-aware earliest bookable pickup date
    // (tomorrow before the daily cutoff, the day after once it has passed).
    final fallback = addPhilippineDays(today, 1);
    final server = _serverEarliestPickupDate;
    if (server != null && server.isAfter(fallback)) {
      return server;
    }
    return fallback;
  }

  @override
  void initState() {
    super.initState();
    final today = philippineToday();
    _pickupDate = _isTestMode ? today : addPhilippineDays(today, 1);
    _deliveryDate = _isTestMode ? today : addPhilippineDays(today, 2);
    _loadSavedAddresses(forceRefresh: true);
    _loadDeliveryFee();
    _prefillSenderFromSession();
  }

  Future<void> _loadDeliveryFee() async {
    final token = _token;
    if (token == null || token.isEmpty) {
      return;
    }
    try {
      final settings = await ref
          .read(backendRepositoryProvider)
          .businessSettings(token);
      if (mounted) {
        setState(() {
          _flatDeliveryFeePhp = settings.deliveryFeePhp;
          _cutoffTime = settings.cutoffTime;
          _isPastCutoff = settings.isPastCutoff;
          _serverEarliestPickupDate = _parseDateKey(
            settings.earliestBookablePickupDate,
          );
          _applyEarliestPickupDate();
        });
      }
    } catch (_) {
      // Fall back to the default fee if settings cannot be loaded.
    }
  }

  static DateTime? _parseDateKey(String? dateKey) {
    if (dateKey == null || dateKey.length < 10) {
      return null;
    }
    final parts = dateKey.substring(0, 10).split('-');
    if (parts.length != 3) {
      return null;
    }
    final year = int.tryParse(parts[0]);
    final month = int.tryParse(parts[1]);
    final day = int.tryParse(parts[2]);
    if (year == null || month == null || day == null) {
      return null;
    }
    return DateTime(year, month, day);
  }

  /// Bumps the selected dates forward when the cutoff pushed the earliest
  /// bookable pickup date past the current selection.
  void _applyEarliestPickupDate() {
    if (_isIntraday) {
      return;
    }
    final earliest = _earliestPickupDate;
    if (_pickupDate.isBefore(earliest)) {
      _pickupDate = earliest;
    }
    if (_deliveryDate.isBefore(_pickupDate)) {
      _deliveryDate = addPhilippineDays(_pickupDate, 1);
    }
  }

  void _prefillSenderFromSession() {
    final session = ref.read(sessionProvider);
    if (session != null) {
      _senderNameController.text = session.fullName;
      _senderContactController.text = session.contactNumber ?? '';
    }
  }

  Future<void> _loadSavedAddresses({bool forceRefresh = false}) async {
    final token = _token;
    if (token == null || token.isEmpty) return;

    try {
      final repo = ref.read(backendRepositoryProvider);
      final sender = await repo.savedAddresses(
        token,
        isSender: true,
        forceRefresh: forceRefresh,
      );
      final recipient = await repo.savedAddresses(
        token,
        isSender: false,
        forceRefresh: forceRefresh,
      );
      if (mounted) {
        setState(() {
          _senderAddresses = sender;
          _recipientAddresses = recipient;
        });
        _preselectSenderAddress();
      }
    } catch (_) {
      // Saved addresses are optional convenience; silently ignore errors.
    }
  }

  /// Preselect a saved pickup only while the member has not chosen one.
  void _preselectSenderAddress() {
    if (_senderAddresses.isEmpty ||
        _pickupAddressController.text.trim().isNotEmpty) {
      return;
    }
    final address = _senderAddresses.firstWhere(
      (a) => a.label.toLowerCase().contains('home'),
      orElse: () => _senderAddresses.first,
    );
    _applySavedAddress(address, isSender: true);
    setState(() => _preselectedPickupLabel = address.label);
  }

  @override
  void dispose() {
    _pickupAddressController.dispose();
    _dropoffAddressController.dispose();
    _senderNameController.dispose();
    _senderContactController.dispose();
    _recipientNameController.dispose();
    _recipientContactController.dispose();
    _itemDescriptionController.dispose();
    _itemLengthController.dispose();
    _itemWidthController.dispose();
    _itemHeightController.dispose();
    _itemWeightController.dispose();
    _handlingNotesController.dispose();
    _codAmountController.dispose();
    _remarksController.dispose();
    for (final controller in _scrollControllers) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _waitForFrame() {
    final completer = Completer<void>();
    WidgetsBinding.instance.addPostFrameCallback((_) => completer.complete());
    return completer.future;
  }

  Future<void> _pickPickupDate() async {
    if (_isIntraday) {
      return;
    }

    final picked = await showDatePicker(
      context: context,
      initialDate: _pickupDate,
      firstDate: _earliestPickupDate,
      lastDate: addPhilippineDays(philippineToday(), 90),
    );
    if (picked == null) {
      return;
    }

    setState(() {
      _pickupDate = picked;
      if (_deliveryDate.isBefore(_pickupDate)) {
        _deliveryDate = _pickupDate.add(const Duration(days: 1));
      }
    });
  }

  Future<void> _pickDeliveryDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _deliveryDate,
      firstDate: _pickupDate,
      lastDate: addPhilippineDays(philippineToday(), 90),
    );
    if (picked == null) {
      return;
    }

    setState(() => _deliveryDate = picked);
  }

  Future<void> _selectAddress({required bool pickup}) async {
    final controller = pickup
        ? _pickupAddressController
        : _dropoffAddressController;
    final selection = await Navigator.of(context).push<AddressSelection>(
      MaterialPageRoute(
        builder: (context) => AddressPickerScreen(
          title: pickup ? 'Pickup Address' : 'Delivery Address',
          initialAddress: controller.text,
          initialLatitude: pickup ? _pickupLat : _dropoffLat,
          initialLongitude: pickup ? _pickupLng : _dropoffLng,
        ),
      ),
    );

    if (selection == null || !mounted) {
      return;
    }

    setState(() {
      controller.text = selection.address;
      if (pickup) {
        _preselectedPickupLabel = null;
        _pickupLat = selection.latitude;
        _pickupLng = selection.longitude;
        _selectedSenderAddress = _findMatchingSavedAddress(isSender: true);
      } else {
        _dropoffLat = selection.latitude;
        _dropoffLng = selection.longitude;
        _selectedRecipientAddress = _findMatchingSavedAddress(isSender: false);
      }
      _recomputeAddressErrors();
    });

    // One address can fail coverage and clash with the other at the same time.
    // The clash is the one the member has to resolve first, because a parcel
    // that goes nowhere is not a parcel a different pin fixes.
    final blockingError =
        _sameAddressError ??
        (pickup ? _pickupCoverageError : _dropoffCoverageError);
    if (blockingError != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(blockingError)));
    }
  }

  /// Re-derives both coverage errors and the same-address error from the
  /// current addresses. Every path that changes an address calls this, so the
  /// two fields can never disagree about whether they name the same place.
  void _recomputeAddressErrors() {
    _pickupCoverageError = _coverageErrorFor(
      _pickupAddressController.text,
      _pickupLat,
      _pickupLng,
    );
    _dropoffCoverageError = _coverageErrorFor(
      _dropoffAddressController.text,
      _dropoffLat,
      _dropoffLng,
    );
    _sameAddressError = _sameAddressErrorFor();
  }

  /// A booking whose pickup and delivery are one place is a rider handing the
  /// parcel back to the sender. The backend refuses it too; catching it here
  /// means the member finds out while the form is still open rather than after
  /// the submit round trip.
  String? _sameAddressErrorFor() {
    final pickup = _pickupAddressController.text;
    final dropoff = _dropoffAddressController.text;
    if (pickup.trim().isEmpty || dropoff.trim().isEmpty) {
      return null;
    }
    if (!isSameBookingLocation(
      pickupAddress: pickup,
      pickupLat: _pickupLat,
      pickupLng: _pickupLng,
      dropoffAddress: dropoff,
      dropoffLat: _dropoffLat,
      dropoffLng: _dropoffLng,
    )) {
      return null;
    }
    return '$sameAddressMessage Pick a different delivery address.';
  }

  void _applySavedAddress(SavedAddress address, {required bool isSender}) {
    setState(() {
      if (isSender) {
        _preselectedPickupLabel = null;
        _senderNameController.text = address.personName;
        _senderContactController.text = address.contactNumber;
        _pickupAddressController.text = address.address;
        _pickupLat = address.lat;
        _pickupLng = address.lng;
        _selectedSenderAddress = address;
      } else {
        _recipientNameController.text = address.personName;
        _recipientContactController.text = address.contactNumber;
        _dropoffAddressController.text = address.address;
        _dropoffLat = address.lat;
        _dropoffLng = address.lng;
        _selectedRecipientAddress = address;
        if (address.remarks != null && address.remarks!.isNotEmpty) {
          _remarksController.text = address.remarks!;
        }
      }
      _recomputeAddressErrors();
    });
  }

  SavedAddress? _findMatchingSavedAddress({required bool isSender}) {
    final addresses = isSender ? _senderAddresses : _recipientAddresses;
    final name = isSender
        ? _senderNameController.text
        : _recipientNameController.text;
    final contact = isSender
        ? _senderContactController.text
        : _recipientContactController.text;
    final address = isSender
        ? _pickupAddressController.text
        : _dropoffAddressController.text;
    final remarks = isSender ? null : _remarksController.text.trim();

    for (final saved in addresses) {
      final remarksMatch = isSender || (saved.remarks ?? '').trim() == remarks;
      if (saved.address == address &&
          saved.personName == name &&
          saved.contactNumber == contact &&
          remarksMatch) {
        return saved;
      }
    }

    return null;
  }

  bool _hasRequiredSaveFields({required bool isSender}) {
    final name = isSender
        ? _senderNameController.text
        : _recipientNameController.text;
    final contact = isSender
        ? _senderContactController.text
        : _recipientContactController.text;
    final address = isSender
        ? _pickupAddressController.text
        : _dropoffAddressController.text;

    final lat = isSender ? _pickupLat : _dropoffLat;
    final lng = isSender ? _pickupLng : _dropoffLng;
    return lat.isFinite &&
        lng.isFinite &&
        lat.abs() <= 90 &&
        lng.abs() <= 180 &&
        (lat != 0 || lng != 0) &&
        !looksLikeCoordinatePair(address) &&
        name.trim().isNotEmpty &&
        contact.trim().isNotEmpty &&
        address.trim().isNotEmpty;
  }

  void _refreshSavedSelection({required bool isSender}) {
    setState(() {
      if (isSender) {
        _preselectedPickupLabel = null;
        _selectedSenderAddress = _findMatchingSavedAddress(isSender: true);
      } else {
        _selectedRecipientAddress = _findMatchingSavedAddress(isSender: false);
      }
    });
  }

  Future<void> _showSavedAddressPicker({required bool isSender}) async {
    final addresses = isSender ? _senderAddresses : _recipientAddresses;

    final selected = await showModalBottomSheet<SavedAddress>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => _SavedAddressPickerSheet(
        addresses: addresses,
        isSender: isSender,
        onAddNew: () => _addNewSavedAddress(isSender: isSender),
        onDelete: (address) async {
          final token = _token;
          if (token == null) return;
          try {
            await ref
                .read(backendRepositoryProvider)
                .deleteSavedAddress(token, address.id);
            await _loadSavedAddresses(forceRefresh: true);
          } catch (_) {
            // Ignore delete errors silently in picker context.
          }
        },
      ),
    );

    if (selected != null && mounted) {
      _applySavedAddress(selected, isSender: isSender);
    }
  }

  /// Opens the full-screen address form from the picker, saves the new entry
  /// and fills it into the booking, so a member mid-booking is not sent off to
  /// Profile > Saved Addresses and back.
  Future<void> _addNewSavedAddress({required bool isSender}) async {
    SavedAddress? created;
    final saved = await Navigator.of(context).push<SavedAddress>(
      MaterialPageRoute(
        builder: (_) => AddressFormScreen(
          isSender: isSender,
          addresses: isSender ? _senderAddresses : _recipientAddresses,
          onSubmit: (address) async {
            final token = _token;
            if (token == null) throw StateError('Signed out');
            created = await ref
                .read(backendRepositoryProvider)
                .createSavedAddress(
                  token,
                  address: address,
                  isSender: isSender,
                );
          },
        ),
      ),
    );
    if (saved == null || !mounted) return;
    await _loadSavedAddresses(forceRefresh: true);
    if (!mounted) return;
    _applySavedAddress(created ?? saved, isSender: isSender);
  }

  /// Collect the data needed for save-address prompts *before* any navigation.
  _PendingSaveData? _collectSaveData({required bool isSender}) {
    final userId = _userId;
    if (userId == null) return null;

    final name = isSender
        ? _senderNameController.text
        : _recipientNameController.text;
    final contact = isSender
        ? _senderContactController.text
        : _recipientContactController.text;
    final address = isSender
        ? _pickupAddressController.text
        : _dropoffAddressController.text;
    final lat = isSender ? _pickupLat : _dropoffLat;
    final lng = isSender ? _pickupLng : _dropoffLng;
    final remarks = isSender ? null : _remarksController.text;

    if (!_hasRequiredSaveFields(isSender: isSender)) return null;
    if (_findMatchingSavedAddress(isSender: isSender) != null) return null;

    return _PendingSaveData(
      userId: userId,
      isSender: isSender,
      name: name,
      contact: contact,
      address: address,
      lat: lat,
      lng: lng,
      remarks: remarks,
    );
  }

  Future<SavedAddress?> _showSaveAddressDialog(
    BuildContext dialogContext,
    _PendingSaveData data, {
    required bool allowSkip,
  }) async {
    final labelController = TextEditingController(
      text: data.isSender ? 'My Address' : data.name,
    );

    final labelFormKey = GlobalKey<FormState>();
    final saved = await showDialog<SavedAddress>(
      context: dialogContext,
      builder: (ctx) => AlertDialog(
        title: Text(
          data.isSender ? 'Save Sender Address?' : 'Save Recipient Address?',
        ),
        content: Form(
          key: labelFormKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Save "${data.address}" for quick use next time?',
                style: Theme.of(ctx).textTheme.bodyMedium,
              ),
              const SizedBox(height: 12),
              const Text('* Required'),
              const SizedBox(height: 8),
              TestKeys.semantics(
                TestKeys.bookingSaveAddressLabel,
                TextFormField(
                  key: TestKeys.bookingSaveAddressLabel,
                  controller: labelController,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  inputFormatters: InputFormatters.maxLength(40),
                  validator: (value) {
                    final required = Validators.required(value, label: 'Label');
                    if (required != null) return required;
                    final addresses = data.isSender
                        ? _senderAddresses
                        : _recipientAddresses;
                    for (final address in addresses) {
                      if (address.label.trim().toLowerCase() ==
                          value!.trim().toLowerCase()) {
                        return 'You already have an address called ${address.label.trim()}. '
                            'Use a different name, such as ${address.label.trim()}, Malolos.';
                      }
                    }
                    return null;
                  },
                  decoration: const InputDecoration(
                    labelText: 'Label *',
                    floatingLabelBehavior: FloatingLabelBehavior.always,
                    hintText: 'Each name must be different (e.g. Home, Office)',
                    hintMaxLines: 2,
                    errorMaxLines: 5,
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TestKeys.semantics(
            TestKeys.bookingSaveAddressCancel,
            TextButton(
              key: TestKeys.bookingSaveAddressCancel,
              onPressed: () => Navigator.pop(ctx),
              child: Text(allowSkip ? 'Skip' : 'Cancel'),
            ),
          ),
          TestKeys.semantics(
            TestKeys.bookingSaveAddressConfirm,
            FilledButton(
              key: TestKeys.bookingSaveAddressConfirm,
              onPressed: () {
                if (!labelFormKey.currentState!.validate()) return;
                Navigator.pop(
                  ctx,
                  SavedAddress(
                    id: DateTime.now().millisecondsSinceEpoch.toString(),
                    label: labelController.text.trim(),
                    personName: data.name,
                    contactNumber: data.contact,
                    address: data.address,
                    lat: data.lat,
                    lng: data.lng,
                    remarks: data.remarks?.trim().isNotEmpty == true
                        ? data.remarks!.trim()
                        : null,
                  ),
                );
              },
              child: const Text('Save'),
            ),
          ),
        ],
      ),
    );

    // Defer disposal so the dialog overlay fully deactivates first.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      labelController.dispose();
    });
    return saved;
  }

  Future<void> _promptSaveAddress(
    BuildContext ctx,
    _PendingSaveData data,
  ) async {
    final saved = await _showSaveAddressDialog(ctx, data, allowSkip: true);
    if (!mounted || saved == null) {
      return;
    }

    // Wait one frame so the dialog overlay fully deactivates.
    await _waitForFrame();
    if (!mounted) return;

    final token = _token;
    if (token != null) {
      try {
        await ref
            .read(backendRepositoryProvider)
            .createSavedAddress(token, address: saved, isSender: data.isSender);
      } catch (_) {
        // Ignore — address save is best-effort in the booking flow.
      }
    }
  }

  Future<void> _saveCurrentAddressNow({required bool isSender}) async {
    final data = _collectSaveData(isSender: isSender);
    if (data == null) {
      return;
    }

    final saved = await _showSaveAddressDialog(context, data, allowSkip: false);
    if (saved == null) {
      return;
    }

    final token = _token;
    if (token != null) {
      try {
        await ref
            .read(backendRepositoryProvider)
            .createSavedAddress(token, address: saved, isSender: isSender);
      } catch (_) {
        // Best-effort; don't block the booking flow.
      }
    }

    // Wait one frame so the dialog overlay fully deactivates its
    // InheritedWidget dependencies before we trigger a rebuild.
    await _waitForFrame();
    if (!mounted) return;

    await _loadSavedAddresses(forceRefresh: true);
    if (!mounted) {
      return;
    }

    setState(() {
      if (isSender) {
        _selectedSenderAddress = saved;
      } else {
        _selectedRecipientAddress = saved;
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          isSender
              ? 'Sender address saved for reuse.'
              : 'Recipient address saved for reuse.',
        ),
      ),
    );
  }

  /// Sends the same-day request, keeping the server's reason when it is turned
  /// down. A refusal is a refusal because this request failed, not because its
  /// wording matched a known sentence, so nothing here inspects the text.
  Future<BookingSummary> _requestSameDayPickup(
    String token,
    CreateBookingInput input,
  ) async {
    try {
      return await ref
          .read(backendRepositoryProvider)
          .createIntradayBooking(token, input);
    } catch (error) {
      if (mounted) {
        _applyIntradayRefusal(describeError(ref, error));
      }
      rethrow;
    }
  }

  /// Falls back to a scheduled booking and keeps the reason on the toggle. The
  /// toggle stays usable: the member can try same-day again after changing the
  /// pickup address or waiting for a rider to come into range.
  void _applyIntradayRefusal(String reason) {
    setState(() {
      _isIntraday = false;
      _intradayRefusalReason = reason;
      _pickupDate = _earliestPickupDate;
      if (_deliveryDate.isBefore(_pickupDate)) {
        _deliveryDate = _pickupDate;
      }
    });
  }

  /// Asks about saving the sender/recipient addresses *before* the booking is
  /// filed.
  ///
  /// These prompts used to run after the booking existed, which dropped a
  /// dialog on top of the "Booking created successfully." snackbar: two
  /// interruptions at once, and an answer that could no longer change
  /// anything (F39). Asking first keeps the address decision part of filling
  /// in the form, and leaves the success feedback on its own.
  Future<void> _promptSaveAddressesBeforeSubmit() async {
    final senderSave = _collectSaveData(isSender: true);
    if (senderSave != null) {
      await _promptSaveAddress(context, senderSave);
    }
    if (!mounted) {
      return;
    }

    final recipientSave = _collectSaveData(isSender: false);
    if (recipientSave != null) {
      await _promptSaveAddress(context, recipientSave);
    }
  }

  Future<void> _submit() async {
    // The addresses are picked, not typed, so their errors live in state
    // rather than in a field's own value. Recomputing here means a clash
    // created by the *pickup* field still blocks the submit, even though the
    // message renders under the delivery field.
    setState(_recomputeAddressErrors);
    for (var stage = 0; stage < _formKeys.length; stage++) {
      if (!_formKeys[stage].currentState!.validate()) {
        setState(() {
          _step = stage;
          _editingFromReview = true;
        });
        scrollToFirstFormError(_formKeys[stage].currentContext);
        return;
      }
    }

    final session = ref.read(sessionProvider);
    final token = session?.accessToken;
    if (token == null || token.isEmpty) {
      return;
    }

    await _promptSaveAddressesBeforeSubmit();
    if (!mounted) {
      return;
    }

    // Clear a previous refusal/error so a retry's result is shown immediately.
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    setState(() => _isSubmitting = true);
    try {
      final input = CreateBookingInput(
        pickupAddress: _pickupAddressController.text.trim(),
        pickupLat: _pickupLat,
        pickupLng: _pickupLng,
        dropoffAddress: _dropoffAddressController.text.trim(),
        dropoffLat: _dropoffLat,
        dropoffLng: _dropoffLng,
        recipientName: _recipientNameController.text.trim(),
        recipientContact: _recipientContactController.text.trim(),
        preferredPickupDate: _pickupDate,
        preferredDeliveryDate: _deliveryDate,
        itemDescription: _itemDescriptionController.text.trim(),
        handling: _collectHandling(),
        timeWindowPreference: _timeWindowPreference,
        paymentOnDelivery: _paymentOnDelivery,
        codAmount: _paymentOnDelivery
            ? _parseMoney(_codAmountController.text)
            : null,
      );

      if (_isIntraday) {
        final booking = await _requestSameDayPickup(token, input);
        if (!mounted) {
          return;
        }

        final todayKey = philippineDateKey(philippineToday());
        final wasScheduledForToday = booking.pickupDate == todayKey;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              wasScheduledForToday
                  ? 'Same-day pickup request sent to a nearby rider.'
                  : 'No nearby rider was available. Your booking was scheduled for tomorrow.',
            ),
          ),
        );
      } else {
        await ref.read(backendRepositoryProvider).createBooking(token, input);
        if (!mounted) {
          return;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Booking created successfully.')),
        );
      }

      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) {
        return;
      }
      final message = describeError(ref, error);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
      setState(() => _isSubmitting = false);
    }
  }

  void _goBack() {
    if (_isSubmitting) return;
    if (_step == 0) {
      Navigator.of(context).pop();
    } else {
      FocusScope.of(context).unfocus();
      setState(() {
        _step--;
        _editingFromReview = false;
      });
    }
  }

  void _next() {
    if (_step == 0) setState(_recomputeAddressErrors);
    if (!_formKeys[_step].currentState!.validate()) {
      scrollToFirstFormError(_formKeys[_step].currentContext);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _step = _editingFromReview ? 3 : _step + 1;
      _editingFromReview = false;
    });
    _scrollControllers[_step].jumpTo(0);
  }

  void _editStage(int stage) {
    setState(() {
      _step = stage;
      _editingFromReview = true;
    });
    _scrollControllers[stage].jumpTo(0);
  }

  Widget _stage(int stage, List<Widget> children) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (stage < 3) ...[
          const Text('* Required'),
          const SizedBox(height: 12),
        ],
        ...children,
      ],
    );
    return SingleChildScrollView(
      controller: _scrollControllers[stage],
      padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
      child: stage < 3 ? Form(key: _formKeys[stage], child: content) : content,
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _step == 0 && !_isSubmitting,
    onPopInvokedWithResult: (didPop, result) {
      if (!didPop) _goBack();
    },
    child: AppShell(
      bottomNavigationBar: BookingStageNavigation(
        nextKey: _step == 3 ? TestKeys.bookingSubmit : TestKeys.bookingNext,
        nextLabel: _isSubmitting
            ? 'Submitting...'
            : _step == 3
            ? 'Create Booking'
            : _editingFromReview
            ? 'Save and review'
            : 'Next',
        onNext: _isSubmitting ? null : (_step == 3 ? _submit : _next),
        backKey: TestKeys.bookingBack,
        onBack: _step > 0 && !_isSubmitting ? _goBack : null,
      ),
      child: Column(
        children: [
          CenteredTitleBar(
            title: 'New Booking',
            leading: TestKeys.semantics(
              TestKeys.bookingHeaderBack,
              IconButton(
                key: TestKeys.bookingHeaderBack,
                onPressed: _isSubmitting ? null : _goBack,
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
              ),
            ),
          ),
          Expanded(
            child: BookingStageScaffold(
              header: BookingStepHeader(
                step: _step,
                titles: _stepTitles,
                indicatorKey: TestKeys.bookingStepIndicator,
              ),
              // Keep stage fields mounted so Back retains values and field errors.
              // Each stage owns a Form; Next never validates a hidden stage.
              child: IndexedStack(
                index: _step,
                children: [
                  _stage(0, _addressFields()),
                  _stage(1, _parcelFields()),
                  _stage(2, _scheduleFields()),
                  _stage(3, _reviewFields()),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );

  List<Widget> _addressFields() => [
    const FormSectionTitle('Pickup Details'),
    const SizedBox(height: 14),
    // Saved sender address button — always visible
    TestKeys.semantics(
      TestKeys.bookingIntradayToggle,
      SwitchListTile(
        key: TestKeys.bookingIntradayToggle,
        contentPadding: EdgeInsets.zero,
        value: _isIntraday,
        secondary: const Icon(Icons.flash_on_rounded, color: AppColors.amber),
        title: const Text('Request same-day pickup'),
        subtitle: Text(
          _isIntraday
              ? 'Today; rider acceptance within 10 min'
              : _intradayRefusalReason ?? 'Standard pickup from tomorrow',
        ),
        onChanged: (value) async {
          final now = philippineToday();
          setState(() {
            _isIntraday = value;
            if (value) {
              // Trying again clears the last refusal: the
              // rider situation and the address can both
              // have changed since.
              _intradayRefusalReason = null;
              _pickupDate = now;
            } else {
              _pickupDate = _earliestPickupDate;
              if (_deliveryDate.isBefore(_pickupDate)) {
                _deliveryDate = addPhilippineDays(_pickupDate, 1);
              }
            }
          });
        },
      ),
    ),
    const SizedBox(height: 14),
    _SavedAddressChip(
      selected: _selectedSenderAddress,
      preselectedLabel: _preselectedPickupLabel,
      savedCount: _senderAddresses.length,
      isSender: true,
      onTap: () => _showSavedAddressPicker(isSender: true),
    ),
    const SizedBox(height: 14),

    Text('Sender Name *', style: fieldLabelStyle(context)),
    const SizedBox(height: 8),
    TestKeys.semantics(
      TestKeys.bookingSenderName,
      TextFormField(
        key: TestKeys.bookingSenderName,
        controller: _senderNameController,
        onChanged: (_) => _refreshSavedSelection(isSender: true),
        autovalidateMode: AutovalidateMode.onUserInteraction,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.next,
        inputFormatters: InputFormatters.personName(),
        validator: (value) =>
            Validators.personName(value, label: 'Sender name'),
        decoration: const InputDecoration(
          hintText: 'Juan Dela Cruz',
          prefixIcon: Icon(
            Icons.person_outline_rounded,
            color: AppColors.textSecondary,
          ),
        ),
      ),
    ),
    const SizedBox(height: 14),
    Text('Sender Phone *', style: fieldLabelStyle(context)),
    const SizedBox(height: 8),
    TestKeys.semantics(
      TestKeys.bookingSenderContact,
      TextFormField(
        key: TestKeys.bookingSenderContact,
        controller: _senderContactController,
        onChanged: (_) => _refreshSavedSelection(isSender: true),
        keyboardType: TextInputType.phone,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        textInputAction: TextInputAction.next,
        inputFormatters: InputFormatters.phone(),
        validator: (value) =>
            Validators.philippineMobile(value, label: 'Sender phone'),
        decoration: const InputDecoration(
          hintText: '09171234567',
          prefixIcon: Icon(
            Icons.phone_rounded,
            color: AppColors.textSecondary,
          ),
        ),
      ),
    ),
    const SizedBox(height: 14),
    Text('Pickup Address *', style: fieldLabelStyle(context)),
    const SizedBox(height: 8),
    _AddressField(
      slot: 'pickup',
      fieldKey: TestKeys.bookingPickupAddress,
      controller: _pickupAddressController,
      icon: Icons.location_on_rounded,
      hintText: 'Tap to pick on the map',
      onTap: () => _selectAddress(pickup: true),
      errorText: _pickupCoverageError,
      validator: (value) => _validateCoverageAddress(
        value: value,
        latitude: _pickupLat,
        longitude: _pickupLng,
        requiredMessage: 'Pickup address is required',
      ),
    ),
    const SizedBox(height: 10),
    _ImmediateSaveAddressButton(
      isSender: true,
      canSave: _collectSaveData(isSender: true) != null,
      alreadySaved: _findMatchingSavedAddress(isSender: true) != null,
      onTap: () => _saveCurrentAddressNow(isSender: true),
    ),

    const SizedBox(height: 18),
    const Divider(height: 1),
    const SizedBox(height: 18),

    // ── Delivery / Recipient section ────────────────
    const FormSectionTitle('Delivery Details'),
    const SizedBox(height: 14),

    // Saved recipient address button — always visible
    _SavedAddressChip(
      selected: _selectedRecipientAddress,
      savedCount: _recipientAddresses.length,
      isSender: false,
      onTap: () => _showSavedAddressPicker(isSender: false),
    ),
    const SizedBox(height: 14),

    Text('Recipient Name *', style: fieldLabelStyle(context)),
    const SizedBox(height: 8),
    TestKeys.semantics(
      TestKeys.bookingRecipientName,
      TextFormField(
        key: TestKeys.bookingRecipientName,
        controller: _recipientNameController,
        onChanged: (_) => _refreshSavedSelection(isSender: false),
        autovalidateMode: AutovalidateMode.onUserInteraction,
        textCapitalization: TextCapitalization.words,
        textInputAction: TextInputAction.next,
        inputFormatters: InputFormatters.personName(),
        validator: (value) =>
            Validators.personName(value, label: 'Recipient name'),
        decoration: const InputDecoration(
          hintText: 'Maria Santos',
          prefixIcon: Icon(
            Icons.person_outline_rounded,
            color: AppColors.primary,
          ),
        ),
      ),
    ),
    const SizedBox(height: 14),
    Text('Recipient Phone *', style: fieldLabelStyle(context)),
    const SizedBox(height: 8),
    TestKeys.semantics(
      TestKeys.bookingRecipientContact,
      TextFormField(
        key: TestKeys.bookingRecipientContact,
        controller: _recipientContactController,
        onChanged: (_) => _refreshSavedSelection(isSender: false),
        keyboardType: TextInputType.phone,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        textInputAction: TextInputAction.next,
        inputFormatters: InputFormatters.phone(),
        validator: (value) =>
            Validators.philippineMobile(value, label: 'Recipient phone'),
        decoration: const InputDecoration(
          hintText: '09181234567',
          prefixIcon: Icon(
            Icons.phone_rounded,
            color: AppColors.textSecondary,
          ),
        ),
      ),
    ),
    const SizedBox(height: 14),
    Text('Delivery Address *', style: fieldLabelStyle(context)),
    const SizedBox(height: 8),
    _AddressField(
      slot: 'dropoff',
      fieldKey: TestKeys.bookingDropoffAddress,
      controller: _dropoffAddressController,
      icon: Icons.location_on_rounded,
      hintText: 'Tap to pick on the map',
      onTap: () => _selectAddress(pickup: false),
      errorText: _dropoffCoverageError ?? _sameAddressError,
      validator: (value) => _validateCoverageAddress(
        value: value,
        latitude: _dropoffLat,
        longitude: _dropoffLng,
        requiredMessage: 'Delivery address is required',
        checkSameAddress: true,
      ),
    ),
    const SizedBox(height: 14),
    Text('Remarks (optional)', style: fieldLabelStyle(context)),
    const SizedBox(height: 8),
    TestKeys.semantics(
      TestKeys.bookingRemarks,
      TextFormField(
        key: TestKeys.bookingRemarks,
        controller: _remarksController,
        onChanged: (_) => _refreshSavedSelection(isSender: false),
        maxLines: 2,
        textCapitalization: TextCapitalization.sentences,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        inputFormatters: InputFormatters.maxLength(InputRules.notesMaxLength),
        validator: (value) => Validators.notes(value, label: 'Remarks'),
      ),
    ),
    const SizedBox(height: 10),
    _ImmediateSaveAddressButton(
      isSender: false,
      canSave: _collectSaveData(isSender: false) != null,
      alreadySaved: _findMatchingSavedAddress(isSender: false) != null,
      onTap: () => _saveCurrentAddressNow(isSender: false),
    ),

    const SizedBox(height: 18),
    const Divider(height: 1),
    const SizedBox(height: 18),
  ];

  List<Widget> _parcelFields() => [
    Text(
      'What are you sending?',
      style: Theme.of(context).textTheme.titleLarge?.copyWith(fontSize: 22),
    ),
    const SizedBox(height: 14),
    Text('Item Description *', style: fieldLabelStyle(context)),
    const SizedBox(height: 8),
    TestKeys.semantics(
      TestKeys.bookingItemDescription,
      TextFormField(
        key: TestKeys.bookingItemDescription,
        controller: _itemDescriptionController,
        maxLines: 3,
        // Re-run the validator as the user types so a
        // submit-time error clears the moment the field
        // becomes valid (F38).
        autovalidateMode: AutovalidateMode.onUserInteraction,
        textCapitalization: TextCapitalization.sentences,
        inputFormatters: InputFormatters.maxLength(
          InputRules.itemDescriptionMaxLength,
        ),
        validator: Validators.itemDescription,
      ),
    ),
    const SizedBox(height: 20),

    ParcelMeasurements(
      lengthController: _itemLengthController,
      widthController: _itemWidthController,
      heightController: _itemHeightController,
      weightController: _itemWeightController,
      weightUnit: _weightUnit,
      onWeightUnitChanged: (unit) => setState(() => _weightUnit = unit),
      weightUnitKey: TestKeys.bookingItemWeightUnit,
      lengthKey: TestKeys.bookingItemLength,
      widthKey: TestKeys.bookingItemWidth,
      heightKey: TestKeys.bookingItemHeight,
      weightKey: TestKeys.bookingItemWeight,
    ),
    const SizedBox(height: 18),
    Text(
      'Special Handling (optional)',
      style: Theme.of(context).textTheme.titleMedium,
    ),
    const SizedBox(height: 10),
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _HandlingChip(
          chipKey: TestKeys.bookingFragileToggle,
          label: 'Fragile',
          icon: Icons.warning_amber_rounded,
          selected: _isFragile,
          onChanged: (value) => setState(() => _isFragile = value),
        ),
        _HandlingChip(
          chipKey: TestKeys.bookingUprightToggle,
          label: 'Keep upright',
          icon: Icons.arrow_upward_rounded,
          selected: _keepUpright,
          onChanged: (value) => setState(() => _keepUpright = value),
        ),
      ],
    ),
    const SizedBox(height: 12),
    TestKeys.semantics(
      TestKeys.bookingHandlingNotes,
      TextFormField(
        key: TestKeys.bookingHandlingNotes,
        controller: _handlingNotesController,
        decoration: const InputDecoration(
          labelText: 'Handling notes (optional)',
          floatingLabelBehavior: FloatingLabelBehavior.always,
        ),
        maxLines: 2,
        textCapitalization: TextCapitalization.sentences,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        inputFormatters: InputFormatters.maxLength(InputRules.notesMaxLength),
        validator: (value) => Validators.notes(value, label: 'Handling notes'),
      ),
    ),
    const SizedBox(height: 16),
    TestKeys.semantics(
      TestKeys.bookingCodToggle,
      SwitchListTile(
        key: TestKeys.bookingCodToggle,
        contentPadding: EdgeInsets.zero,
        value: _paymentOnDelivery,
        title: const Text('Cash on Delivery'),
        onChanged: (value) {
          setState(() => _paymentOnDelivery = value);
        },
      ),
    ),
    const SizedBox(height: 12),
    Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        'Flat delivery fee: ${_formatPhp(_flatDeliveryFeePhp)}',
        style: Theme.of(context).textTheme.titleMedium,
      ),
    ),
    if (_paymentOnDelivery) ...[
      const SizedBox(height: 14),
      Text('Item Amount to Collect *', style: fieldLabelStyle(context)),
      const SizedBox(height: 8),
      TestKeys.semantics(
        TestKeys.bookingCodAmount,
        TextFormField(
          key: TestKeys.bookingCodAmount,
          controller: _codAmountController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          // The old formatter judged characters one at a
          // time, so "12.3.4" typed straight through. This
          // one rejects any edit that leaves the field
          // unparseable.
          inputFormatters: InputFormatters.decimal(),
          // Same trigger as the other validated fields: the
          // "Enter the item amount to collect" error used to
          // survive a valid amount until the next submit
          // (F38).
          autovalidateMode: AutovalidateMode.onUserInteraction,
          validator: _validateCodAmount,
          decoration: const InputDecoration(
            prefixText: 'PHP ',
            hintText: '1500.00',
            helperText: 'Excludes delivery fee',
          ),
          onChanged: (_) => setState(() {}),
        ),
      ),
    ],
    const SizedBox(height: 12),
    Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.primaryTint,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        'Recipient total due: ${_formatPhp(_recipientTotalDue)}',
        style: Theme.of(context).textTheme.titleMedium,
      ),
    ),
    const SizedBox(height: 16),
  ];

  List<Widget> _scheduleFields() => [
    TestKeys.semantics(
      TestKeys.bookingTimeWindow,
      _TimeWindowPicker(
        key: TestKeys.bookingTimeWindow,
        value: _timeWindowPreference,
        onChanged: (value) => setState(() => _timeWindowPreference = value),
      ),
    ),
    const SizedBox(height: 14),
    Row(
      children: [
        Expanded(
          child: _DateStub(
            fieldKey: TestKeys.bookingPickupDate,
            label: 'Pickup *',
            value: _isIntraday
                ? formatShortDate(philippineToday())
                : formatShortDate(_pickupDate),
            onTap: _pickPickupDate,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _DateStub(
            fieldKey: TestKeys.bookingDeliveryDate,
            label: 'Delivery *',
            value: formatShortDate(_deliveryDate),
            onTap: _pickDeliveryDate,
          ),
        ),
      ],
    ),
    if (_isPastCutoff && !_isIntraday) ...[
      const SizedBox(height: 10),
      Row(
        children: [
          Icon(
            Icons.schedule_rounded,
            size: 16,
            color: Theme.of(context).colorScheme.tertiary,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'Past the $_cutoffLabel daily cutoff — next-day slots are closed. Earliest pickup: ${formatShortDate(_earliestPickupDate)}.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    ],
  ];

  List<Widget> _reviewFields() => [
    BookingReviewSection(
      title: 'Addresses',
      editLabel: 'Edit addresses',
      editKey: TestKeys.bookingReviewEditAddresses,
      onEdit: () => _editStage(0),
      children: [
        Text('Pickup: ${_isIntraday ? "Same-day request" : "Scheduled"}'),
        Text('Sender: ${_senderNameController.text}'),
        Text('Sender phone: ${_senderContactController.text}'),
        Text('Pickup address: ${_pickupAddressController.text}'),
        const SizedBox(height: 12),
        Text('Recipient: ${_recipientNameController.text}'),
        Text('Recipient phone: ${_recipientContactController.text}'),
        Text('Delivery address: ${_dropoffAddressController.text}'),
        if (_remarksController.text.trim().isNotEmpty)
          Text('Remarks: ${_remarksController.text.trim()}'),
        if (_intradayRefusalReason != null) Text(_intradayRefusalReason!),
      ],
    ),
    BookingReviewSection(
      title: 'Parcel',
      editLabel: 'Edit parcel',
      editKey: TestKeys.bookingReviewEditParcel,
      onEdit: () => _editStage(1),
      children: [
        Text('Item: ${_itemDescriptionController.text}'),
        Text(
          'Size: ${_itemLengthController.text} x ${_itemWidthController.text} x ${_itemHeightController.text} cm',
        ),
        Text('Weight: ${_weightUnit == WeightUnit.kg ? _itemWeightController.text : (int.tryParse(_itemWeightController.text)?.toString() ?? _itemWeightController.text)} ${_weightUnit == WeightUnit.kg ? 'kg' : 'g'}'),
        Text('Fragile: ${_isFragile ? "Yes" : "No"}'),
        Text('Keep upright: ${_keepUpright ? "Yes" : "No"}'),
        if (_handlingNotesController.text.trim().isNotEmpty)
          Text('Handling notes: ${_handlingNotesController.text.trim()}'),
        Text('Cash on Delivery: ${_paymentOnDelivery ? "Yes" : "No"}'),
        if (_paymentOnDelivery)
          Text(
            'Item amount to collect: ${_formatPhp(_parseMoney(_codAmountController.text) ?? 0)}',
          ),
      ],
    ),
    BookingReviewSection(
      title: 'Schedule',
      editLabel: 'Edit schedule',
      editKey: TestKeys.bookingReviewEditSchedule,
      onEdit: () => _editStage(2),
      children: [
        Text('Pickup: ${formatShortDate(_pickupDate)}'),
        Text('Delivery: ${formatShortDate(_deliveryDate)}'),
        Text(
          'Preferred time window: ${switch (_timeWindowPreference) {
            TimeWindowPreference.morning => 'Morning',
            TimeWindowPreference.afternoon => 'Afternoon',
            TimeWindowPreference.evening => 'Evening',
            null => 'No preference',
          }}',
        ),
      ],
    ),
    const SizedBox(height: 4),
    SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Flat delivery fee: ${_formatPhp(_flatDeliveryFeePhp)}',
            style: Theme.of(
              context,
            ).textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Divider(),
          ),
          Text(
            'Recipient total due: ${_formatPhp(_recipientTotalDue)}',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: AppColors.primary,
            ),
          ),
        ],
      ),
    ),
  ];

  String? _validateCoverageAddress({
    required String? value,
    required double latitude,
    required double longitude,
    required String requiredMessage,
    bool checkSameAddress = false,
  }) {
    final address = value?.trim() ?? '';
    if (address.isEmpty) {
      return requiredMessage;
    }
    if (!latitude.isFinite ||
        !longitude.isFinite ||
        latitude.abs() > 90 ||
        longitude.abs() > 180 ||
        (latitude == 0 && longitude == 0) ||
        looksLikeCoordinatePair(address)) {
      return 'Pick this address on the map before booking.';
    }
    final coverage = _coverageErrorFor(address, latitude, longitude);
    if (coverage != null) {
      return coverage;
    }
    // Only the delivery field carries the clash message, so the member reads
    // it once and knows which of the two to change.
    return checkSameAddress ? _sameAddressErrorFor() : null;
  }

  String? _coverageErrorFor(
    String? address,
    double latitude,
    double longitude,
  ) {
    final normalized = address?.trim() ?? '';
    if (normalized.isEmpty) {
      return null;
    }
    if (isWithinRenierExpressCoverage(latitude, longitude)) {
      return null;
    }
    return renierExpressCoverageMessage;
  }

  String? _validateCodAmount(String? value) {
    if (!_paymentOnDelivery) {
      return null;
    }
    return Validators.money(
      value,
      emptyMessage: 'Enter the item amount to collect',
    );
  }

  ItemHandling _collectHandling() {
    final notes = _handlingNotesController.text.trim();
    return ItemHandling(
      lengthCm: Validators.parseDecimal(_itemLengthController.text),
      widthCm: Validators.parseDecimal(_itemWidthController.text),
      heightCm: Validators.parseDecimal(_itemHeightController.text),
      weightKg: weightKgFrom(_itemWeightController.text, _weightUnit),
      isFragile: _isFragile,
      keepUpright: _keepUpright,
      notes: notes.isEmpty ? null : notes,
    );
  }

  double? _parseMoney(String? value) => Validators.parseDecimal(value);

  double get _recipientTotalDue =>
      _flatDeliveryFeePhp +
      (_paymentOnDelivery ? (_parseMoney(_codAmountController.text) ?? 0) : 0);

  String _formatPhp(double amount) => 'PHP ${amount.toStringAsFixed(2)}';
}

// ── Saved address chip (appears when user has saved addresses) ──────────────

/// Always-visible picker button at the top of a sender/recipient section.
class _SavedAddressChip extends StatelessWidget {
  const _SavedAddressChip({
    required this.savedCount,
    required this.isSender,
    required this.onTap,
    this.selected,
    this.preselectedLabel,
  });

  final int savedCount;
  final bool isSender;
  final VoidCallback onTap;
  final SavedAddress? selected;
  final String? preselectedLabel;

  @override
  Widget build(BuildContext context) {
    final isSelected = selected != null;
    const Color bgColor = AppColors.surface;
    final Color borderColor = isSelected
        ? AppColors.primary
        : AppColors.borderStrong;
    const Color iconColor = AppColors.primary;
    const Color textColor = AppColors.textPrimary;
    const Color chevronColor = AppColors.textTertiary;
    final String mainText = preselectedLabel != null
        ? 'Preselected: $preselectedLabel - Change'
        : selected != null
        ? '${selected!.label} - Change'
        : 'Select Saved ${isSender ? "Sender" : "Recipient"} Address';
    final IconData leadIcon = isSelected
        ? Icons.bookmark_rounded
        : Icons.bookmark_border_rounded;

    final fieldKey = isSender
        ? TestKeys.bookingSavedSender
        : TestKeys.bookingSavedRecipient;
    return TestKeys.semantics(
      fieldKey,
      InkWell(
        key: fieldKey,
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            children: [
              Icon(leadIcon, size: 20, color: iconColor),
              const SizedBox(width: 10),
              Expanded(
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        mainText,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: textColor,
                        ),
                      ),
                    ),
                    if (savedCount > 0) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceAlt,
                          borderRadius: const BorderRadius.all(AppRadii.pill),
                        ),
                        child: Text(
                          '$savedCount',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: AppColors.textSecondary,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(Icons.chevron_right_rounded, size: 20, color: chevronColor),
            ],
          ),
        ),
      ),
    );
  }
}

class _ImmediateSaveAddressButton extends StatelessWidget {
  const _ImmediateSaveAddressButton({
    required this.isSender,
    required this.canSave,
    required this.alreadySaved,
    required this.onTap,
  });

  final bool isSender;
  final bool canSave;
  final bool alreadySaved;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = alreadySaved
        ? '${isSender ? "Sender" : "Recipient"} Address Saved'
        : 'Save ${isSender ? "Sender" : "Recipient"} Address';

    final fieldKey = isSender
        ? TestKeys.bookingSaveSender
        : TestKeys.bookingSaveRecipient;
    return SizedBox(
      width: double.infinity,
      child: TestKeys.semantics(
        fieldKey,
        OutlinedButton.icon(
          key: fieldKey,
          onPressed: canSave ? onTap : null,
          icon: Icon(
            alreadySaved
                ? Icons.check_circle_outline_rounded
                : Icons.bookmark_add_rounded,
            size: 18,
          ),
          label: Text(label),
          style: OutlinedButton.styleFrom(
            foregroundColor: isSender ? AppColors.accent : AppColors.primary,
            side: BorderSide(
              color: (isSender ? AppColors.accent : AppColors.primary)
                  .withValues(alpha: alreadySaved ? 0.3 : 0.55),
            ),
            backgroundColor: alreadySaved
                ? (isSender ? AppColors.accentTint : AppColors.primaryTint)
                      .withValues(alpha: 0.45)
                : Colors.transparent,
            padding: const EdgeInsets.symmetric(vertical: 13),
          ),
        ),
      ),
    );
  }
}

// ── Saved address picker bottom sheet ───────────────────────────────────────

class _SavedAddressPickerSheet extends StatelessWidget {
  const _SavedAddressPickerSheet({
    required this.addresses,
    required this.isSender,
    required this.onAddNew,
    required this.onDelete,
  });

  final List<SavedAddress> addresses;
  final bool isSender;
  final VoidCallback onAddNew;
  final ValueChanged<SavedAddress> onDelete;

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.5,
      minChildSize: 0.3,
      maxChildSize: 0.85,
      expand: false,
      builder: (context, scrollController) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.borderStrong,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                isSender
                    ? 'Saved Sender Addresses'
                    : 'Saved Recipient Addresses',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              TestKeys.semantics(
                TestKeys.bookingSavedAddressAddNew,
                OutlinedButton.icon(
                  key: TestKeys.bookingSavedAddressAddNew,
                  onPressed: () {
                    Navigator.pop(context);
                    onAddNew();
                  },
                  icon: const Icon(Icons.add_location_alt_rounded),
                  label: Text(
                    isSender ? 'Add a pickup location' : 'Add a recipient',
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (addresses.isEmpty)
                Expanded(
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.bookmark_border_rounded,
                          size: 48,
                          color: AppColors.textTertiary,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'No saved addresses yet',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(color: AppColors.textSecondary),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Add one above, or save an address from the booking form.',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: AppColors.textTertiary),
                        ),
                      ],
                    ),
                  ),
                )
              else
                Expanded(
                  child: ListView.separated(
                    controller: scrollController,
                    itemCount: addresses.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final addr = addresses[index];
                      return _SavedAddressTile(
                        address: addr,
                        isSender: isSender,
                        onTap: () => Navigator.pop(context, addr),
                        onDelete: () async {
                          final confirmed = await showDialog<bool>(
                            context: context,
                            builder: (_) => AppConfirmationDialog(
                              title: 'Delete ${addr.label.trim()}?',
                              message:
                                  'This removes the saved address. Bookings '
                                  'already made with it are not affected.',
                              confirmLabel: 'Delete',
                              destructive: true,
                            ),
                          );
                          if (confirmed != true || !context.mounted) return;
                          onDelete(addr);
                          Navigator.pop(context);
                        },
                      );
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _SavedAddressTile extends StatelessWidget {
  const _SavedAddressTile({
    required this.address,
    required this.isSender,
    required this.onTap,
    required this.onDelete,
  });

  final SavedAddress address;
  final bool isSender;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final fieldKey = TestKeys.bookingSavedAddress(
      address.id,
      isSender: isSender,
    );
    final deleteKey = TestKeys.bookingDeleteSavedAddress(
      address.id,
      isSender: isSender,
    );
    return TestKeys.semantics(
      fieldKey,
      InkWell(
        key: fieldKey,
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surfaceAlt,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                isSender
                    ? Icons.store_mall_directory_rounded
                    : Icons.home_outlined,
                color: isSender ? AppColors.accent : AppColors.primary,
                size: 22,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      address.label,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      address.personName,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    Text(
                      address.contactNumber,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      address.address,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textTertiary,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (address.remarks != null &&
                        address.remarks!.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        address.remarks!,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.textTertiary,
                          fontStyle: FontStyle.italic,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
              TestKeys.semantics(
                deleteKey,
                IconButton(
                  key: deleteKey,
                  icon: const Icon(Icons.delete_outline_rounded, size: 20),
                  color: AppColors.textTertiary,
                  onPressed: onDelete,
                  tooltip: 'Remove saved address',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One special-handling flag, as a toggle the whole row of which fits on a
/// phone. A checkbox list would have cost three full-width rows for three
/// booleans that each fit in a word.
///
/// The selected state carries an icon as well as a colour, so the flag still
/// reads on a screen where the tint is hard to see.
class _HandlingChip extends StatelessWidget {
  const _HandlingChip({
    required this.chipKey,
    required this.label,
    required this.icon,
    required this.selected,
    required this.onChanged,
  });

  final Key chipKey;
  final String label;
  final IconData icon;
  final bool selected;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return TestKeys.semantics(
      chipKey,
      FilterChip(
        key: chipKey,
        selected: selected,
        onSelected: onChanged,
        // Selected wears the caution tone rather than the brand colour, so a
        // parcel flagged here looks the same as the badge the rider sees on
        // the booking later. A handling flag is a caution, not a brand accent.
        avatar: Icon(
          icon,
          size: 18,
          color: selected ? AppStatusColors.warning : AppColors.textSecondary,
        ),
        label: Text(label),
        labelStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: selected ? AppStatusColors.warning : AppColors.textSecondary,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        ),
        showCheckmark: false,
        backgroundColor: AppColors.surface,
        selectedColor: AppStatusColors.warningTint,
        side: BorderSide(
          color: selected ? AppStatusColors.warning : AppColors.border,
        ),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(AppRadii.sm),
        ),
      ),
    );
  }
}

// ── Reusable sub-widgets ────────────────────────────────────────────────────

class _AddressField extends StatelessWidget {
  const _AddressField({
    required this.slot,
    required this.fieldKey,
    required this.controller,
    required this.icon,
    required this.onTap,
    required this.validator,
    this.hintText,
    this.errorText,
  });

  final String slot;
  final Key fieldKey;
  final TextEditingController controller;
  final IconData icon;
  final VoidCallback onTap;
  final String? hintText;
  final String? Function(String?) validator;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    // A read-only text field cannot ellipsise: it clipped the address at two
    // lines mid-word, so a truncated "Blk 12 Lot 4, Phase 3, Camella Homes,
    // Molino IV, Bacoor..." read as the whole value (F35). The address is
    // picked, never typed, so the field renders the value as text — which can
    // ellipsise — and keeps the FormField for validation and the field key.
    return TestKeys.semantics(
      fieldKey,
      FormField<String>(
        key: fieldKey,
        initialValue: controller.text,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        // The controller is the source of truth; the validator reads it
        // directly so the field can never validate a stale copy.
        validator: (_) => validator(controller.text),
        builder: (state) {
          final value = controller.text.trim();
          // Picking a new address clears the previous error without waiting
          // for the next submit, matching the typed fields on this form.
          if (value.isNotEmpty && controller.text != (state.value ?? '')) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (state.mounted) {
                state.didChange(controller.text);
              }
            });
          }
          return TestKeys.semantics(
            TestKeys.bookingPickAddress(slot),
            InkWell(
              key: TestKeys.bookingPickAddress(slot),
              onTap: onTap,
              borderRadius: BorderRadius.circular(12),
              child: InputDecorator(
                isEmpty: value.isEmpty,
                decoration: InputDecoration(
                  hintText: hintText,
                  errorText: errorText ?? state.errorText,
                  prefixIcon: Icon(icon, color: AppColors.primary),
                  suffixIcon: const Icon(
                    Icons.map_rounded,
                    color: AppColors.primary,
                  ),
                ),
                child: value.isEmpty
                    ? null
                    : Text(
                        value,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyLarge,
                      ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// The preferred time window, rendered the way the admin's manual-delivery
/// form already renders it: three labelled icon cards under a field label
/// (F37/F71). It used to be a bare dropdown whose only hint was the placeholder
/// text, which vanished as soon as a value was chosen — the one field on this
/// form with no label above it. The label uses this form's own label style
/// (`titleMedium`) rather than the admin form's, so it sits with its
/// neighbours.
class _TimeWindowPicker extends StatelessWidget {
  const _TimeWindowPicker({
    required this.value,
    required this.onChanged,
    super.key,
  });

  final TimeWindowPreference? value;
  final ValueChanged<TimeWindowPreference?> onChanged;

  @override
  Widget build(BuildContext context) {
    const options = [
      (TimeWindowPreference.morning, 'Morning', Icons.wb_sunny_rounded),
      (TimeWindowPreference.afternoon, 'Afternoon', Icons.wb_cloudy_rounded),
      (TimeWindowPreference.evening, 'Evening', Icons.nights_stay_rounded),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Preferred Time Window (optional)',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        Row(
          children: options.map((opt) {
            final (pref, label, icon) = opt;
            final selected = value == pref;
            return Expanded(
              child: Padding(
                padding: EdgeInsets.only(right: opt == options.last ? 0 : 8),
                child: TestKeys.semantics(
                  TestKeys.bookingTimeWindowOption(pref.name),
                  InkWell(
                    key: TestKeys.bookingTimeWindowOption(pref.name),
                    // Tapping the selected card clears the preference, the same
                    // way the dropdown's null value did.
                    onTap: () => onChanged(selected ? null : pref),
                    borderRadius: BorderRadius.circular(10),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      padding: const EdgeInsets.symmetric(
                        vertical: 10,
                        horizontal: 6,
                      ),
                      decoration: BoxDecoration(
                        color: selected
                            ? AppColors.primaryTint
                            : AppColors.surface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: selected
                              ? AppColors.primary
                              : AppColors.border,
                        ),
                      ),
                      child: Column(
                        children: [
                          Icon(
                            icon,
                            size: 18,
                            color: selected
                                ? AppColors.primary
                                : AppColors.textSecondary,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            label,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: selected
                                      ? AppColors.primary
                                      : AppColors.textSecondary,
                                  fontWeight: selected
                                      ? FontWeight.w700
                                      : FontWeight.normal,
                                ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
}

class _DateStub extends StatelessWidget {
  const _DateStub({
    required this.fieldKey,
    required this.label,
    required this.value,
    this.onTap,
  });

  final Key fieldKey;
  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return TestKeys.semantics(
      fieldKey,
      InkWell(
        key: fieldKey,
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.borderStrong),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      value,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  const Icon(Icons.calendar_today_rounded, size: 16),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Helper data class for deferred save-address prompts ─────────────────────

class _PendingSaveData {
  const _PendingSaveData({
    required this.userId,
    required this.isSender,
    required this.name,
    required this.contact,
    required this.address,
    required this.lat,
    required this.lng,
    this.remarks,
  });

  final String userId;
  final bool isSender;
  final String name;
  final String contact;
  final String address;
  final double lat;
  final double lng;
  final String? remarks;
}
