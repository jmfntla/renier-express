import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../config/design_tokens.dart';
import '../../config/maps_config.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../utils/error_messages.dart';
import '../../utils/philippine_time.dart';
import '../../utils/validators.dart';
import '../../widgets/app_ui.dart';

class AdminCreateOrderScreen extends ConsumerStatefulWidget {
  const AdminCreateOrderScreen({super.key});

  @override
  ConsumerState<AdminCreateOrderScreen> createState() =>
      _AdminCreateOrderScreenState();
}

class _AdminCreateOrderScreenState
    extends ConsumerState<AdminCreateOrderScreen> {
  static const double _flatDeliveryFeePhp = 100;

  final _formKey = GlobalKey<FormState>();
  final _senderNameCtrl = TextEditingController();
  final _senderContactCtrl = TextEditingController();
  final _pickupAddrCtrl = TextEditingController();
  final _dropoffAddrCtrl = TextEditingController();
  final _recipientNameCtrl = TextEditingController();
  final _recipientContactCtrl = TextEditingController();
  final _itemDescCtrl = TextEditingController();
  final _codAmountCtrl = TextEditingController();

  /// Held so editing the pickup address can re-run the delivery address's
  /// validator, which is where the "these are the same place" message lives.
  final _dropoffAddrFieldKey = GlobalKey<FormFieldState<String>>();

  late DateTime _pickupDate;
  late DateTime _deliveryDate;
  TimeWindowPreference? _timeWindow = TimeWindowPreference.morning;
  bool _isSubmitting = false;
  bool _paymentOnDelivery = false;

  @override
  void initState() {
    super.initState();
    final today = philippineToday();
    _pickupDate = today;
    _deliveryDate = today;
    // Pre-fill sender name from admin session
    final session = ref.read(sessionProvider);
    if (session != null) {
      _senderNameCtrl.text = session.fullName;
      _senderContactCtrl.text = session.contactNumber ?? '';
    }
  }

  @override
  void dispose() {
    _senderNameCtrl.dispose();
    _senderContactCtrl.dispose();
    _pickupAddrCtrl.dispose();
    _dropoffAddrCtrl.dispose();
    _recipientNameCtrl.dispose();
    _recipientContactCtrl.dispose();
    _itemDescCtrl.dispose();
    _codAmountCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate({required bool isPickup}) async {
    final today = philippineToday();
    final initial = isPickup ? _pickupDate : _deliveryDate;
    final selected = await showDatePicker(
      context: context,
      initialDate: initial,
      // An order can start today, but never in the past: a backdated pickup
      // date can never be batched. Delivery cannot precede its own pickup.
      firstDate: isPickup ? today : _pickupDate,
      lastDate: addPhilippineDays(today, 60),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(
            context,
          ).colorScheme.copyWith(primary: AppColors.primary),
        ),
        child: child ?? const SizedBox.shrink(),
      ),
    );
    if (selected == null || !mounted) return;
    setState(() {
      if (isPickup) {
        _pickupDate = selected;
        if (_deliveryDate.isBefore(_pickupDate)) {
          _deliveryDate = _pickupDate;
        }
      } else {
        _deliveryDate = selected;
      }
    });
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null) return;

    setState(() => _isSubmitting = true);
    try {
      final repository = ref.read(backendRepositoryProvider);
      // Use fallback hub coordinates when free-text addresses have no geocoding.
      // The backend will assign the nearest hub based on dropoff coords.
      // Admin orders are entered as free text without a map picker, so there
      // are no real pickup coordinates. Derive a small deterministic offset
      // from the pickup address text so admin-created pickups don't all stack
      // on the exact same fallback pin in the Review Batches map preview.
      final pickupOffset = _pickupJitter(_pickupAddrCtrl.text.trim());
      final input = AdminCreateOrderInput(
        senderName: _senderNameCtrl.text.trim(),
        senderContact: _senderContactCtrl.text.trim(),
        pickupAddress: _pickupAddrCtrl.text.trim(),
        pickupLat: MapsConfig.fallbackPickup.latitude + pickupOffset.$1,
        pickupLng: MapsConfig.fallbackPickup.longitude + pickupOffset.$2,
        dropoffAddress: _dropoffAddrCtrl.text.trim(),
        dropoffLat: MapsConfig.fallbackDropoff.latitude,
        dropoffLng: MapsConfig.fallbackDropoff.longitude,
        recipientName: _recipientNameCtrl.text.trim(),
        recipientContact: _recipientContactCtrl.text.trim(),
        preferredPickupDate: _pickupDate,
        preferredDeliveryDate: _deliveryDate,
        itemDescription: _itemDescCtrl.text.trim().isEmpty
            ? 'Admin-created delivery'
            : _itemDescCtrl.text.trim(),
        timeWindowPreference: _timeWindow,
        paymentOnDelivery: _paymentOnDelivery,
        codAmount: _paymentOnDelivery
            ? Validators.parseDecimal(_codAmountCtrl.text)
            : null,
      );
      await repository.adminCreateBooking(token, input);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Order created and added to pending pool.'),
        ),
      );
      context.pop(true);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(describeError(ref, error))));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            CenteredTitleBar(
              title: 'New Manual Delivery',
              leading: IconButton(
                onPressed: () => context.pop(),
                icon: const Icon(Icons.arrow_back_rounded, size: 20),
              ),
            ),
            Expanded(
              child: Form(
                key: _formKey,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                  children: [
                    // Info banner
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.primaryTint,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.info_outline_rounded,
                            size: 18,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'This order skips the member booking form and '
                              'joins the pending pool for its pickup date, '
                              'ready for the next batch run. It does not send '
                              'a rider out the way a member same-day request '
                              'does.',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: AppColors.textPrimary),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    _SectionLabel(label: 'Sender'),
                    const SizedBox(height: 10),
                    _Field(
                      controller: _senderNameCtrl,
                      label: 'Sender Name',
                      icon: Icons.person_outline_rounded,
                      hintText: 'Juan Dela Cruz',
                      textCapitalization: TextCapitalization.words,
                      inputFormatters: InputFormatters.personName(),
                      validator: (value) =>
                          Validators.personName(value, label: 'Sender name'),
                    ),
                    const SizedBox(height: 10),
                    _Field(
                      controller: _senderContactCtrl,
                      label: 'Sender Contact',
                      icon: Icons.phone_outlined,
                      hintText: '09171234567',
                      keyboardType: TextInputType.phone,
                      inputFormatters: InputFormatters.phone(),
                      helperText: 'The rider calls this number at pickup',
                      validator: (value) => Validators.philippineMobile(
                        value,
                        label: 'Sender contact',
                      ),
                    ),
                    const SizedBox(height: 20),

                    _SectionLabel(label: 'Pickup'),
                    const SizedBox(height: 10),
                    _Field(
                      controller: _pickupAddrCtrl,
                      label: 'Pickup Address',
                      icon: Icons.place_outlined,
                      hintText: '24 Rizal St., Brgy. Mojon, Malolos, Bulacan',
                      maxLines: 2,
                      textCapitalization: TextCapitalization.words,
                      inputFormatters: InputFormatters.maxLength(
                        InputRules.addressMaxLength,
                      ),
                      helperText:
                          'House or unit number, street, barangay, city',
                      // Editing this address can make the delivery address
                      // below a duplicate, or stop being one, and only that
                      // field carries the message, so it is re-checked here.
                      onChanged: (_) => _revalidateDropoffAddress(),
                      validator: (value) =>
                          Validators.address(value, label: 'Pickup address'),
                    ),
                    const SizedBox(height: 10),
                    _DateTile(
                      label: 'Pickup Date',
                      date: _pickupDate,
                      onTap: () => _pickDate(isPickup: true),
                    ),
                    const SizedBox(height: 20),

                    _SectionLabel(label: 'Delivery'),
                    const SizedBox(height: 10),
                    _Field(
                      fieldKey: _dropoffAddrFieldKey,
                      controller: _dropoffAddrCtrl,
                      label: 'Dropoff Address',
                      icon: Icons.adjust_rounded,
                      hintText:
                          '88 Katipunan Ave., Brgy. Loyola Heights, Quezon City',
                      maxLines: 2,
                      textCapitalization: TextCapitalization.words,
                      inputFormatters: InputFormatters.maxLength(
                        InputRules.addressMaxLength,
                      ),
                      helperText: 'Must be a different place from the pickup',
                      validator: _validateDropoffAddress,
                    ),
                    const SizedBox(height: 10),
                    _DateTile(
                      label: 'Delivery Date',
                      date: _deliveryDate,
                      onTap: () => _pickDate(isPickup: false),
                    ),
                    const SizedBox(height: 20),

                    _SectionLabel(label: 'Recipient'),
                    const SizedBox(height: 10),
                    _Field(
                      controller: _recipientNameCtrl,
                      label: 'Recipient Name',
                      icon: Icons.person_outline_rounded,
                      hintText: 'Maria Santos',
                      textCapitalization: TextCapitalization.words,
                      inputFormatters: InputFormatters.personName(),
                      validator: (value) =>
                          Validators.personName(value, label: 'Recipient name'),
                    ),
                    const SizedBox(height: 10),
                    _Field(
                      controller: _recipientContactCtrl,
                      label: 'Recipient Contact',
                      icon: Icons.phone_outlined,
                      hintText: '09281234567',
                      keyboardType: TextInputType.phone,
                      inputFormatters: InputFormatters.phone(),
                      helperText: 'The rider calls this number on arrival',
                      validator: (value) => Validators.philippineMobile(
                        value,
                        label: 'Recipient contact',
                      ),
                    ),
                    const SizedBox(height: 20),

                    _SectionLabel(label: 'Preferences'),
                    const SizedBox(height: 10),
                    _Field(
                      controller: _itemDescCtrl,
                      label: 'Item Description (optional)',
                      icon: Icons.inventory_2_outlined,
                      hintText: 'Hot Wheels 1:64 cars (x5), boxed',
                      maxLines: 2,
                      textCapitalization: TextCapitalization.sentences,
                      inputFormatters: InputFormatters.maxLength(
                        InputRules.itemDescriptionMaxLength,
                      ),
                      helperText:
                          'Left blank, the order is filed as '
                          '"Admin-created delivery"',
                      validator: Validators.optionalItemDescription,
                    ),
                    const SizedBox(height: 12),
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
                    const SizedBox(height: 10),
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
                      const SizedBox(height: 10),
                      _Field(
                        controller: _codAmountCtrl,
                        label: 'Item Amount to Collect',
                        icon: Icons.payments_outlined,
                        hintText: '2500.00',
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        textInputAction: TextInputAction.done,
                        // The old allow-pattern judged characters one at a
                        // time, so "1.2.3" typed left to right was accepted
                        // and then failed to parse on submit.
                        inputFormatters: InputFormatters.decimal(),
                        helperText:
                            'Item value only, without the delivery fee. Up to '
                            'PHP 1,000,000.',
                        validator: _validateCodAmount,
                        prefixText: 'PHP ',
                        onChanged: (_) => setState(() {}),
                      ),
                    ],
                    const SizedBox(height: 10),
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
                    const SizedBox(height: 10),
                    _TimeWindowPicker(
                      value: _timeWindow,
                      onChanged: (v) => setState(() => _timeWindow = v),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: ElevatedButton(
                onPressed: _isSubmitting ? null : _submit,
                child: _isSubmitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Create Order'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String? _validateDropoffAddress(String? value) {
    final shape = Validators.address(value, label: 'Dropoff address');
    if (shape != null) {
      return shape;
    }
    // This form has no map picker, so the two pins it submits are the fixed
    // fallbacks, kilometres apart whatever is typed, and the normalized text
    // comparison inside isSameBookingLocation is what actually decides. Handing
    // it the same coordinates the submit will send keeps this check and the
    // backend's looking at one booking rather than two descriptions of one.
    final pickup = _pickupAddrCtrl.text;
    final offset = _pickupJitter(pickup.trim());
    final isSamePlace = isSameBookingLocation(
      pickupAddress: pickup,
      pickupLat: MapsConfig.fallbackPickup.latitude + offset.$1,
      pickupLng: MapsConfig.fallbackPickup.longitude + offset.$2,
      dropoffAddress: value ?? '',
      dropoffLat: MapsConfig.fallbackDropoff.latitude,
      dropoffLng: MapsConfig.fallbackDropoff.longitude,
    );
    return isSamePlace ? sameAddressMessage : null;
  }

  /// Re-checks the delivery address after the pickup address changes, but only
  /// once there is something to check: calling it on an empty box would raise
  /// "Dropoff address is required" against a field the admin has not reached.
  void _revalidateDropoffAddress() {
    if (_dropoffAddrCtrl.text.trim().isNotEmpty) {
      _dropoffAddrFieldKey.currentState?.validate();
    }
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

  /// Deterministic small lat/lng offset (roughly within ~150m) derived from
  /// the pickup address text. Keeps repeated identical addresses consistent
  /// while spreading distinct addresses apart on the map preview.
  (double, double) _pickupJitter(String address) {
    if (address.isEmpty) return (0, 0);
    var hash = 0;
    for (final unit in address.codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    // Map the hash to two small signed offsets in the +/-0.0012 deg range.
    final latOffset = (((hash % 241) - 120) / 100000);
    final lngOffset = ((((hash ~/ 241) % 241) - 120) / 100000);
    return (latOffset, lngOffset);
  }

  double get _recipientTotalDue =>
      _flatDeliveryFeePhp +
      (_paymentOnDelivery
          ? (Validators.parseDecimal(_codAmountCtrl.text) ?? 0)
          : 0);

  String _formatPhp(double amount) => 'PHP ${amount.toStringAsFixed(2)}';
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: Theme.of(
        context,
      ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.label,
    required this.icon,
    required this.hintText,
    this.fieldKey,
    this.keyboardType,
    this.maxLines = 1,
    this.validator,
    this.onChanged,
    this.inputFormatters,
    this.prefixText,
    this.helperText,
    this.textCapitalization = TextCapitalization.none,
    this.textInputAction = TextInputAction.next,
  });

  final TextEditingController controller;
  final String label;
  final IconData icon;

  /// Required rather than optional: every box on this form shows what a filled
  /// one looks like. The admin types these on someone else's behalf, so the
  /// example is the only thing saying what shape the answer takes.
  final String hintText;
  final Key? fieldKey;
  final TextInputType? keyboardType;
  final int maxLines;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onChanged;
  final List<TextInputFormatter>? inputFormatters;
  final String? prefixText;
  final String? helperText;
  final TextCapitalization textCapitalization;
  final TextInputAction textInputAction;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      key: fieldKey,
      controller: controller,
      keyboardType: keyboardType,
      maxLines: maxLines,
      textCapitalization: textCapitalization,
      textInputAction: textInputAction,
      validator: validator,
      // A validated field re-checks itself on every keystroke, so a corrected
      // value clears its error there and then rather than at the next submit
      // (F38/F30).
      autovalidateMode: validator == null
          ? null
          : AutovalidateMode.onUserInteraction,
      onChanged: onChanged,
      inputFormatters: inputFormatters,
      decoration: InputDecoration(
        labelText: label,
        hintText: hintText,
        helperText: helperText,
        helperMaxLines: 2,
        prefixText: prefixText,
        prefixIcon: Icon(icon, size: 20),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColors.primary, width: 2),
        ),
        filled: true,
        fillColor: AppColors.surface,
      ),
    );
  }
}

class _DateTile extends StatelessWidget {
  const _DateTile({
    required this.label,
    required this.date,
    required this.onTap,
  });

  final String label;
  final DateTime date;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.calendar_today_rounded,
              size: 18,
              color: AppColors.textSecondary,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    formatPhilippineCalendarDate(date, 'MMMM d, yyyy'),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: AppColors.textTertiary,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}

class _TimeWindowPicker extends StatelessWidget {
  const _TimeWindowPicker({required this.value, required this.onChanged});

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
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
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
