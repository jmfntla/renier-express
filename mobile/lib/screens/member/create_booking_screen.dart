import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/design_tokens.dart';
import '../../config/maps_config.dart';
import '../../config/runtime_env.dart';
import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../services/places_service.dart';
import '../../services/saved_address_storage.dart';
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
  final _formKey = GlobalKey<FormState>();
  final _pickupAddressController = TextEditingController();
  final _dropoffAddressController = TextEditingController();
  final _senderNameController = TextEditingController();
  final _senderContactController = TextEditingController();
  final _recipientNameController = TextEditingController();
  final _recipientContactController = TextEditingController();
  final _itemDescriptionController = TextEditingController();
  final _remarksController = TextEditingController();

  final _savedAddressStorage = SavedAddressStorage();

  double _pickupLat = MapsConfig.fallbackPickup.latitude;
  double _pickupLng = MapsConfig.fallbackPickup.longitude;
  double _dropoffLat = MapsConfig.fallbackDropoff.latitude;
  double _dropoffLng = MapsConfig.fallbackDropoff.longitude;
  late DateTime _pickupDate;
  late DateTime _deliveryDate;
  TimeWindowPreference? _timeWindowPreference = TimeWindowPreference.morning;
  bool _isSubmitting = false;
  bool _isLoadingCapacity = false;
  bool _isIntraday = false;
  CapacitySummary? _capacity;
  String? _capacityError;

  List<SavedAddress> _senderAddresses = [];
  List<SavedAddress> _recipientAddresses = [];
  SavedAddress? _selectedSenderAddress;
  SavedAddress? _selectedRecipientAddress;

  bool get _isTestMode => RuntimeEnv.env == 'test';

  String? get _userId => ref.read(sessionProvider)?.id;

  @override
  void initState() {
    super.initState();
    final today = philippineToday();
    _pickupDate = _isTestMode ? today : addPhilippineDays(today, 1);
    _deliveryDate = _isTestMode ? today : addPhilippineDays(today, 2);
    _loadCapacity();
    _loadSavedAddresses();
    _prefillSenderFromSession();
  }

  void _prefillSenderFromSession() {
    final session = ref.read(sessionProvider);
    if (session != null) {
      _senderNameController.text = session.fullName;
      _senderContactController.text = session.contactNumber ?? '';
    }
  }

  Future<void> _loadSavedAddresses() async {
    final userId = _userId;
    if (userId == null) return;

    final sender = await _savedAddressStorage.load(userId, isSender: true);
    final recipient = await _savedAddressStorage.load(userId, isSender: false);
    if (mounted) {
      setState(() {
        _senderAddresses = sender;
        _recipientAddresses = recipient;
      });
    }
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
    _remarksController.dispose();
    super.dispose();
  }

  Future<void> _loadCapacity() async {
    if (_isIntraday) {
      setState(() {
        _capacity = null;
        _capacityError = null;
        _isLoadingCapacity = false;
      });
      return;
    }

    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return;
    }

    setState(() {
      _isLoadingCapacity = true;
      _capacityError = null;
    });

    try {
      final result = await ref
          .read(backendRepositoryProvider)
          .capacity(token, _deliveryDate);
      if (mounted) {
        setState(() => _capacity = result);
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _capacityError = error.toString().replaceFirst('Exception: ', '');
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isLoadingCapacity = false);
      }
    }
  }

  Future<void> _pickPickupDate() async {
    if (_isIntraday) {
      return;
    }

    final picked = await showDatePicker(
      context: context,
      initialDate: _pickupDate,
      firstDate: _isTestMode
          ? philippineToday()
          : addPhilippineDays(philippineToday(), 1),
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
    await _loadCapacity();
  }

  Future<void> _pickDeliveryDate() async {
    if (_isIntraday) {
      return;
    }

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
    await _loadCapacity();
  }

  Future<void> _selectAddress({required bool pickup}) async {
    final controller =
        pickup ? _pickupAddressController : _dropoffAddressController;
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
        _selectedSenderAddress = null;
      } else {
        _dropoffLat = selection.latitude;
        _dropoffLng = selection.longitude;
        _selectedRecipientAddress = null;
      }
    });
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
          final userId = _userId;
          if (userId == null) return;
          await _savedAddressStorage.removeAddress(
            userId,
            isSender: isSender,
            addressId: address.id,
          );
          await _loadSavedAddresses();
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

    final name =
        isSender ? _senderNameController.text : _recipientNameController.text;
    final contact = isSender
        ? _senderContactController.text
        : _recipientContactController.text;
    final address = isSender
        ? _pickupAddressController.text
        : _dropoffAddressController.text;
    final lat = isSender ? _pickupLat : _dropoffLat;
    final lng = isSender ? _pickupLng : _dropoffLng;
    final remarks = isSender ? null : _remarksController.text;

    if (address.trim().isEmpty || name.trim().isEmpty) return null;

    final existing = isSender ? _senderAddresses : _recipientAddresses;
    final alreadySaved = existing.any(
      (a) =>
          a.address == address &&
          a.personName == name &&
          a.contactNumber == contact,
    );
    if (alreadySaved) return null;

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

  /// Show save-address dialog using a [NavigatorState] that survives after
  /// this screen is popped.
  Future<void> _promptSaveAddress(
    NavigatorState nav,
    _PendingSaveData data,
  ) async {
    final labelController = TextEditingController(
      text: data.isSender ? 'My Address' : data.name,
    );

    final shouldSave = await showDialog<bool>(
      context: nav.context,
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
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Skip'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (shouldSave == true) {
      final saved = SavedAddress(
        id: DateTime.now().millisecondsSinceEpoch.toString(),
        label: labelController.text.trim().isEmpty
            ? (data.isSender ? 'My Address' : data.name)
            : labelController.text.trim(),
        personName: data.name,
        contactNumber: data.contact,
        address: data.address,
        lat: data.lat,
        lng: data.lng,
        remarks:
            data.remarks?.trim().isNotEmpty == true ? data.remarks : null,
      );

      await _savedAddressStorage.addAddress(
        data.userId,
        isSender: data.isSender,
        address: saved,
      );
    }
    labelController.dispose();
  }

  Future<void> _submit() async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    if (!_formKey.currentState!.validate()) {
      return;
    }

    final session = ref.read(sessionProvider);
    final token = session?.accessToken;
    if (token == null || token.isEmpty) {
      return;
    }

    // Collect save-address data *before* any async work / navigation.
    final senderSave = _selectedSenderAddress == null
        ? _collectSaveData(isSender: true)
        : null;
    final recipientSave = _selectedRecipientAddress == null
        ? _collectSaveData(isSender: false)
        : null;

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
      );

      if (_isIntraday) {
        await ref
            .read(backendRepositoryProvider)
            .createIntradayBooking(token, input);
        messenger.showSnackBar(
          const SnackBar(
            content: Text('Same-day pickup request sent to a nearby rider.'),
          ),
        );
      } else {
        await ref.read(backendRepositoryProvider).createBooking(token, input);
        messenger.showSnackBar(
          const SnackBar(content: Text('Booking created successfully.')),
        );
      }

      // Pop this screen first so we don't call setState on a disposed widget.
      navigator.pop(true);

      // Show save-address dialogs on the *parent* navigator context.
      if (senderSave != null) {
        await _promptSaveAddress(navigator, senderSave);
      }
      if (recipientSave != null) {
        await _promptSaveAddress(navigator, recipientSave);
      }
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
        ),
      );
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(sessionProvider);

    return AppShell(
      child: Form(
        key: _formKey,
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            CenteredTitleBar(
              title: 'New Booking',
              leading: IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
              ),
              trailing: Text(
                '1 of 3',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 14, 24, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Center(child: _ProgressDots()),
                  const SizedBox(height: 22),

                  // ── Pickup / Sender section ─────────────────────
                  Text(
                    'Pickup Details',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Where should the rider pick up the parcel?',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.textTertiary,
                    ),
                  ),
                  const SizedBox(height: 14),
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
                            ? 'A nearby rider must accept within 10 minutes.'
                            : 'Standard bookings start tomorrow.',
                      ),
                      onChanged: (value) async {
                        final now = philippineToday();
                        setState(() {
                          _isIntraday = value;
                          if (value) {
                            _pickupDate = now;
                            _deliveryDate = now;
                          } else {
                            _pickupDate = _isTestMode
                                ? now
                                : addPhilippineDays(now, 1);
                            _deliveryDate = _isTestMode
                                ? now
                                : addPhilippineDays(now, 2);
                          }
                        });
                        await _loadCapacity();
                      },
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Saved sender address button — always visible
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
                    keyboardType: TextInputType.phone,
                    validator: _requiredText('Sender contact is required'),
                    decoration: const InputDecoration(
                      hintText: '+63 9XX XXX XXXX',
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
                    validator: _requiredText('Pickup address is required'),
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
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.textTertiary,
                    ),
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
                      validator: _requiredText('Recipient name is required'),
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
                      keyboardType: TextInputType.phone,
                      validator:
                          _requiredText('Recipient contact is required'),
                      decoration: const InputDecoration(
                        hintText: '+63 9XX XXX XXXX',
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
                    validator: _requiredText('Delivery address is required'),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Remarks (optional)',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _remarksController,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      hintText: 'Gate code, landmark, delivery notes...',
                    ),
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
                      validator:
                          _requiredText('Item description is required'),
                      decoration: const InputDecoration(
                        hintText:
                            'e.g., Hot Wheels 1:64 cars (x5), Tomica diecast (x3)',
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (_isLoadingCapacity)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 12),
                      child: LinearProgressIndicator(minHeight: 4),
                    )
                  else if (_capacity != null)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceAlt,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        'Capacity on ${formatPhilippineCalendarDate(_deliveryDate, 'MMM d')}: ${_capacity!.remainingCapacity}/${_capacity!.totalCapacity} remaining',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    )
                  else if (_capacityError != null)
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.primaryTint,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(_capacityError!),
                    ),
                  TestKeys.semantics(
                    TestKeys.bookingTimeWindow,
                    DropdownButtonFormField<TimeWindowPreference?>(
                      key: TestKeys.bookingTimeWindow,
                      initialValue: _timeWindowPreference,
                      decoration: const InputDecoration(
                        hintText: 'Preferred time window',
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: TimeWindowPreference.morning,
                          child: Text('Morning'),
                        ),
                        DropdownMenuItem(
                          value: TimeWindowPreference.afternoon,
                          child: Text('Afternoon'),
                        ),
                        DropdownMenuItem(
                          value: TimeWindowPreference.evening,
                          child: Text('Evening'),
                        ),
                      ],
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
                          value: _isIntraday
                              ? 'Today'
                              : formatPhilippineCalendarDate(
                                  _deliveryDate,
                                  'MMM d, yyyy',
                                ),
                          onTap: _pickDeliveryDate,
                        ),
                      ),
                    ],
                  ),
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
                                : 'Continue',
                      ),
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
}

