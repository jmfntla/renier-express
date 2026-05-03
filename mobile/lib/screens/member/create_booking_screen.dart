import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/design_tokens.dart';
import '../../config/maps_config.dart';
import '../../config/runtime_env.dart';
import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../services/places_service.dart';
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
  final _pickupAddressController = TextEditingController(
    text: '123 Quezon Ave, QC - Home',
  );
  final _dropoffAddressController = TextEditingController();
  final _recipientNameController = TextEditingController();
  final _recipientContactController = TextEditingController();
  final _itemDescriptionController = TextEditingController();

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

  bool get _isTestMode => RuntimeEnv.env == 'test';

  @override
  void initState() {
    super.initState();
    final today = philippineToday();
    _pickupDate = _isTestMode ? today : addPhilippineDays(today, 1);
    _deliveryDate = _isTestMode ? today : addPhilippineDays(today, 2);
    _loadCapacity();
  }

  @override
  void dispose() {
    _pickupAddressController.dispose();
    _dropoffAddressController.dispose();
    _recipientNameController.dispose();
    _recipientContactController.dispose();
    _itemDescriptionController.dispose();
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
      } else {
        _dropoffLat = selection.latitude;
        _dropoffLng = selection.longitude;
      }
    });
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
        navigator.pop(true);
        return;
      }

      await ref.read(backendRepositoryProvider).createBooking(token, input);
      messenger.showSnackBar(
        const SnackBar(content: Text('Booking created successfully.')),
      );
      navigator.pop(true);
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);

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
                  Text(
                    'Pickup Details',
                    style: Theme.of(context).textTheme.titleLarge,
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
                  Text(
                    'Pickup Address',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  _AddressField(
                    fieldKey: TestKeys.bookingPickupAddress,
                    controller: _pickupAddressController,
                    icon: Icons.location_on_outlined,
                    onTap: () => _selectAddress(pickup: true),
                    validator: _requiredText('Pickup address is required'),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceAlt,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${session?.fullName ?? 'Member User'} • ${session?.email ?? 'No email'}',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'This is your registered contact info',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Divider(height: 1),
                  const SizedBox(height: 18),
                  Text(
                    'Delivery Details',
                    style: Theme.of(context).textTheme.titleLarge,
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
                        hintText: 'Recipient\'s full name',
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Current Sprint 1 flow accepts free-text recipient details.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.textTertiary,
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
                      validator: _requiredText('Recipient contact is required'),
                      decoration: const InputDecoration(
                        hintText: '+63 9XX XXX XXXX',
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
                  const SizedBox(height: 18),
                  const Divider(height: 1),
                  const SizedBox(height: 18),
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
                      validator: _requiredText('Item description is required'),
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
