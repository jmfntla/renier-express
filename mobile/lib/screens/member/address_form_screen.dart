import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/design_tokens.dart';
import '../../config/maps_config.dart';
import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../services/places_service.dart';
import '../../utils/coverage_zone.dart';
import '../../utils/error_messages.dart';
import '../../utils/validators.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/form_scroll.dart';
import 'address_picker_screen.dart';

/// Full-screen add / edit form for one saved pickup or recipient address.
///
/// This used to be an AlertDialog. Five fields, a map hand-off and the
/// keyboard did not fit in one: the Save button scrolled away under the
/// keyboard, and the dialog closed *before* the request went out, so a failed
/// save threw away everything the member had typed. Here [onSubmit] runs while
/// the screen is still open; the screen only pops, with the saved address, once
/// it succeeds.
class AddressFormScreen extends ConsumerStatefulWidget {
  const AddressFormScreen({
    required this.isSender,
    required this.addresses,
    required this.onSubmit,
    this.existing,
    super.key,
  });

  final bool isSender;

  /// The member's other addresses of the same kind, for the duplicate-label
  /// check. Pickup and recipient labels are separate namespaces.
  final List<SavedAddress> addresses;
  final SavedAddress? existing;

  /// Persists the address. Throwing keeps the screen open with the input intact.
  final Future<void> Function(SavedAddress address) onSubmit;

  @override
  ConsumerState<AddressFormScreen> createState() => _AddressFormScreenState();
}

