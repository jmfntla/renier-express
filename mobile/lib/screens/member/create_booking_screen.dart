import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import '../../utils/philippine_time.dart';
import '../../widgets/app_ui.dart';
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

  final _formKey = GlobalKey<FormState>();
  final _pickupAddressController = TextEditingController();
  final _dropoffAddressController = TextEditingController();
  final _senderNameController = TextEditingController();
  final _senderContactController = TextEditingController();
  final _recipientNameController = TextEditingController();
  final _recipientContactController = TextEditingController();
  final _itemDescriptionController = TextEditingController();
  final _codAmountController = TextEditingController();
  final _remarksController = TextEditingController();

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

  List<SavedAddress> _senderAddresses = [];
  List<SavedAddress> _recipientAddresses = [];
  SavedAddress? _selectedSenderAddress;
  SavedAddress? _selectedRecipientAddress;

  bool get _isTestMode => RuntimeEnv.env == 'test';

  String? get _userId => ref.read(sessionProvider)?.id;
  String? get _token => ref.read(sessionProvider)?.accessToken;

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
    _loadSavedAddresses();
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
        _applyDefaultSenderAddress();
      }
    } catch (_) {
      // Saved addresses are optional convenience; silently ignore errors.
    }
  }

  /// Default the pickup point to the booking user's saved/default sender
  /// address so different members produce distinct pickup coordinates.
  ///
  /// Only applies when no pickup address has been chosen yet (so it never
  /// clobbers a manual selection) and the user actually has a saved address.
  /// Falls back to [MapsConfig.fallbackPickup] otherwise.
  void _applyDefaultSenderAddress() {
    if (_senderAddresses.isEmpty) return;
    // Respect any pickup address the user already picked manually.
    if (_pickupAddressController.text.trim().isNotEmpty) return;

    // Prefer an explicitly-labelled default ("Default"/"Home"), else the
    // first saved sender address.
    final defaultAddress = _senderAddresses.firstWhere(
      (a) {
        final label = a.label.toLowerCase();
        return label.contains('default') || label.contains('home');
      },
      orElse: () => _senderAddresses.first,
    );

    _applySavedAddress(defaultAddress, isSender: true);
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
    _codAmountController.dispose();
    _remarksController.dispose();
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
        _pickupLat = selection.latitude;
        _pickupLng = selection.longitude;
        _selectedSenderAddress = _findMatchingSavedAddress(isSender: true);
        _pickupCoverageError = _coverageErrorFor(
          selection.address,
          selection.latitude,
          selection.longitude,
        );
      } else {
        _dropoffLat = selection.latitude;
        _dropoffLng = selection.longitude;
        _selectedRecipientAddress = _findMatchingSavedAddress(isSender: false);
        _dropoffCoverageError = _coverageErrorFor(
          selection.address,
          selection.latitude,
          selection.longitude,
        );
      }
    });

    final coverageError = pickup ? _pickupCoverageError : _dropoffCoverageError;
    if (coverageError != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(coverageError)));
    }
  }

  void _applySavedAddress(SavedAddress address, {required bool isSender}) {
    setState(() {
      if (isSender) {
        _senderNameController.text = address.personName;
        _senderContactController.text = address.contactNumber;
        _pickupAddressController.text = address.address;
        _pickupLat = address.lat;
        _pickupLng = address.lng;
        _selectedSenderAddress = address;
        _pickupCoverageError = _coverageErrorFor(
          address.address,
          address.lat,
          address.lng,
        );
      } else {
        _recipientNameController.text = address.personName;
        _recipientContactController.text = address.contactNumber;
        _dropoffAddressController.text = address.address;
        _dropoffLat = address.lat;
        _dropoffLng = address.lng;
        _selectedRecipientAddress = address;
        _dropoffCoverageError = _coverageErrorFor(
          address.address,
          address.lat,
          address.lng,
        );
        if (address.remarks != null && address.remarks!.isNotEmpty) {
          _remarksController.text = address.remarks!;
        }
      }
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

    return name.trim().isNotEmpty &&
        contact.trim().isNotEmpty &&
        address.trim().isNotEmpty;
  }

  void _refreshSavedSelection({required bool isSender}) {
    setState(() {
      if (isSender) {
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

    final saved = await showDialog<SavedAddress>(
      context: dialogContext,
      builder: (ctx) => AlertDialog(
        title: Text(
          data.isSender ? 'Save Sender Address?' : 'Save Recipient Address?',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Save "${data.address}" for quick use next time?',
              style: Theme.of(ctx).textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: labelController,
              decoration: const InputDecoration(
                hintText: 'Label (e.g. Home, Office)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(allowSkip ? 'Skip' : 'Cancel'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(
                ctx,
                SavedAddress(
                  id: DateTime.now().millisecondsSinceEpoch.toString(),
                  label: labelController.text.trim().isEmpty
                      ? (data.isSender ? 'My Address' : data.name)
                      : labelController.text.trim(),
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
        await ref.read(backendRepositoryProvider).createSavedAddress(
          token,
          address: saved,
          isSender: data.isSender,
        );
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
        await ref.read(backendRepositoryProvider).createSavedAddress(
          token,
          address: saved,
          isSender: isSender,
        );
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
    if (!_formKey.currentState!.validate()) {
      return;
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

    setState(() => _isSubmitting = true);
    try {
      final input = CreateBookingInput(
        pickupAddress: _pickupAddressController.text,
        pickupLat: _pickupLat,
        pickupLng: _pickupLng,
        dropoffAddress: _dropoffAddressController.text,
        dropoffLat: _dropoffLat,
        dropoffLng: _dropoffLng,
        recipientName: _recipientNameController.text,
        recipientContact: _recipientContactController.text,
        preferredPickupDate: _pickupDate,
        preferredDeliveryDate: _deliveryDate,
        itemDescription: _itemDescriptionController.text,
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
      setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppShell(
      child: Form(
        key: _formKey,
        child: Column(
          children: [
            // No step counter and no progress dots: this is one page that ends
            // in "Create Booking". The header used to promise "1 of 3" with
            // three dots under it, and steps 2 and 3 never existed (F36).
            CenteredTitleBar(
              title: 'New Booking',
              leading: IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
              ),
            ),
            Expanded(
              child: ListView(
                padding: EdgeInsets.zero,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // ── Pickup / Sender section ─────────────────────
                        Text(
                          'Pickup Details',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Where should the rider pick up the parcel?',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: AppColors.textTertiary),
                        ),
                        const SizedBox(height: 14),
                        // Saved sender address button — always visible
                        TestKeys.semantics(
                          TestKeys.bookingIntradayToggle,
                          SwitchListTile(
                            key: TestKeys.bookingIntradayToggle,
                            contentPadding: EdgeInsets.zero,
                            value: _isIntraday,
                            secondary: const Icon(
                              Icons.flash_on_rounded,
                              color: AppColors.amber,
                            ),
                            title: const Text('Request same-day pickup'),
                            subtitle: Text(
                              _isIntraday
                                  ? 'Pickup is today. Choose the delivery date below while a nearby rider accepts within 10 minutes.'
                                  : _intradayRefusalReason ??
                                        'Standard bookings start tomorrow.',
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
                                    _deliveryDate = addPhilippineDays(
                                      _pickupDate,
                                      1,
                                    );
                                  }
                                }
                              });
                            },
                          ),
                        ),
                        const SizedBox(height: 14),
                        _SavedAddressChip(
                          selected: _selectedSenderAddress,
                          savedCount: _senderAddresses.length,
                          isSender: true,
                          onTap: () => _showSavedAddressPicker(isSender: true),
                        ),
                        const SizedBox(height: 14),

                        Text(
                          'Sender Name',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _senderNameController,
                          onChanged: (_) =>
                              _refreshSavedSelection(isSender: true),
                          autovalidateMode:
                              AutovalidateMode.onUserInteraction,
                          validator: _requiredText('Sender name is required'),
                          decoration: const InputDecoration(
                            hintText: 'Your full name',
                            prefixIcon: Icon(
                              Icons.person_outline_rounded,
                              color: AppColors.teal,
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'Sender Phone',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _senderContactController,
                          onChanged: (_) =>
                              _refreshSavedSelection(isSender: true),
                          keyboardType: TextInputType.phone,
                          autovalidateMode:
                              AutovalidateMode.onUserInteraction,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(11),
                          ],
                          validator: _validatePhone,
                          decoration: const InputDecoration(
                            hintText: '09XXXXXXXXX',
                            prefixIcon: Icon(
                              Icons.phone_outlined,
                              color: AppColors.teal,
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'Pickup Address',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        _AddressField(
                          fieldKey: TestKeys.bookingPickupAddress,
                          controller: _pickupAddressController,
                          icon: Icons.location_on_outlined,
                          hintText: 'Select pickup address',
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
                          alreadySaved:
                              _findMatchingSavedAddress(isSender: true) != null,
                          onTap: () => _saveCurrentAddressNow(isSender: true),
                        ),

                        const SizedBox(height: 18),
                        const Divider(height: 1),
                        const SizedBox(height: 18),

                        // ── Delivery / Recipient section ────────────────
                        Text(
                          'Delivery Details',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Who receives the parcel and where?',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: AppColors.textTertiary),
                        ),
                        const SizedBox(height: 14),

                        // Saved recipient address button — always visible
                        _SavedAddressChip(
                          selected: _selectedRecipientAddress,
                          savedCount: _recipientAddresses.length,
                          isSender: false,
                          onTap: () => _showSavedAddressPicker(isSender: false),
                        ),
                        const SizedBox(height: 14),

                        Text(
                          'Recipient Name',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        TestKeys.semantics(
                          TestKeys.bookingRecipientName,
                          TextFormField(
                            key: TestKeys.bookingRecipientName,
                            controller: _recipientNameController,
                            onChanged: (_) =>
                                _refreshSavedSelection(isSender: false),
                            autovalidateMode:
                                AutovalidateMode.onUserInteraction,
                            validator: _requiredText(
                              'Recipient name is required',
                            ),
                            decoration: const InputDecoration(
                              hintText: "Recipient's full name",
                              prefixIcon: Icon(
                                Icons.person_outline_rounded,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'Recipient Phone',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        TestKeys.semantics(
                          TestKeys.bookingRecipientContact,
                          TextFormField(
                            key: TestKeys.bookingRecipientContact,
                            controller: _recipientContactController,
                            onChanged: (_) =>
                                _refreshSavedSelection(isSender: false),
                            keyboardType: TextInputType.phone,
                            autovalidateMode:
                                AutovalidateMode.onUserInteraction,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(11),
                            ],
                            validator: _validatePhone,
                            decoration: const InputDecoration(
                              hintText: '09XXXXXXXXX',
                              prefixIcon: Icon(
                                Icons.phone_outlined,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'Delivery Address',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        _AddressField(
                          fieldKey: TestKeys.bookingDropoffAddress,
                          controller: _dropoffAddressController,
                          icon: Icons.location_on_outlined,
                          hintText: 'Select delivery address',
                          onTap: () => _selectAddress(pickup: false),
                          errorText: _dropoffCoverageError,
                          validator: (value) => _validateCoverageAddress(
                            value: value,
                            latitude: _dropoffLat,
                            longitude: _dropoffLng,
                            requiredMessage: 'Delivery address is required',
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'Remarks (optional)',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        TextFormField(
                          controller: _remarksController,
                          onChanged: (_) =>
                              _refreshSavedSelection(isSender: false),
                          maxLines: 2,
                          decoration: const InputDecoration(
                            hintText: 'Gate code, landmark, delivery notes...',
                          ),
                        ),
                        const SizedBox(height: 10),
                        _ImmediateSaveAddressButton(
                          isSender: false,
                          canSave: _collectSaveData(isSender: false) != null,
                          alreadySaved:
                              _findMatchingSavedAddress(isSender: false) !=
                              null,
                          onTap: () => _saveCurrentAddressNow(isSender: false),
                        ),

                        const SizedBox(height: 18),
                        const Divider(height: 1),
                        const SizedBox(height: 18),

                        // ── Item & scheduling section ──────────────────
                        Text(
                          'What are you sending?',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'Item Description',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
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
                            autovalidateMode:
                                AutovalidateMode.onUserInteraction,
                            validator: _requiredText(
                              'Item description is required',
                            ),
                            decoration: const InputDecoration(
                              hintText:
                                  'e.g., Hot Wheels 1:64 cars (x5), Tomica diecast (x3)',
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          value: _paymentOnDelivery,
                          title: const Text('Cash on Delivery'),
                          subtitle: const Text(
                            'The rider will collect the item amount from the recipient.',
                          ),
                          onChanged: (value) {
                            setState(() => _paymentOnDelivery = value);
                          },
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
                          Text(
                            'Item Amount to Collect',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          TextFormField(
                            controller: _codAmountController,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(
                                RegExp(r'^\d*\.?\d{0,2}'),
                              ),
                            ],
                            // Same trigger as the other validated fields: the
                            // "Enter the item amount to collect" error used to
                            // survive a valid amount until the next submit
                            // (F38).
                            autovalidateMode:
                                AutovalidateMode.onUserInteraction,
                            validator: _validateCodAmount,
                            decoration: const InputDecoration(
                              prefixText: 'PHP ',
                            ),
                            onChanged: (_) => setState(() {}),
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
                        TestKeys.semantics(
                          TestKeys.bookingTimeWindow,
                          _TimeWindowPicker(
                            key: TestKeys.bookingTimeWindow,
                            value: _timeWindowPreference,
                            onChanged: (value) =>
                                setState(() => _timeWindowPreference = value),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: _DateStub(
                                fieldKey: TestKeys.bookingPickupDate,
                                label: 'Pickup',
                                value: _isIntraday
                                    ? 'Today'
                                    : formatPhilippineCalendarDate(
                                        _pickupDate,
                                        'MMM d, yyyy',
                                      ),
                                onTap: _pickPickupDate,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _DateStub(
                                fieldKey: TestKeys.bookingDeliveryDate,
                                label: 'Delivery',
                                value: formatPhilippineCalendarDate(
                                  _deliveryDate,
                                  'MMM d, yyyy',
                                ),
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
                                Icons.schedule,
                                size: 16,
                                color: Theme.of(context).colorScheme.tertiary,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'Past the $_cutoffTime daily cutoff — next-day slots are closed. Earliest pickup: ${formatPhilippineCalendarDate(_earliestPickupDate, 'MMM d, yyyy')}.',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 24),
                        TestKeys.semantics(
                          TestKeys.bookingSubmit,
                          ElevatedButton(
                            key: TestKeys.bookingSubmit,
                            onPressed: _isSubmitting ? null : _submit,
                            child: Text(
                              _isSubmitting
                                  ? 'Submitting...'
                                  : _isIntraday
                                  ? 'Request Same-Day Pickup'
                                  : 'Create Booking',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  FormFieldValidator<String> _requiredText(String message) {
    return (value) {
      if (value == null || value.trim().isEmpty) {
        return message;
      }
      return null;
    };
  }

  String? _validateCoverageAddress({
    required String? value,
    required double latitude,
    required double longitude,
    required String requiredMessage,
  }) {
    final address = value?.trim() ?? '';
    if (address.isEmpty) {
      return requiredMessage;
    }
    return _coverageErrorFor(address, latitude, longitude);
  }

  String? _coverageErrorFor(String? address, double latitude, double longitude) {
    final normalized = address?.trim() ?? '';
    if (normalized.isEmpty) {
      return null;
    }
    if (isWithinRenierExpressCoverage(latitude, longitude)) {
      return null;
    }
    return renierExpressCoverageMessage;
  }

  String? _validatePhone(String? value) {
    final v = (value ?? '').trim();
    if (v.isEmpty) return 'Phone number is required';
    if (v.length != 11) return 'Must be exactly 11 digits (e.g. 09171234567)';
    if (!RegExp(r'^09\d{9}$').hasMatch(v)) {
      return 'Must start with 09 and contain only numbers';
    }
    return null;
  }

  String? _validateCodAmount(String? value) {
    if (!_paymentOnDelivery) {
      return null;
    }
    final amount = _parseMoney(value);
    if (amount == null || amount <= 0) {
      return 'Enter the item amount to collect';
    }
    return null;
  }

  double? _parseMoney(String? value) {
    final normalized = (value ?? '').replaceAll(',', '').trim();
    if (normalized.isEmpty) {
      return null;
    }
    return double.tryParse(normalized);
  }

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
  });

  final int savedCount;
  final bool isSender;
  final VoidCallback onTap;
  final SavedAddress? selected;

  @override
  Widget build(BuildContext context) {
    final isSelected = selected != null;
    final Color bgColor = AppColors.tealTint;
    final Color borderColor = AppColors.teal.withValues(
      alpha: isSelected ? 0.9 : 0.4,
    );
    final Color iconColor = AppColors.teal;
    final Color textColor = AppColors.teal;
    final Color chevronColor = AppColors.teal;
    final String mainText =
        'Select Saved ${isSender ? "Sender" : "Recipient"} Address';
    final IconData leadIcon = isSelected
        ? Icons.bookmark_rounded
        : Icons.bookmark_border_rounded;

    return InkWell(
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
                        color: Colors.white.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '$savedCount',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: AppColors.teal,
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

    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: canSave ? onTap : null,
        icon: Icon(
          alreadySaved
              ? Icons.check_circle_outline_rounded
              : Icons.bookmark_add_outlined,
          size: 18,
        ),
        label: Text(label),
        style: OutlinedButton.styleFrom(
          foregroundColor: isSender ? AppColors.teal : AppColors.primary,
          side: BorderSide(
            color: (isSender ? AppColors.teal : AppColors.primary).withValues(
              alpha: alreadySaved ? 0.3 : 0.55,
            ),
          ),
          backgroundColor: alreadySaved
              ? (isSender ? AppColors.tealTint : AppColors.primaryTint)
                    .withValues(alpha: 0.45)
              : Colors.transparent,
          padding: const EdgeInsets.symmetric(vertical: 13),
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
    required this.onDelete,
  });

  final List<SavedAddress> addresses;
  final bool isSender;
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
              const SizedBox(height: 4),
              Text(
                'Tap an address to fill in the form.',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: AppColors.textTertiary),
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
                          'Save an address from the booking form to see it here.',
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
                        onDelete: () {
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
    return InkWell(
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
                  ? Icons.store_mall_directory_outlined
                  : Icons.home_outlined,
              color: isSender ? AppColors.teal : AppColors.primary,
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
            IconButton(
              icon: const Icon(Icons.delete_outline_rounded, size: 20),
              color: AppColors.textTertiary,
              onPressed: onDelete,
              tooltip: 'Remove saved address',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Reusable sub-widgets ────────────────────────────────────────────────────

class _AddressField extends StatelessWidget {
  const _AddressField({
    required this.fieldKey,
    required this.controller,
    required this.icon,
    required this.onTap,
    required this.validator,
    this.hintText,
    this.errorText,
  });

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
          return InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(12),
            child: InputDecorator(
              isEmpty: value.isEmpty,
              decoration: InputDecoration(
                hintText: hintText,
                errorText: errorText ?? state.errorText,
                prefixIcon: Icon(icon, color: AppColors.primary),
                suffixIcon: IconButton(
                  tooltip: 'Pick address',
                  onPressed: onTap,
                  icon: const Icon(
                    Icons.map_outlined,
                    color: AppColors.primary,
                  ),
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
      (TimeWindowPreference.morning, 'Morning', Icons.wb_sunny_outlined),
      (TimeWindowPreference.afternoon, 'Afternoon', Icons.wb_cloudy_outlined),
      (TimeWindowPreference.evening, 'Evening', Icons.nights_stay_outlined),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Preferred Time Window',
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
                child: InkWell(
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
                        color: selected ? AppColors.primary : AppColors.border,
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
                  const Icon(Icons.calendar_today_outlined, size: 16),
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