// ── Saved address chip (appears when user has saved addresses) ──────────────

/// Always-visible teal button at the top of a sender/recipient section.
///
/// Three visual states:
///  • **selected** – a saved address is actively applied (solid teal bg)
///  • **has saved** – addresses exist but none selected (teal outline)
///  • **empty**    – no saved addresses yet (teal outline, "Add / manage" label)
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
    final hasSaved = savedCount > 0;

    final Color bgColor = isSelected
        ? AppColors.teal
        : AppColors.tealTint;
    final Color borderColor = AppColors.teal.withValues(
      alpha: isSelected ? 1.0 : 0.4,
    );
    final Color iconColor = isSelected ? Colors.white : AppColors.teal;
    final Color textColor = isSelected ? Colors.white : AppColors.teal;
    final Color chevronColor =
        isSelected ? Colors.white.withValues(alpha: 0.7) : AppColors.teal;

    final String mainText = isSelected
        ? selected!.label
        : (hasSaved
            ? 'Use a Saved ${isSender ? "Sender" : "Recipient"} Address'
            : 'Save ${isSender ? "Sender" : "Recipient"} Addresses');

    final String subText = isSelected
        ? '${selected!.personName} • ${selected!.address}'
        : (hasSaved
            ? '$savedCount saved address${savedCount == 1 ? '' : 'es'}'
            : 'Fill in once, reuse every booking');

    final IconData leadIcon = isSelected
        ? Icons.bookmark_rounded
        : (hasSaved
            ? Icons.bookmark_border_rounded
            : Icons.add_circle_outline_rounded);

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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    mainText,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: textColor,
                    ),
                  ),
                  Text(
                      subText,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: textColor.withValues(alpha: isSelected ? 0.85 : 0.75),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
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
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.textTertiary,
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
                          'Addresses will be saved here after you book.',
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
  });

  final Key fieldKey;
  final TextEditingController controller;
  final IconData icon;
  final VoidCallback onTap;
  final String? hintText;
  final String? Function(String?) validator;

  @override
  Widget build(BuildContext context) {
    return TestKeys.semantics(
      fieldKey,
      TextFormField(
        key: fieldKey,
        controller: controller,
        validator: validator,
        readOnly: true,
        minLines: 1,
        maxLines: 2,
        onTap: onTap,
        decoration: InputDecoration(
          hintText: hintText,
          prefixIcon: Icon(icon, color: AppColors.primary),
          suffixIcon: IconButton(
            tooltip: 'Pick address',
            onPressed: onTap,
            icon: const Icon(Icons.map_outlined, color: AppColors.primary),
          ),
        ),
      ),
    );
  }
}

class _ProgressDots extends StatelessWidget {
  const _ProgressDots();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _dot(true),
        const SizedBox(width: 8),
        _dot(false),
        const SizedBox(width: 8),
        _dot(false),
      ],
    );
  }

  Widget _dot(bool active) {
    return Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(
        color: active ? AppColors.primary : AppColors.borderStrong,
        shape: BoxShape.circle,
      ),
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
