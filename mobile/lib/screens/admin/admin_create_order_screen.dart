import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../config/design_tokens.dart';
import '../../config/maps_config.dart';
import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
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

class AdminCreateOrderScreen extends ConsumerStatefulWidget {
  const AdminCreateOrderScreen({super.key});

  @override
  ConsumerState<AdminCreateOrderScreen> createState() =>
      _AdminCreateOrderScreenState();
}

class _AdminCreateOrderScreenState
    extends ConsumerState<AdminCreateOrderScreen> {
  static const double _flatDeliveryFeePhp = 100;

  static const _stepTitles = ['Addresses', 'Parcel', 'Schedule', 'Review'];
  final _formKeys = List.generate(3, (_) => GlobalKey<FormState>());
  final _scrollControllers = List.generate(4, (_) => ScrollController());
  int _step = 0;
  bool _editingFromReview = false;
  final _lengthCtrl = TextEditingController();
  final _widthCtrl = TextEditingController();
  final _heightCtrl = TextEditingController();
  WeightUnit _weightUnit = WeightUnit.kg;
  final _weightCtrl = TextEditingController();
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
    for (final controller in _scrollControllers) {
      controller.dispose();
    }
    _lengthCtrl.dispose();
    _widthCtrl.dispose();
    _heightCtrl.dispose();
    _weightCtrl.dispose();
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
    if (_isSubmitting) return;
    for (var stage = 0; stage < _formKeys.length; stage++) {
      if (!(_formKeys[stage].currentState?.validate() ?? false)) {
        _editStage(stage);
        scrollToFirstFormError(_formKeys[stage].currentContext);
        return;
      }
    }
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
        itemLengthCm: Validators.parseDecimal(_lengthCtrl.text)!,
        itemWidthCm: Validators.parseDecimal(_widthCtrl.text)!,
        itemHeightCm: Validators.parseDecimal(_heightCtrl.text)!,
        itemWeightKg: weightKgFrom(_weightCtrl.text, _weightUnit)!,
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
          content: Text(
            'Booking created. Its stops will be batched with the others for its dates.',
          ),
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

  void _goBack() {
    if (_isSubmitting) return;
    if (_step == 0) {
      context.pop();
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _step--;
      _editingFromReview = false;
    });
  }

  void _next() {
    final form = _formKeys[_step];
    if (!(form.currentState?.validate() ?? false)) {
      scrollToFirstFormError(form.currentContext);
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
    if (_isSubmitting) return;
    FocusScope.of(context).unfocus();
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
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      child: stage < 3 ? Form(key: _formKeys[stage], child: content) : content,
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    // The successful API response still returns true to the calling screen.
    canPop: _step == 0 && !_isSubmitting,
    onPopInvokedWithResult: (didPop, result) {
      if (!didPop) _goBack();
    },
    child: Scaffold(
      backgroundColor: AppColors.background,
      bottomNavigationBar: BookingStageNavigation(
        nextKey: _step == 3
            ? TestKeys.adminCreateOrderSubmit
            : TestKeys.adminCreateOrderNext,
        nextLabel: _isSubmitting
            ? 'Creating...'
            : _step == 3
            ? 'Create booking'
            : _editingFromReview
            ? 'Save and review'
            : 'Next',
        onNext: _isSubmitting ? null : (_step == 3 ? _submit : _next),
        backKey: TestKeys.adminCreateOrderBack,
        onBack: _step > 0 && !_isSubmitting ? _goBack : null,
      ),
      body: SafeArea(
        child: Column(
          children: [
            CenteredTitleBar(
              title: 'Create delivery booking',
              leading: TestKeys.semantics(
                TestKeys.adminCreateOrderHeaderBack,
                IconButton(
                  key: TestKeys.adminCreateOrderHeaderBack,
                  tooltip: 'Back',
                  onPressed: _isSubmitting ? null : _goBack,
                  icon: const Icon(Icons.arrow_back_rounded, size: 20),
                ),
              ),
            ),
            Expanded(
              child: BookingStageScaffold(
                header: BookingStepHeader(
                  step: _step,
                  titles: _stepTitles,
                  indicatorKey: TestKeys.adminCreateOrderStepIndicator,
                ),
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
    ),
  );

  List<Widget> _addressFields() => [
    _SectionLabel(label: 'Sender'),
    const SizedBox(height: 12),
    _Field(
      key: TestKeys.adminCreateOrderSenderName,
      controller: _senderNameCtrl,
      label: 'Sender Name *',
      icon: Icons.person_outline_rounded,
      hintText: 'Juan Dela Cruz',
      textCapitalization: TextCapitalization.words,
      inputFormatters: InputFormatters.personName(),
      validator: (value) => Validators.personName(value, label: 'Sender name'),
    ),
    const SizedBox(height: 12),
    _Field(
      key: TestKeys.adminCreateOrderSenderContact,
      controller: _senderContactCtrl,
      label: 'Sender Contact *',
      icon: Icons.phone_rounded,
      hintText: '09171234567',
      keyboardType: TextInputType.phone,
      inputFormatters: InputFormatters.phone(),
      validator: (value) =>
          Validators.philippineMobile(value, label: 'Sender contact'),
    ),
    const SizedBox(height: 24),

    _SectionLabel(label: 'Pickup'),
    const SizedBox(height: 12),
    _Field(
      key: TestKeys.adminCreateOrderPickupAddress,
      controller: _pickupAddrCtrl,
      label: 'Pickup Address *',
      icon: Icons.place_rounded,
      hintText: '24 Rizal St., Brgy. Mojon, Malolos, Bulacan',
      maxLines: 2,
      textCapitalization: TextCapitalization.words,
      inputFormatters: InputFormatters.maxLength(InputRules.addressMaxLength),
      // Editing this address can make the delivery address
      // below a duplicate, or stop being one, and only that
      // field carries the message, so it is re-checked here.
      onChanged: (_) => _revalidateDropoffAddress(),
      validator: (value) => Validators.address(value, label: 'Pickup address'),
    ),
    const SizedBox(height: 24),

    _SectionLabel(label: 'Delivery'),
    const SizedBox(height: 12),
    _Field(
      fieldKey: _dropoffAddrFieldKey,
      key: TestKeys.adminCreateOrderDropoffAddress,
      controller: _dropoffAddrCtrl,
      label: 'Dropoff Address *',
      icon: Icons.adjust_rounded,
      hintText: '88 Katipunan Ave., Brgy. Loyola Heights, Quezon City',
      maxLines: 2,
      textCapitalization: TextCapitalization.words,
      inputFormatters: InputFormatters.maxLength(InputRules.addressMaxLength),
      helperText: 'Different from pickup address',
      validator: _validateDropoffAddress,
    ),
    const SizedBox(height: 24),

    _SectionLabel(label: 'Recipient'),
    const SizedBox(height: 12),
    _Field(
      key: TestKeys.adminCreateOrderRecipientName,
      controller: _recipientNameCtrl,
      label: 'Recipient Name *',
      icon: Icons.person_outline_rounded,
      hintText: 'Maria Santos',
      textCapitalization: TextCapitalization.words,
      inputFormatters: InputFormatters.personName(),
      validator: (value) =>
          Validators.personName(value, label: 'Recipient name'),
    ),
    const SizedBox(height: 12),
    _Field(
      key: TestKeys.adminCreateOrderRecipientContact,
      controller: _recipientContactCtrl,
      label: 'Recipient Contact *',
      icon: Icons.phone_rounded,
      hintText: '09281234567',
      keyboardType: TextInputType.phone,
      inputFormatters: InputFormatters.phone(),
      validator: (value) =>
          Validators.philippineMobile(value, label: 'Recipient contact'),
    ),
    const SizedBox(height: 24),
  ];

  List<Widget> _parcelFields() => [
    ParcelMeasurements(
      lengthController: _lengthCtrl,
      widthController: _widthCtrl,
      heightController: _heightCtrl,
      weightController: _weightCtrl,
      weightUnit: _weightUnit,
      onWeightUnitChanged: (unit) => setState(() => _weightUnit = unit),
      weightUnitKey: TestKeys.adminCreateOrderItemWeightUnit,
      lengthKey: TestKeys.adminCreateOrderItemLength,
      widthKey: TestKeys.adminCreateOrderItemWidth,
      heightKey: TestKeys.adminCreateOrderItemHeight,
      weightKey: TestKeys.adminCreateOrderItemWeight,
    ),
    const SizedBox(height: 24),
    _SectionLabel(label: 'Parcel'),
    const SizedBox(height: 12),
    _Field(
      key: TestKeys.adminCreateOrderItemDescription,
      controller: _itemDescCtrl,
      label: 'Item Description (optional)',
      icon: Icons.inventory_2_outlined,
      hintText: 'Hot Wheels 1:64 cars (x5), boxed',
      maxLines: 2,
      textCapitalization: TextCapitalization.sentences,
      inputFormatters: InputFormatters.maxLength(
        InputRules.itemDescriptionMaxLength,
      ),
      validator: Validators.optionalItemDescription,
    ),
    const SizedBox(height: 12),
    TestKeys.semantics(
      TestKeys.adminCreateOrderPaymentOnDelivery,
      SwitchListTile(
        key: TestKeys.adminCreateOrderPaymentOnDelivery,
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
        color: AppColors.surface,
        borderRadius: const BorderRadius.all(AppRadii.md),
        border: Border.all(color: AppColors.border),
      ),
      child: Text(
        'Flat delivery fee: ${_formatPhp(_flatDeliveryFeePhp)}',
        style: Theme.of(context).textTheme.titleMedium,
      ),
    ),
    if (_paymentOnDelivery) ...[
      const SizedBox(height: 12),
      _Field(
        key: TestKeys.adminCreateOrderCodAmount,
        controller: _codAmountCtrl,
        label: 'Item Amount to Collect *',
        icon: Icons.payments_rounded,
        hintText: '2500.00',
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        textInputAction: TextInputAction.done,
        // The old allow-pattern judged characters one at a
        // time, so "1.2.3" typed left to right was accepted
        // and then failed to parse on submit.
        inputFormatters: InputFormatters.decimal(),
        helperText: 'Excludes delivery fee; max PHP 1,000,000',
        validator: _validateCodAmount,
        prefixText: 'PHP ',
        onChanged: (_) => setState(() {}),
      ),
    ],
    const SizedBox(height: 12),
    Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.primaryTint,
        borderRadius: const BorderRadius.all(AppRadii.md),
        border: Border.all(color: AppColors.border),
      ),
      child: Text(
        'Recipient total due: ${_formatPhp(_recipientTotalDue)}',
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
          color: AppColors.primary,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
    const SizedBox(height: 12),
  ];

  List<Widget> _scheduleFields() => [
    _DateTile(
      key: TestKeys.adminCreateOrderPickupDate,
      label: 'Pickup Date *',
      date: _pickupDate,
      onTap: () => _pickDate(isPickup: true),
    ),
    const SizedBox(height: 16),
    _DateTile(
      key: TestKeys.adminCreateOrderDeliveryDate,
      label: 'Delivery Date *',
      date: _deliveryDate,
      onTap: () => _pickDate(isPickup: false),
    ),
    const SizedBox(height: 16),
    _TimeWindowPicker(
      value: _timeWindow,
      onChanged: (v) => setState(() => _timeWindow = v),
    ),
  ];

  List<Widget> _reviewFields() => [
    BookingReviewSection(
      title: 'Addresses',
      editLabel: 'Edit addresses',
      editKey: TestKeys.adminCreateOrderReviewEditAddresses,
      onEdit: () => _editStage(0),
      children: [
        Text('Sender: ${_senderNameCtrl.text.trim()}'),
        Text('Sender contact: ${_senderContactCtrl.text.trim()}'),
        Text('Pickup: ${_pickupAddrCtrl.text.trim()}'),
        const SizedBox(height: 8),
        Text('Recipient: ${_recipientNameCtrl.text.trim()}'),
        Text('Recipient contact: ${_recipientContactCtrl.text.trim()}'),
        Text('Dropoff: ${_dropoffAddrCtrl.text.trim()}'),
      ],
    ),
    BookingReviewSection(
      title: 'Parcel',
      editLabel: 'Edit parcel',
      editKey: TestKeys.adminCreateOrderReviewEditParcel,
      onEdit: () => _editStage(1),
      children: [
        Text(
          _itemDescCtrl.text.trim().isEmpty
              ? 'Admin-created delivery'
              : _itemDescCtrl.text.trim(),
        ),
        Text(
          'Size: ${_lengthCtrl.text} x ${_widthCtrl.text} x ${_heightCtrl.text} cm',
        ),
        Text('Weight: ${_weightUnit == WeightUnit.kg ? _weightCtrl.text : (int.tryParse(_weightCtrl.text)?.toString() ?? _weightCtrl.text)} ${_weightUnit == WeightUnit.kg ? 'kg' : 'g'}'),
        Text('Cash on delivery: ${_paymentOnDelivery ? "Yes" : "No"}'),
        if (_paymentOnDelivery)
          Text(
            'Item amount: ${_formatPhp(Validators.parseDecimal(_codAmountCtrl.text) ?? 0)}',
          ),
      ],
    ),
    BookingReviewSection(
      title: 'Schedule',
      editLabel: 'Edit schedule',
      editKey: TestKeys.adminCreateOrderReviewEditSchedule,
      onEdit: () => _editStage(2),
      children: [
        Text('Pickup: ${formatShortDate(_pickupDate)}'),
        Text('Delivery: ${formatShortDate(_deliveryDate)}'),
        Text(
          'Preferred time of day: ${_timeWindow == null ? "No preference" : _timeWindow!.name[0].toUpperCase() + _timeWindow!.name.substring(1)}',
        ),
      ],
    ),
    const SizedBox(height: 12),
    Text('Flat delivery fee: ${_formatPhp(_flatDeliveryFeePhp)}'),
    Text(
      'Recipient total due: ${_formatPhp(_recipientTotalDue)}',
      style: Theme.of(context).textTheme.titleMedium?.copyWith(
        color: AppColors.primary,
        fontWeight: FontWeight.w700,
      ),
    ),
  ];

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
      style: Theme.of(context).textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w700,
        color: AppColors.primary,
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    super.key,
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
    return TestKeys.semantics(
      key!,
      TextFormField(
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
          labelStyle: fieldLabelStyle(context),
          floatingLabelStyle: fieldLabelStyle(context),
          hintText: hintText,
          helperText: helperText,
          prefixText: prefixText,
          prefixIcon: Icon(icon, size: 20),
          border: OutlineInputBorder(
            borderRadius: const BorderRadius.all(AppRadii.sm),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: const BorderRadius.all(AppRadii.sm),
            borderSide: const BorderSide(color: AppColors.border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: const BorderRadius.all(AppRadii.sm),
            borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
          ),
          filled: true,
          fillColor: AppColors.surface,
          floatingLabelBehavior: FloatingLabelBehavior.always,
        ),
      ),
    );
  }
}

class _DateTile extends StatelessWidget {
  const _DateTile({
    super.key,
    required this.label,
    required this.date,
    required this.onTap,
  });

  final String label;
  final DateTime date;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TestKeys.semantics(
      key!,
      InkWell(
        onTap: onTap,
        borderRadius: const BorderRadius.all(AppRadii.sm),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: const BorderRadius.all(AppRadii.sm),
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
                    Text(label, style: fieldLabelStyle(context)),
                    const SizedBox(height: 2),
                    Text(
                      formatShortDate(date),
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
      (TimeWindowPreference.morning, 'Morning', Icons.wb_sunny_rounded),
      (TimeWindowPreference.afternoon, 'Afternoon', Icons.wb_cloudy_rounded),
      (TimeWindowPreference.evening, 'Evening', Icons.nights_stay_rounded),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Preferred time of day (optional)',
          style: fieldLabelStyle(context),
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
                  TestKeys.adminCreateOrderTimeWindowOption(pref.name),
                  InkWell(
                    key: TestKeys.adminCreateOrderTimeWindowOption(pref.name),
                    onTap: () => onChanged(selected ? null : pref),
                    borderRadius: const BorderRadius.all(AppRadii.sm),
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
                        borderRadius: const BorderRadius.all(AppRadii.sm),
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
