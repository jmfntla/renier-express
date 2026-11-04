import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/design_tokens.dart';
import '../../config/runtime_env.dart';
import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../utils/error_messages.dart';
import '../../utils/philippine_time.dart';
import '../../widgets/app_ui.dart';

class BookingRescheduleSheet extends ConsumerStatefulWidget {
  const BookingRescheduleSheet({
    required this.detail,
    required this.accessToken,
    super.key,
  });

  final BookingDetail detail;
  final String accessToken;

  @override
  ConsumerState<BookingRescheduleSheet> createState() =>
      _BookingRescheduleSheetState();
}

class _BookingRescheduleSheetState
    extends ConsumerState<BookingRescheduleSheet> {
  late String _pickupDate;
  late String _deliveryDate;
  DateTime? _serverEarliestPickupDate;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _pickupDate = widget.detail.pickupDate.substring(0, 10);
    _deliveryDate = widget.detail.deliveryDate.substring(0, 10);
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    try {
      final settings = await ref
          .read(backendRepositoryProvider)
          .businessSettings(widget.accessToken);
      if (!mounted) return;
      setState(() {
        _serverEarliestPickupDate = DateTime.tryParse(
          settings.earliestBookablePickupDate ?? '',
        );
      });
    } catch (_) {
      // As in booking creation, the server still validates the fallback date.
    }
  }

  DateTime get _earliestPickupDate {
    final today = philippineToday();
    if (RuntimeEnv.env == 'test') return today;
    final fallback = addPhilippineDays(today, 1);
    final server = _serverEarliestPickupDate;
    return server != null && server.isAfter(fallback) ? server : fallback;
  }

  bool get _changed =>
      _pickupDate != widget.detail.pickupDate.substring(0, 10) ||
      _deliveryDate != widget.detail.deliveryDate.substring(0, 10);

  // Keys are `yyyy-MM-dd`, so string order is date order.
  bool get _datesInOrder => _deliveryDate.compareTo(_pickupDate) >= 0;

  Future<void> _pickDate(bool pickup) async {
    final firstDate = pickup ? _earliestPickupDate : philippineToday();
    final current = DateTime.parse(pickup ? _pickupDate : _deliveryDate);
    final initial = current.isBefore(firstDate) ? firstDate : current;
    final limit = addPhilippineDays(firstDate, 60);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: firstDate,
      lastDate: initial.isAfter(limit) ? initial : limit,
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (pickup) {
        _pickupDate = philippineDateKey(picked);
      } else {
        _deliveryDate = philippineDateKey(picked);
      }
    });
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final repository = ref.read(backendRepositoryProvider);
      final updated = await repository.rescheduleBooking(
        widget.accessToken,
        widget.detail.id,
        pickupDate: _pickupDate != widget.detail.pickupDate.substring(0, 10)
            ? _pickupDate
            : null,
        deliveryDate:
            _deliveryDate != widget.detail.deliveryDate.substring(0, 10)
            ? _deliveryDate
            : null,
      );
      if (mounted) Navigator.pop(context, updated);
    } catch (error) {
      if (mounted) showErrorSnackBar(context, describeError(ref, error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _row(bool pickup) {
    final leg = pickup ? 'pickup' : 'delivery';
    final editability = pickup
        ? widget.detail.editability.pickup
        : widget.detail.editability.delivery;
    final label = pickup ? 'Pickup' : 'Delivery';
    final date = pickup ? _pickupDate : _deliveryDate;
    final message = editability.lockedMessage(leg);
    if (editability.locked) {
      return ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text('$label: ${formatPhilippineRaw(date, 'MMM d, yyyy')}'),
        subtitle: message == null ? null : Text(message),
      );
    }
    final key = pickup
        ? TestKeys.bookingReschedulePickup
        : TestKeys.bookingRescheduleDelivery;
    return TestKeys.semantics(
      key,
      OutlinedButton.icon(
        key: key,
        onPressed: _saving ? null : () => _pickDate(pickup),
        icon: const Icon(Icons.calendar_today_outlined),
        label: Text('$label: ${formatPhilippineRaw(date, 'MMM d, yyyy')}'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => BookingEditSheetFrame(
    title: 'Reschedule',
    closeButton: TestKeys.semantics(
      TestKeys.bookingRescheduleClose,
      IconButton(
        key: TestKeys.bookingRescheduleClose,
        onPressed: _saving ? null : () => Navigator.pop(context),
        icon: const Icon(Icons.close),
      ),
    ),
    children: [
      _row(true),
      const SizedBox(height: 12),
      _row(false),
      if (!_datesInOrder) ...[
        const SizedBox(height: 12),
        Text(
          'Delivery must be on or after the pickup date.',
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
      ],
      const SizedBox(height: 20),
      TestKeys.semantics(
        TestKeys.bookingRescheduleSave,
        ElevatedButton(
          key: TestKeys.bookingRescheduleSave,
          onPressed: _saving || !_changed || !_datesInOrder ? null : _save,
          child: _saving
              ? const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Reschedule'),
        ),
      ),
    ],
  );
}

class BookingEditSheetFrame extends StatelessWidget {
  const BookingEditSheetFrame({
    required this.title,
    required this.closeButton,
    required this.children,
    super.key,
  });

  final String title;
  final Widget closeButton;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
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
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              closeButton,
            ],
          ),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    ),
  );
}
