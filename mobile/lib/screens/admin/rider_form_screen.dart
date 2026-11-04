import 'package:flutter/material.dart';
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
/// scrolled out of reach on a phone. The sign-in email is set when the rider is
/// created and shown read-only afterwards.
///
/// Coverage areas are tick boxes fed by `GET /admin/coverage`, so the admin sees
/// straight away when unticking one would leave it with no rider. The server
/// makes the same check, and its refusal is what actually protects the area.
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
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _plate;
  final _email = TextEditingController();
  CoverageReport? _coverage;
  bool _coverageFailed = false;
  Set<String> _initialAreas = const {};
  Set<String> _selectedAreas = {};
  bool _showAreaError = false;
  bool _saving = false;
  String? _saveError;

  bool get _creating => widget.rider == null;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.rider?.fullName ?? '');
    _phone = TextEditingController(text: widget.rider?.contactNumber ?? '');
    _plate = TextEditingController(text: widget.rider?.vehiclePlate ?? '');
    _loadCoverage();
  }

  Future<void> _loadCoverage() async {
    setState(() => _coverageFailed = false);
    try {
      final report = await widget.repository.adminCoverage(
        widget.token,
        forceRefresh: true,
      );
      if (!mounted) return;
      final riderId = widget.rider?.id;
      final areas = riderId == null
          ? <String>{}
          : {
              for (final area in report.areas)
                if (area.hasRider(riderId)) area.name,
            };
      setState(() {
        _coverage = report;
        _initialAreas = areas;
        _selectedAreas = {...areas};
      });
    } catch (_) {
      if (mounted) setState(() => _coverageFailed = true);
    }
  }

  @override
  void dispose() {
    for (final controller in [_name, _phone, _plate, _email]) {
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

  bool get _areasChanged =>
      _selectedAreas.length != _initialAreas.length ||
      !_selectedAreas.containsAll(_initialAreas);

  /// Ticked areas in list order, the order the server stores them in.
  List<String> get _selectedAreaNames => [
    for (final area in _coverage?.areas ?? const <AreaCoverage>[])
      if (_selectedAreas.contains(area.name)) area.name,
  ];

  /// Active riders in [area] other than the one being edited.
  int _otherRiders(AreaCoverage area) {
    final riderId = widget.rider?.id;
    return area.riders
        .where((rider) => rider.isActive && rider.id != riderId)
        .length;
  }

  /// Areas this edit would leave with no rider. A suspended rider covers
  /// nothing, so taking one out of an area cannot create a gap.
  List<String> get _areasLosingLastRider {
    final rider = widget.rider;
    if (rider == null || !rider.isActive) return const [];
    return [
      for (final area in _coverage?.areas ?? const <AreaCoverage>[])
        if (_initialAreas.contains(area.name) &&
            !_selectedAreas.contains(area.name) &&
            _otherRiders(area) == 0)
          area.name,
    ];
  }

  String? get _areaError {
    final losing = _areasLosingLastRider;
    if (losing.isNotEmpty) {
      return '${losing.join(', ')} would have no rider. Add '
          '${losing.length == 1 ? 'that area' : 'those areas'} to another '
          'rider first.';
    }
    if (_showAreaError && _coverage != null && _selectedAreas.isEmpty) {
      return 'Choose at least one coverage area';
    }
    return null;
  }

  /// True when leaving would throw away something the admin typed.
  bool get _isDirty {
    final r = widget.rider;
    return _name.text.trim() != (r?.fullName ?? '').trim() ||
        _phone.text.trim() != (r?.contactNumber ?? '').trim() ||
        _plate.text.trim() != (r?.vehiclePlate ?? '').trim() ||
        _email.text.trim().isNotEmpty ||
        _areasChanged;
  }

  Future<void> _submit() async {
    if (_saving) return;
    FocusScope.of(context).unfocus();
    final fieldsValid = _formKey.currentState!.validate();
    // Without the list there is nothing to tick, and a new rider needs an area.
    final areasReady = !_creating || _coverage != null;
    setState(() => _showAreaError = true);
    if (!fieldsValid) {
      scrollToFirstFormError(_formKey.currentContext);
      return;
    }
    if (_areaError != null || !areasReady) return;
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
          coverageZone: _selectedAreaNames,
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
          // Unchanged areas are left out, so editing a phone number does not
          // rewrite a rider's stored entries.
          coverageZone: _areasChanged ? _selectedAreaNames : null,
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
                  icon: const Icon(Icons.close_rounded),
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
                        icon: Icons.person_outline_rounded,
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
                              icon: Icons.mail_outline_rounded,
                              label: 'Sign-in email',
                              value: rider!.email.isEmpty ? '-' : rider.email,
                            ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      FormSection(
                        icon: Icons.map_rounded,
                        title: 'Coverage areas',
                        children: [
                          _CoverageAreaPicker(
                            report: _coverage,
                            failed: _coverageFailed,
                            enabled: !_saving,
                            selected: _selectedAreas,
                            otherRiders: _otherRiders,
                            creating: _creating,
                            error: _areaError,
                            unrecognized: rider == null
                                ? const []
                                : _coverage?.ridersNeedingReview
                                          .where((r) => r.id == rider.id)
                                          .expand((r) => r.unrecognizedZones)
                                          .toList() ??
                                      const [],
                            onRetry: _loadCoverage,
                            onChanged: (area, ticked) => setState(() {
                              if (ticked) {
                                _selectedAreas.add(area);
                              } else {
                                _selectedAreas.remove(area);
                              }
                            }),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      FormSection(
                        icon: Icons.two_wheeler_rounded,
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

/// Tick boxes for the bookable areas, each saying who else covers it.
class _CoverageAreaPicker extends StatelessWidget {
  const _CoverageAreaPicker({
    required this.report,
    required this.failed,
    required this.enabled,
    required this.selected,
    required this.otherRiders,
    required this.creating,
    required this.error,
    required this.unrecognized,
    required this.onRetry,
    required this.onChanged,
  });

  final CoverageReport? report;
  final bool failed;
  final bool enabled;
  final Set<String> selected;
  final int Function(AreaCoverage area) otherRiders;
  final bool creating;
  final String? error;
  final List<String> unrecognized;
  final VoidCallback onRetry;
  final void Function(String area, bool ticked) onChanged;

  String _riderCount(AreaCoverage area) {
    final others = otherRiders(area);
    if (others == 0) return creating ? 'No rider yet' : 'No other rider';
    final noun = others == 1 ? 'rider' : 'riders';
    return creating ? '$others $noun' : '$others other $noun';
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final report = this.report;
    if (report == null) {
      if (!failed) {
        return const Padding(
          padding: EdgeInsets.all(AppSpacing.sm),
          child: Center(child: CircularProgressIndicator()),
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            creating
                ? 'Could not load the coverage areas. A new rider needs at '
                      'least one.'
                : 'Could not load the coverage areas. You can still save the '
                      "other details; this rider's areas will not change.",
            style: textTheme.bodyMedium?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          TestKeys.semantics(
            TestKeys.adminRiderFormCoverageRetry,
            TextButton(
              key: TestKeys.adminRiderFormCoverageRetry,
              onPressed: onRetry,
              child: const Text('Try again'),
            ),
          ),
        ],
      );
    }
    final errorText = error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Choose at least one *',
          style: textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
        ),
        for (final area in report.areas)
          TestKeys.semantics(
            TestKeys.adminRiderCoverageArea(area.name),
            // Its own Material: the section card's background would otherwise
            // hide the tile's ink.
            Material(
              type: MaterialType.transparency,
              child: CheckboxListTile(
                key: TestKeys.adminRiderCoverageArea(area.name),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: selected.contains(area.name),
                onChanged: enabled
                    ? (ticked) => onChanged(area.name, ticked ?? false)
                    : null,
                title: Text(area.name),
                subtitle: Text(_riderCount(area)),
              ),
            ),
          ),
        if (errorText != null) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            errorText,
            style: textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.error,
            ),
          ),
        ],
        if (unrecognized.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Not in the area list: ${unrecognized.join(', ')}. These are '
            'removed if you change the ticks above.',
            style: textTheme.bodySmall?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ],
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
