import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/design_tokens.dart';
import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../services/backend_repository.dart';
import '../../utils/error_messages.dart';
import '../../utils/validators.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/form_screen.dart';
import '../../widgets/form_scroll.dart';

/// What [RiderFormScreen] pops with once the save succeeded.
class RiderFormResult {
  const RiderFormResult({required this.fullName, this.temporaryPassword});

  final String fullName;

  /// Only set when a rider was created. It is shown once and never again, so
  /// the caller presents it before doing anything that could fail.
  final String? temporaryPassword;
}

/// Full-screen add / edit form for one rider account.
///
/// This used to be an AlertDialog. It already kept the input when the request
/// failed, but closing it (Cancel or system back) threw away whatever had been
/// typed without asking, and six fields plus the keyboard left the buttons
/// scrolled out of reach on a phone. Coverage zones and the sign-in email are
/// set when the rider is created; `PATCH /admin/riders/:id` cannot change them,
/// so editing shows them read-only.
class RiderFormScreen extends ConsumerStatefulWidget {
  const RiderFormScreen({
    required this.repository,
    required this.token,
    this.rider,
    super.key,
  });

  /// Null to add a rider.
  final AdminRiderSummary? rider;
  final BackendRepository repository;
  final String token;

  @override
  ConsumerState<RiderFormScreen> createState() => _RiderFormScreenState();
}

class _RiderFormScreenState extends ConsumerState<RiderFormScreen> {
  static const _maxCoverageZones = 20;

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _plate;
  final _email = TextEditingController();
  final _zones = TextEditingController();
  bool _saving = false;
  String? _saveError;

