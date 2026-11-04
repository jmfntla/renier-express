import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../utils/error_messages.dart';
import '../../utils/validators.dart';
import '../../widgets/app_ui.dart';
import 'booking_reschedule_sheet.dart';

class BookingContactsSheet extends ConsumerStatefulWidget {
  const BookingContactsSheet({
    required this.detail,
    required this.accessToken,
    super.key,
  });

  final BookingDetail detail;
  final String accessToken;

  @override
  ConsumerState<BookingContactsSheet> createState() =>
      _BookingContactsSheetState();
}

class _BookingContactsSheetState extends ConsumerState<BookingContactsSheet> {
  final _formKey = GlobalKey<FormState>();
  late final Map<String, String> _original;
  late final Map<String, TextEditingController> _controllers;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final detail = widget.detail;
    _original = {
      'pickupContactName':
          detail.pickupContactName ?? detail.orderedByName ?? '',
      'pickupContactNumber':
          detail.pickupContactNumber ?? detail.orderedByContact ?? '',
      'deliveryContactName': detail.deliveryContactName ?? detail.recipientName,
      'deliveryContactNumber':
          detail.deliveryContactNumber ?? detail.recipientContact,
    };
    _controllers = _original.map(
      (key, value) => MapEntry(key, TextEditingController(text: value)),
    );
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Map<String, String> get _changes {
    final changes = <String, String>{};
    for (final leg in ['pickup', 'delivery']) {
      final editability = leg == 'pickup'
          ? widget.detail.editability.pickup
          : widget.detail.editability.delivery;
      if (editability.locked) continue;
      for (final field in ['Name', 'Number']) {
        final key = '${leg}Contact$field';
        final value = _controllers[key]!.text.trim();
        if (value != _original[key]) changes[key] = value;
      }
    }
    return changes;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final changes = _changes;
    if (changes.isEmpty) return;
    setState(() => _saving = true);
    try {
      final updated = await ref
          .read(backendRepositoryProvider)
          .updateBookingContacts(
            widget.accessToken,
            widget.detail.id,
            pickupContactName: changes['pickupContactName'],
            pickupContactNumber: changes['pickupContactNumber'],
            deliveryContactName: changes['deliveryContactName'],
            deliveryContactNumber: changes['deliveryContactNumber'],
          );
      if (mounted) Navigator.pop(context, updated);
    } catch (error) {
      if (mounted) showErrorSnackBar(context, describeError(ref, error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _leg(bool pickup) {
    final leg = pickup ? 'pickup' : 'delivery';
    final editability = pickup
        ? widget.detail.editability.pickup
        : widget.detail.editability.delivery;
    final message = editability.lockedMessage(leg);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          pickup ? 'Pickup' : 'Delivery',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (message != null) ...[const SizedBox(height: 8), Text(message)],
        const SizedBox(height: 12),
        for (final name in [true, false]) ...[
          Builder(
            builder: (context) {
              final key = name
                  ? TestKeys.bookingContactName(leg)
                  : TestKeys.bookingContactNumber(leg);
              final field = '${leg}Contact${name ? 'Name' : 'Number'}';
              return TestKeys.semantics(
                key,
                TextFormField(
                  key: key,
                  controller: _controllers[field],
                  readOnly: editability.locked || _saving,
                  decoration: InputDecoration(
                    labelText: name ? 'Name' : 'Mobile number',
                  ),
                  keyboardType: name ? TextInputType.name : TextInputType.phone,
                  inputFormatters: name
                      ? InputFormatters.personName()
                      : InputFormatters.phone(),
                  // A value left as it was is not sent, so an older saved
                  // format must not block a change to the other fields.
                  validator: editability.locked
                      ? null
                      : (value) {
                          if ((value ?? '').trim() == _original[field]) {
                            return null;
                          }
                          return name
                              ? Validators.personName(value, label: 'Name')
                              : Validators.philippineMobile(value);
                        },
                  onChanged: (_) => setState(() {}),
                ),
              );
            },
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) => BookingEditSheetFrame(
    title: 'Edit contact details',
    closeButton: TestKeys.semantics(
      TestKeys.bookingContactsClose,
      IconButton(
        key: TestKeys.bookingContactsClose,
        onPressed: _saving ? null : () => Navigator.pop(context),
        icon: const Icon(Icons.close),
      ),
    ),
    children: [
      Form(
        key: _formKey,
        child: Column(children: [_leg(true), _leg(false)]),
      ),
      const SizedBox(height: 8),
      TestKeys.semantics(
        TestKeys.bookingContactsSave,
        ElevatedButton(
          key: TestKeys.bookingContactsSave,
          onPressed: _saving || _changes.isEmpty ? null : _save,
          child: _saving
              ? const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Save changes'),
        ),
      ),
    ],
  );
}