class _AddressFormScreenState extends ConsumerState<AddressFormScreen> {
  /// A nickname, not a sentence. Capped by a formatter rather than an error,
  /// since there is nothing useful to say to someone typing a 60th character
  /// into "Home".
  static const _labelMaxLength = 40;
  static const _senderLabelSuggestions = [
    'Home',
    'Office',
    'Shop',
    'Warehouse',
  ];

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _labelCtrl;
  late final TextEditingController _nameCtrl;
  late final TextEditingController _contactCtrl;
  late final TextEditingController _addressCtrl;
  late final TextEditingController _remarksCtrl;
  double? _latitude;
  double? _longitude;
  bool _saving = false;
  String? _saveError;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _labelCtrl = TextEditingController(text: e?.label ?? '');
    _nameCtrl = TextEditingController(text: e?.personName ?? '');
    _contactCtrl = TextEditingController(text: e?.contactNumber ?? '');
    _addressCtrl = TextEditingController(text: e?.address ?? '');
    _remarksCtrl = TextEditingController(text: e?.remarks ?? '');
    _latitude = e?.lat;
    _longitude = e?.lng;
    // The recipient label suggestion is the name being typed.
    _nameCtrl.addListener(_onNameChanged);
  }

  @override
  void dispose() {
    _nameCtrl.removeListener(_onNameChanged);
    _labelCtrl.dispose();
    _nameCtrl.dispose();
    _contactCtrl.dispose();
    _addressCtrl.dispose();
    _remarksCtrl.dispose();
    super.dispose();
  }

  void _onNameChanged() {
    if (!widget.isSender) setState(() {});
  }

  bool get _hasCoordinates {
    final lat = _latitude;
    final lng = _longitude;
    return lat != null &&
        lng != null &&
        lat.isFinite &&
        lng.isFinite &&
        lat.abs() <= 90 &&
        lng.abs() <= 180 &&
        (lat != 0 || lng != 0);
  }

  bool get _isPinned =>
      _hasCoordinates &&
      _addressCtrl.text.trim().isNotEmpty &&
      !looksLikeCoordinatePair(_addressCtrl.text);

  /// The booking form refuses an address outside the service area, so saving
  /// one here only moved that refusal to the moment the member is mid-booking.
  bool get _isCovered =>
      _isPinned && isWithinRenierExpressCoverage(_latitude!, _longitude!);

  /// True when leaving would throw away something the member typed or picked.
  bool get _isDirty {
    final e = widget.existing;
    return _labelCtrl.text.trim() != (e?.label ?? '').trim() ||
        _nameCtrl.text.trim() != (e?.personName ?? '').trim() ||
        _contactCtrl.text.trim() != (e?.contactNumber ?? '').trim() ||
        _addressCtrl.text.trim() != (e?.address ?? '').trim() ||
        _remarksCtrl.text.trim() != (e?.remarks ?? '').trim() ||
        _latitude != e?.lat ||
        _longitude != e?.lng;
  }

  String? _validateLabel(String? value) {
    final required = Validators.required(value, label: 'Label');
    if (required != null) return required;
    final label = value!.trim();
    final clash = _labelClash(label);
    if (clash != null) {
      return 'You already have an address called ${clash.label.trim()}. '
          'Use a different name, such as ${clash.label.trim()}, Malolos.';
    }
    return null;
  }

  SavedAddress? _labelClash(String label) {
    for (final address in widget.addresses) {
      if (address.id != widget.existing?.id &&
          address.label.trim().toLowerCase() == label.trim().toLowerCase()) {
        return address;
      }
    }
    return null;
  }

  String? _validateAddress(String? value) {
    if (!_hasCoordinates ||
        value == null ||
        value.trim().isEmpty ||
        looksLikeCoordinatePair(value)) {
      return 'Pick this address on the map before saving.';
    }
    if (!_isCovered) return renierExpressCoverageMessage;
    return Validators.address(value, label: 'Address');
  }

  List<String> get _labelSuggestions {
    final candidates = widget.isSender
        ? _senderLabelSuggestions
        : [_nameCtrl.text.trim()];
    return [
      for (final candidate in candidates)
        if (candidate.isNotEmpty &&
            candidate.length <= _labelMaxLength &&
            _labelClash(candidate) == null)
          candidate,
    ];
  }

  Future<void> _pickAddress() async {
    final fallback = widget.isSender
        ? MapsConfig.fallbackPickup
        : MapsConfig.fallbackDropoff;
    final selection = await Navigator.of(context).push<AddressSelection>(
      MaterialPageRoute(
        builder: (_) => AddressPickerScreen(
          title: widget.isSender ? 'Pickup Address' : 'Delivery Address',
          initialAddress: _hasCoordinates ? _addressCtrl.text : '',
          initialLatitude: _hasCoordinates ? _latitude! : fallback.latitude,
          initialLongitude: _hasCoordinates ? _longitude! : fallback.longitude,
        ),
      ),
    );
    if (selection == null || !mounted) return;
    setState(() {
      _addressCtrl.text = selection.address;
      _latitude = selection.latitude;
      _longitude = selection.longitude;
    });
    _formKey.currentState?.validate();
  }

  Future<void> _submit() async {
    if (_saving) return;
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) {
      scrollToFirstFormError(_formKey.currentContext);
      return;
    }
    final address = SavedAddress(
      id:
          widget.existing?.id ??
          DateTime.now().millisecondsSinceEpoch.toString(),
      label: _labelCtrl.text.trim(),
      personName: _nameCtrl.text.trim(),
      contactNumber: _contactCtrl.text.trim(),
      address: _addressCtrl.text.trim(),
      lat: _latitude!,
      lng: _longitude!,
      remarks: _remarksCtrl.text.trim().isNotEmpty
          ? _remarksCtrl.text.trim()
          : null,
    );
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      await widget.onSubmit(address);
      if (!mounted) return;
      Navigator.of(context).pop(address);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveError = describeError(
          ref,
          error,
          fallback: _isEditing
              ? 'Could not update this address. Check your connection and try again.'
              : 'Could not save this address. Check your connection and try again.',
        );
      });
    }
  }

  Future<void> _leave() async {
    if (_saving) return;
    if (!_isDirty) {
      Navigator.of(context).pop();
      return;
    }
    final discard = await showDialog<bool>(
      context: context,
      builder: (_) => AppConfirmationDialog(
        title: _isEditing ? 'Discard changes?' : 'Discard this address?',
        message: _isEditing
            ? 'Your changes to this address will not be saved.'
            : 'What you entered will not be saved.',
        confirmLabel: 'Discard',
        cancelLabel: 'Keep editing',
        destructive: true,
      ),
    );
    if (discard == true && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final title = _isEditing
        ? 'Edit Address'
        : widget.isSender
        ? 'Add Pickup Location'
        : 'Add Recipient';
    final textTheme = Theme.of(context).textTheme;

    return PopScope(
      canPop: !_saving && !_isDirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: AppShell(
        child: Column(
          children: [
            CenteredTitleBar(
              title: title,
              leading: TestKeys.semantics(
                TestKeys.savedAddressesDialogCancel,
                IconButton(
                  key: TestKeys.savedAddressesDialogCancel,
                  tooltip: 'Cancel',
                  onPressed: _saving ? null : _leave,
                  icon: const Icon(Icons.close_rounded),
                ),
              ),
            ),
            Expanded(
              child: Form(
                key: _formKey,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.md,
                    AppSpacing.md,
                    AppSpacing.lg,
                  ),
                  children: [
                    Text(
                      'Fields marked * are required.',
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    _FormSection(
                      icon: Icons.location_on_outlined,
                      title: widget.isSender
                          ? 'Pickup location'
                          : 'Delivery location',
                      children: [
                        TestKeys.semantics(
                          TestKeys.savedAddressesDialogAddress,
                          TextFormField(
                            key: TestKeys.savedAddressesDialogAddress,
                            controller: _addressCtrl,
                            readOnly: true,
                            onTap: _saving ? null : _pickAddress,
                            minLines: 1,
                            maxLines: 3,
                            autovalidateMode:
                                AutovalidateMode.onUserInteraction,
                            decoration: InputDecoration(
                              labelText: 'Address *',
                              floatingLabelBehavior:
                                  FloatingLabelBehavior.always,
                              hintText: 'Tap to pick on the map',
                              suffixIcon: const Icon(Icons.map_outlined),
                              errorMaxLines: 4,
                              helperText: _isCovered
                                  ? 'Inside the Renier Express service area'
                                  : null,
                              helperStyle: textTheme.bodySmall?.copyWith(
                                color: AppStatusColors.success,
                              ),
                            ),
                            validator: _validateAddress,
                          ),
                        ),
                        if (_isPinned) ...[
                          const SizedBox(height: AppSpacing.xs),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              onPressed: _saving ? null : _pickAddress,
                              icon: const Icon(
                                Icons.edit_location_alt_outlined,
                              ),
                              label: const Text('Change on map'),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    _FormSection(
                      icon: Icons.person_outline,
                      title: widget.isSender ? 'Your details' : 'Recipient',
                      children: [
                        TestKeys.semantics(
                          TestKeys.savedAddressesDialogName,
                          TextFormField(
                            key: TestKeys.savedAddressesDialogName,
                            controller: _nameCtrl,
                            enabled: !_saving,
                            textCapitalization: TextCapitalization.words,
                            textInputAction: TextInputAction.next,
                            autofillHints: const [AutofillHints.name],
                            autovalidateMode:
                                AutovalidateMode.onUserInteraction,
                            inputFormatters: InputFormatters.personName(),
                            decoration: InputDecoration(
                              labelText: widget.isSender
                                  ? 'Your name *'
                                  : 'Recipient name *',
                              floatingLabelBehavior:
                                  FloatingLabelBehavior.always,
                              hintText: widget.isSender
                                  ? 'Juan Dela Cruz'
                                  : 'Maria Santos',
                            ),
                            validator: (v) => Validators.personName(
                              v,
                              label: widget.isSender
                                  ? 'Your name'
                                  : 'Recipient name',
                            ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        TestKeys.semantics(
                          TestKeys.savedAddressesDialogContact,
                          TextFormField(
                            key: TestKeys.savedAddressesDialogContact,
                            controller: _contactCtrl,
                            enabled: !_saving,
                            keyboardType: TextInputType.phone,
                            textInputAction: TextInputAction.next,
                            autofillHints: const [
                              AutofillHints.telephoneNumber,
                            ],
                            autovalidateMode:
                                AutovalidateMode.onUserInteraction,
                            inputFormatters: InputFormatters.phone(),
                            decoration: InputDecoration(
                              labelText: widget.isSender
                                  ? 'Your contact *'
                                  : 'Recipient contact *',
                              floatingLabelBehavior:
                                  FloatingLabelBehavior.always,
                              hintText: widget.isSender
                                  ? '09171234567'
                                  : '09281234567',
                              helperText: 'The rider calls this number.',
                            ),
                            // "At least 7 characters" let "1234567" through,
                            // and the whole point of saving a contact is that
                            // a rider can ring it.
                            validator: (v) => Validators.philippineMobile(
                              v,
                              label: widget.isSender
                                  ? 'Your contact'
                                  : 'Recipient contact',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.md),
                    _FormSection(
                      icon: Icons.bookmark_border_rounded,
                      title: 'Save as',
                      children: [
                        TestKeys.semantics(
                          TestKeys.savedAddressesDialogLabel,
                          TextFormField(
                            key: TestKeys.savedAddressesDialogLabel,
                            controller: _labelCtrl,
                            enabled: !_saving,
                            textCapitalization: TextCapitalization.words,
                            textInputAction: TextInputAction.next,
                            autovalidateMode:
                                AutovalidateMode.onUserInteraction,
                            inputFormatters: InputFormatters.maxLength(
                              _labelMaxLength,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Label *',
                              floatingLabelBehavior:
                                  FloatingLabelBehavior.always,
                              hintText: 'Each name must be different',
                              errorMaxLines: 5,
                            ),
                            onChanged: (_) => setState(() {}),
                            validator: _validateLabel,
                          ),
                        ),
                        if (_labelSuggestions.isNotEmpty) ...[
                          const SizedBox(height: AppSpacing.xs),
                          Wrap(
                            spacing: AppSpacing.xs,
                            runSpacing: AppSpacing.xs,
                            children: [
                              for (final suggestion in _labelSuggestions)
                                ChoiceChip(
                                  label: Text(suggestion),
                                  selected:
                                      _labelCtrl.text.trim() == suggestion,
                                  onSelected: _saving
                                      ? null
                                      : (_) {
                                          setState(
                                            () => _labelCtrl.text = suggestion,
                                          );
                                          _formKey.currentState?.validate();
                                        },
                                ),
                            ],
                          ),
                        ],
                        const SizedBox(height: AppSpacing.sm),
                        TestKeys.semantics(
                          TestKeys.savedAddressesDialogNotes,
                          TextFormField(
                            key: TestKeys.savedAddressesDialogNotes,
                            controller: _remarksCtrl,
                            enabled: !_saving,
                            textCapitalization: TextCapitalization.sentences,
                            textInputAction: TextInputAction.done,
                            minLines: 2,
                            maxLines: 4,
                            autovalidateMode:
                                AutovalidateMode.onUserInteraction,
                            inputFormatters: InputFormatters.maxLength(
                              InputRules.notesMaxLength,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Notes for the rider (optional)',
                              floatingLabelBehavior:
                                  FloatingLabelBehavior.always,
                              hintText:
                                  'Green gate beside the sari-sari store, ring twice',
                              hintMaxLines: 2,
                            ),
                            onFieldSubmitted: (_) => _submit(),
                            validator: (v) =>
                                Validators.notes(v, label: 'Notes'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            _SaveBar(
              saving: _saving,
              error: _saveError,
              label: _isEditing ? 'Save' : 'Add',
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}

class _FormSection extends StatelessWidget {
  const _FormSection({
    required this.icon,
    required this.title,
    required this.children,
  });

  final IconData icon;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: AppColors.primary),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          ...children,
        ],
      ),
    );
  }
}

/// Pinned under the form, inside the body rather than in
/// `bottomNavigationBar`, so the Scaffold's keyboard inset lifts it above the
/// keyboard instead of leaving it hidden behind it.
class _SaveBar extends StatelessWidget {
  const _SaveBar({
    required this.saving,
    required this.error,
    required this.label,
    required this.onPressed,
  });

  final bool saving;
  final String? error;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.sm,
      ),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (error != null) ...[
            Semantics(
              liveRegion: true,
              child: Container(
                padding: const EdgeInsets.all(AppSpacing.sm),
                decoration: const BoxDecoration(
                  color: AppStatusColors.errorTint,
                  borderRadius: BorderRadius.all(AppRadii.sm),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      size: 18,
                      color: AppStatusColors.error,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    Expanded(
                      child: Text(
                        error!,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppStatusColors.error,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          TestKeys.semantics(
            TestKeys.savedAddressesDialogSave,
            FilledButton(
              key: TestKeys.savedAddressesDialogSave,
              onPressed: saving ? null : onPressed,
              style: FilledButton.styleFrom(minimumSize: const Size(88, 52)),
              child: saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(label),
            ),
          ),
        ],
      ),
    );
  }
}
