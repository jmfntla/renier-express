import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/app_models.dart';
import '../../providers/session_provider.dart';

class CreateBookingScreen extends ConsumerStatefulWidget {
  const CreateBookingScreen({super.key});

  @override
  ConsumerState<CreateBookingScreen> createState() =>
      _CreateBookingScreenState();
}

class _CreateBookingScreenState extends ConsumerState<CreateBookingScreen> {
  final _formKey = GlobalKey<FormState>();
  final _pickupAddressController = TextEditingController(
    text: 'Muntinlupa City',
  );
  final _pickupLatController = TextEditingController(text: '14.4081');
  final _pickupLngController = TextEditingController(text: '121.0415');
  final _dropoffAddressController = TextEditingController(
    text: 'Paranaque City',
  );
  final _dropoffLatController = TextEditingController(text: '14.4793');
  final _dropoffLngController = TextEditingController(text: '121.0198');
  final _recipientNameController = TextEditingController(text: 'Ana Cruz');
  final _recipientContactController = TextEditingController(
    text: '09170000123',
  );
  final _itemDescriptionController = TextEditingController(
    text: 'Documents and small parcel',
  );
  DateTime _pickupDate = DateTime.now().add(const Duration(days: 1));
  DateTime _deliveryDate = DateTime.now().add(const Duration(days: 2));
  TimeWindowPreference? _timeWindowPreference = TimeWindowPreference.morning;
  bool _isSubmitting = false;

  Future<void> _pickDate({
    required DateTime initialDate,
    required ValueChanged<DateTime> onSelected,
  }) async {
    final pickedDate = await showDatePicker(
      context: context,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      initialDate: initialDate,
    );

    if (pickedDate != null) {
      onSelected(pickedDate);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create Booking')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            TextFormField(
              controller: _pickupAddressController,
              decoration: const InputDecoration(labelText: 'Pickup address'),
              validator: (value) => value == null || value.isEmpty
                  ? 'Pickup address is required'
                  : null,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _pickupLatController,
                    decoration: const InputDecoration(
                      labelText: 'Pickup latitude',
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    validator: _validateNumber,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _pickupLngController,
                    decoration: const InputDecoration(
                      labelText: 'Pickup longitude',
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    validator: _validateNumber,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _dropoffAddressController,
              decoration: const InputDecoration(labelText: 'Dropoff address'),
              validator: (value) => value == null || value.isEmpty
                  ? 'Dropoff address is required'
                  : null,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _dropoffLatController,
                    decoration: const InputDecoration(
                      labelText: 'Dropoff latitude',
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    validator: _validateNumber,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _dropoffLngController,
                    decoration: const InputDecoration(
                      labelText: 'Dropoff longitude',
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    validator: _validateNumber,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _recipientNameController,
              decoration: const InputDecoration(labelText: 'Recipient name'),
              validator: (value) => value == null || value.isEmpty
                  ? 'Recipient name is required'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _recipientContactController,
              decoration: const InputDecoration(labelText: 'Recipient contact'),
              validator: (value) => value == null || value.isEmpty
                  ? 'Recipient contact is required'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _itemDescriptionController,
              decoration: const InputDecoration(labelText: 'Item description'),
              validator: (value) => value == null || value.isEmpty
                  ? 'Item description is required'
                  : null,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<TimeWindowPreference?>(
              initialValue: _timeWindowPreference,
              decoration: const InputDecoration(labelText: 'Time window'),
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
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                OutlinedButton.icon(
                  onPressed: () async {
                    await _pickDate(
                      initialDate: _pickupDate,
                      onSelected: (value) =>
                          setState(() => _pickupDate = value),
                    );
                  },
                  icon: const Icon(Icons.calendar_today),
                  label: Text(
                    'Pickup: ${_pickupDate.toIso8601String().slice(0, 10)}',
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    await _pickDate(
                      initialDate: _deliveryDate,
                      onSelected: (value) =>
                          setState(() => _deliveryDate = value),
                    );
                  },
                  icon: const Icon(Icons.event_available),
                  label: Text(
                    'Delivery: ${_deliveryDate.toIso8601String().slice(0, 10)}',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text(
              'This form now posts directly to /bookings using the current member session.',
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _isSubmitting
                  ? null
                  : () async {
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
                        await ref
                            .read(backendRepositoryProvider)
                            .createBooking(
                              token,
                              CreateBookingInput(
                                pickupAddress: _pickupAddressController.text,
                                pickupLat: double.parse(
                                  _pickupLatController.text,
                                ),
                                pickupLng: double.parse(
                                  _pickupLngController.text,
                                ),
                                dropoffAddress: _dropoffAddressController.text,
                                dropoffLat: double.parse(
                                  _dropoffLatController.text,
                                ),
                                dropoffLng: double.parse(
                                  _dropoffLngController.text,
                                ),
                                recipientName: _recipientNameController.text,
                                recipientContact:
                                    _recipientContactController.text,
                                preferredPickupDate: _pickupDate,
                                preferredDeliveryDate: _deliveryDate,
                                itemDescription:
                                    _itemDescriptionController.text,
                                timeWindowPreference: _timeWindowPreference,
                              ),
                            );
                        messenger.showSnackBar(
                          const SnackBar(content: Text('Booking created')),
                        );
                        navigator.pop();
                      } catch (error) {
                        messenger.showSnackBar(
                          SnackBar(content: Text('$error')),
                        );
                      } finally {
                        if (mounted) {
                          setState(() => _isSubmitting = false);
                        }
                      }
                    },
              child: Text(_isSubmitting ? 'Submitting...' : 'Create Booking'),
            ),
          ],
        ),
      ),
    );
  }

  String? _validateNumber(String? value) {
    if (value == null || value.isEmpty) {
      return 'Required';
    }

    if (double.tryParse(value) == null) {
      return 'Enter a valid number';
    }

    return null;
  }
}

extension on String {
  String slice(int start, int end) => substring(start, end);
}