  bool get _creating => widget.rider == null;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.rider?.fullName ?? '');
    _phone = TextEditingController(text: widget.rider?.contactNumber ?? '');
    _plate = TextEditingController(text: widget.rider?.vehiclePlate ?? '');
  }

  @override
  void dispose() {
    for (final controller in [_name, _phone, _plate, _email, _zones]) {
      controller.dispose();
    }
    super.dispose();
  }

  // Registration names are stricter than parcel contact names; mirror RegisterDto.
  bool _isRegistrationName(String value) =>
      RegExp(r"^[A-Za-z]+(?:[ '-][A-Za-z]+)*$").hasMatch(value.trim());

  // The server accepts either national or +63 format and removes spaces/hyphens.
  bool _isRegistrationPhone(String value) => RegExp(
    r'^(?:\+63|0)9\d{9}$',
  ).hasMatch(value.trim().replaceAll(RegExp(r'[\s-]'), ''));

  List<String> get _coverageZones => _zones.text
      .split(',')
      .map((zone) => zone.trim())
      .where((zone) => zone.isNotEmpty)
      .toList();

  /// True when leaving would throw away something the admin typed.
  bool get _isDirty {
    final r = widget.rider;
    return _name.text.trim() != (r?.fullName ?? '').trim() ||
        _phone.text.trim() != (r?.contactNumber ?? '').trim() ||
        _plate.text.trim() != (r?.vehiclePlate ?? '').trim() ||
        _email.text.trim().isNotEmpty ||
        _zones.text.trim().isNotEmpty;
  }

  Future<void> _submit() async {
    if (_saving) return;
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) {
      scrollToFirstFormError(_formKey.currentContext);
      return;
    }
    setState(() {
      _saving = true;
      _saveError = null;
    });
    final fullName = _name.text.trim();
    try {
      String? password;
      final rider = widget.rider;
      if (rider == null) {
        final result = await widget.repository.createRider(
          widget.token,
          fullName: fullName,
          contactNumber: _phone.text.trim(),
          email: _email.text.trim().toLowerCase(),
          coverageZone: _coverageZones,
          vehiclePlate: _plate.text.trim(),
        );
        // A cast failure here used to surface as a save error after the rider
        // had been created, inviting a retry that could only collide with the
        // account that now exists. A missing password is recoverable with
        // Reset password from the rider menu.
        password = result['temporaryPassword'] as String?;
      } else {
        await widget.repository.updateRider(
          widget.token,
          rider.id,
          fullName: fullName,
          contactNumber: _phone.text.trim(),
          vehiclePlate: _plate.text.trim(),
        );
      }
      if (!mounted) return;
      Navigator.of(
        context,
      ).pop(RiderFormResult(fullName: fullName, temporaryPassword: password));
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveError = describeError(
          ref,
          error,
          fallback: _creating
              ? 'Could not add this rider. Check your connection and try again.'
              : 'Could not update this rider. Check your connection and try again.',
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
    final discard = await confirmDiscardChanges(
      context,
      title: _creating ? 'Discard this rider?' : 'Discard changes?',
      message: _creating
          ? 'What you entered will not be saved.'
          : 'Your changes to this rider will not be saved.',
    );
    if (discard && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final rider = widget.rider;

    return PopScope(
      canPop: !_saving && !_isDirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: AppShell(
        child: Column(
          children: [
            CenteredTitleBar(
              title: _creating ? 'Add Rider' : 'Edit Rider',
              leading: TestKeys.semantics(
                TestKeys.adminRiderFormCancel,
                IconButton(
                  key: TestKeys.adminRiderFormCancel,
                  tooltip: 'Cancel',
                  onPressed: _saving ? null : _leave,
                  icon: const Icon(LucideIcons.x),
                ),
              ),
            ),
            Expanded(
              child: Form(
                key: _formKey,
                // Rebuilds the PopScope as the admin types, so system back
                // starts asking as soon as there is something to lose.
                onChanged: () => setState(() {}),
                // Not a ListView: a lazily built field that is scrolled out of
                // its cache is not registered with the Form, so validate()
                // would skip it.
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    20,
                    AppSpacing.md,
                    20,
                    AppSpacing.lg,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Fields marked * are required.',
                        style: textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      FormSection(
                        icon: LucideIcons.user,
                        title: 'Identity and contact',
                        children: [
                          TextFormField(
                            key: const ValueKey('rider-fullName'),
                            controller: _name,
                            enabled: !_saving,
                            textCapitalization: TextCapitalization.words,
                            textInputAction: TextInputAction.next,
                            autofillHints: const [AutofillHints.name],
                            decoration: InputDecoration(
                              labelStyle: fieldLabelStyle(context),
                              labelText: 'Full name *',
                              floatingLabelBehavior:
                                  FloatingLabelBehavior.always,
                              hintText: 'Juan Dela Cruz',
                              errorMaxLines: 3,
                            ),
                            validator: (value) =>
                                _isRegistrationName(value ?? '')
                                ? null
                                : 'Full name must contain letters only and may include spaces, apostrophes, or hyphens',
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          TextFormField(
                            key: const ValueKey('rider-contactNumber'),
                            controller: _phone,
                            enabled: !_saving,
                            keyboardType: TextInputType.phone,
                            textInputAction: TextInputAction.next,
                            autofillHints: const [
                              AutofillHints.telephoneNumber,
                            ],
                            decoration: InputDecoration(
                              labelStyle: fieldLabelStyle(context),
                              labelText: 'Contact number *',
                              floatingLabelBehavior:
                                  FloatingLabelBehavior.always,
                              hintText: '09171234567',
                            ),
                            validator: (value) =>
                                _isRegistrationPhone(value ?? '')
                                ? null
                                : 'Enter a valid Philippine mobile number',
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          if (_creating)
                            TextFormField(
                              key: const ValueKey('rider-email'),
                              controller: _email,
                              enabled: !_saving,
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              autofillHints: const [AutofillHints.email],
                              decoration: InputDecoration(
                                labelStyle: fieldLabelStyle(context),
                                labelText: 'Email *',
                                floatingLabelBehavior:
                                    FloatingLabelBehavior.always,
                                hintText: 'rider@example.com',
                                helperText: 'The rider signs in with this.',
                              ),
                              validator: (value) =>
                                  InputRules.email.hasMatch(
                                    (value ?? '').trim(),
                                  )
                                  ? null
                                  : 'Enter a valid email address',
                            )
                          else
                            _ReadOnlyLine(
                              icon: LucideIcons.mail,
                              label: 'Sign-in email',
                              value: rider!.email.isEmpty ? '-' : rider.email,
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      FormSection(
                        icon: LucideIcons.map,
                        title: 'Coverage zones',
                        children: [
                          if (_creating)
                            TextFormField(
                              key: const ValueKey('rider-coverageZone'),
                              controller: _zones,
                              enabled: !_saving,
                              textCapitalization: TextCapitalization.words,
                              textInputAction: TextInputAction.next,
                              decoration: InputDecoration(
                                labelStyle: fieldLabelStyle(context),
                                labelText: 'Coverage zones *',
                                floatingLabelBehavior:
                                    FloatingLabelBehavior.always,
                                hintText: 'Makati, Pasay',
                                helperText:
                                    'Separate areas with commas (maximum 20)',
                              ),
                              validator: (_) => _coverageZones.isEmpty
                                  ? 'Provide at least one coverage zone'
                                  : _coverageZones.length > _maxCoverageZones
                                  ? 'Provide no more than 20 coverage zones'
                                  : null,
                            )
                          else ...[
                            if (rider!.coverageZone.isEmpty)
                              Text(
                                'No coverage zones on record.',
                                style: textTheme.bodyMedium?.copyWith(
                                  color: AppColors.textSecondary,
                                ),
                              )
                            else
                              Wrap(
                                spacing: AppSpacing.xs,
                                runSpacing: AppSpacing.xs,
                                children: [
                                  for (final zone in rider.coverageZone)
                                    Chip(
                                      label: Text(zone),
                                      backgroundColor: AppColors.surfaceAlt,
                                      side: const BorderSide(
                                        color: AppColors.border,
                                      ),
                                      shape: const RoundedRectangleBorder(
                                        borderRadius: BorderRadius.all(
                                          AppRadii.pill,
                                        ),
                                      ),
                                      labelStyle: textTheme.labelSmall
                                          ?.copyWith(
                                            color: AppColors.textSecondary,
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                ],
                              ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              'Zones are set when a rider is added and cannot '
                              'be changed here.',
                              style: textTheme.bodySmall?.copyWith(
                                color: AppColors.textTertiary,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      FormSection(
                        icon: LucideIcons.motorbike,
                        title: 'Vehicle',
                        children: [
                          TextFormField(
                            key: const ValueKey('rider-vehiclePlate'),
                            controller: _plate,
                            enabled: !_saving,
                            textCapitalization: TextCapitalization.characters,
                            textInputAction: TextInputAction.done,
                            decoration: InputDecoration(
                              labelStyle: fieldLabelStyle(context),
                              labelText: 'Vehicle plate (optional)',
                              floatingLabelBehavior:
                                  FloatingLabelBehavior.always,
                              hintText: 'ABC 1234',
                            ),
                            onFieldSubmitted: (_) => _submit(),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            FormSaveBar(
              buttonKey: TestKeys.adminRiderFormSubmit,
              saving: _saving,
              error: _saveError,
              label: _creating ? 'Create Rider' : 'Save',
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}

class _ReadOnlyLine extends StatelessWidget {
  const _ReadOnlyLine({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Row(
      children: [
        Icon(icon, size: 18, color: AppColors.textTertiary),
        const SizedBox(width: AppSpacing.xs),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: fieldLabelStyle(context)),
              Text(
                value,
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
