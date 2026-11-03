import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../config/design_tokens.dart';
import '../../config/test_keys.dart';
import '../../providers/session_provider.dart';
import '../../utils/error_messages.dart';
import '../../utils/validators.dart';
import '../../widgets/app_ui.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key, this.initialInviteCode});

  final String? initialInviteCode;

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKeys = List.generate(4, (_) => GlobalKey<FormState>());
  static const _stepTitles = [
    'Details',
    'Password',
    'Verify membership',
    'Review',
  ];
  int _step = 0;
  bool _editingFromReview = false;

  final _inviteCodeController = TextEditingController();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _contactController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _agreedToTerms = false;
  bool _isSubmitting = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  String? _error;
  XFile? _dcphIdPhoto;
  late final TapGestureRecognizer _termsRecognizer;
  late final TapGestureRecognizer _privacyRecognizer;

  GlobalKey<FormState> get _formKey => _formKeys[_step];

  @override
  void initState() {
    super.initState();
    _inviteCodeController.text = widget.initialInviteCode?.trim() ?? '';
    _termsRecognizer = TapGestureRecognizer()
      ..onTap = () => context.push('/terms-of-service');
    // F29: the consent box names the Privacy Policy, so the document has to be
    // openable from here. Its route is allowed for signed-out visitors in
    // `app.dart`'s redirect alongside /terms-of-service.
    _privacyRecognizer = TapGestureRecognizer()
      ..onTap = () => context.push('/privacy-policy');
  }

  @override
  void dispose() {
    _termsRecognizer.dispose();
    _privacyRecognizer.dispose();
    _inviteCodeController.dispose();
    _nameController.dispose();
    _emailController.dispose();
    _contactController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _pickDcphIdPhoto(ImageSource source) async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: source,
      maxWidth: 1200,
      maxHeight: 1200,
      imageQuality: 85,
    );
    if (picked != null) {
      setState(() => _dcphIdPhoto = picked);
    }
  }

  Future<void> _chooseDcphIdPhotoSource() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: AppRadii.md),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Add DCPH ID Photo',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 16),
              TestKeys.semantics(
                TestKeys.registerPhotoCamera,
                ListTile(
                  key: TestKeys.registerPhotoCamera,
                  contentPadding: EdgeInsets.zero,
                  leading: const IconTile.neutral(
                    icon: Icons.photo_camera_outlined,
                  ),
                  title: const Text('Take a Photo'),
                  onTap: () => Navigator.of(context).pop(ImageSource.camera),
                ),
              ),
              TestKeys.semantics(
                TestKeys.registerPhotoGallery,
                ListTile(
                  key: TestKeys.registerPhotoGallery,
                  contentPadding: EdgeInsets.zero,
                  leading: const IconTile.neutral(
                    icon: Icons.photo_library_outlined,
                  ),
                  title: const Text('Choose Existing Photo'),
                  onTap: () => Navigator.of(context).pop(ImageSource.gallery),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (source == null) {
      return;
    }

    await _pickDcphIdPhoto(source);
  }

  Future<void> _submit() async {
    final inviteCode = _inviteCodeController.text.trim();
    // The terms agreement is validated by its own FormField, so an unticked
    // box fails this call and stops the submit exactly as before.
    if (!_formKey.currentState!.validate()) {
      return;
    }
    if (!_hasVerificationMethod(inviteCode)) {
      setState(() {
        _error =
            'Upload your DCPH ID photo or enter a valid invite code to continue.';
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _error = null;
    });

    try {
      String? dcphIdPhotoPath;
      if (_dcphIdPhoto != null) {
        dcphIdPhotoPath = await ref
            .read(uploadServiceProvider)
            .uploadRegistrationDcphId(file: _dcphIdPhoto!);
      }

      await ref
          .read(sessionProvider.notifier)
          .register(
            inviteCode: inviteCode,
            fullName: _nameController.text.trim(),
            email: _emailController.text.trim(),
            contactNumber: _normalizePhilippinePhoneNumber(
              _contactController.text,
            ),
            password: _passwordController.text,
            dcphIdPhotoPath: dcphIdPhotoPath,
          );
      if (mounted) {
        context.go('/member');
      }
    } catch (error) {
      setState(() => _error = describeError(ref, error));
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  void _goToStep(int step) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _step = step;
      _error = null;
    });
  }

  void _back() {
    if (_isSubmitting) return;
    _editingFromReview = false;
    if (_step > 0) {
      _goToStep(_step - 1);
    } else {
      context.go('/login');
    }
  }

  void _next() {
    if (!_formKey.currentState!.validate()) return;
    if (_step == 2 &&
        !_hasVerificationMethod(_inviteCodeController.text.trim())) {
      setState(() {
        _error =
            'Upload your DCPH ID photo or enter a valid invite code to continue.';
      });
      return;
    }
    final next = _editingFromReview ? 3 : _step + 1;
    _editingFromReview = false;
    _goToStep(next);
  }

  void _editStep(int step) {
    _editingFromReview = true;
    _goToStep(step);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _step == 0 && !_isSubmitting,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _back();
      },
      child: AppShell(
        child: Column(
          children: [
            CenteredTitleBar(
              title: 'Create Account',
              leading: TestKeys.semantics(
                TestKeys.registerHeaderBack,
                IconButton(
                  key: TestKeys.registerHeaderBack,
                  tooltip: 'Back',
                  onPressed: _isSubmitting ? null : _back,
                  icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
                ),
              ),
            ),
            Expanded(
              child: ListView(
                key: ValueKey(_step),
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                children: [
                  TestKeys.semantics(
                    TestKeys.registerStepIndicator,
                    Semantics(
                      key: TestKeys.registerStepIndicator,
                      liveRegion: true,
                      child: Text(
                        'Step ${_step + 1} of 4: ${_stepTitles[_step]}',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(value: (_step + 1) / 4),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    children: [
                      for (var i = 0; i < _stepTitles.length; i++)
                        Text(
                          '${i + 1}. ${_stepTitles[i]}',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: i == _step
                                    ? AppColors.primary
                                    : AppColors.textSecondary,
                                fontWeight: i == _step
                                    ? FontWeight.w700
                                    : FontWeight.normal,
                              ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text('* Required'),
                  const SizedBox(height: 16),
                  Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_step == 0) ..._detailsFields(),
                        if (_step == 1) ..._passwordFields(),
                        if (_step == 2) ..._verificationFields(),
                        if (_step == 3) ..._reviewFields(),
                      ],
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 8),
                    _MessageBanner(message: _error!),
                  ],
                  const SizedBox(height: 16),
                  if (_step == 3)
                    TestKeys.semantics(
                      TestKeys.registerSubmit,
                      ElevatedButton(
                        key: TestKeys.registerSubmit,
                        onPressed: _isSubmitting ? null : _submit,
                        child: Text(
                          _isSubmitting ? 'Registering...' : 'Submit',
                        ),
                      ),
                    )
                  else
                    TestKeys.semantics(
                      TestKeys.registerNext,
                      ElevatedButton(
                        key: TestKeys.registerNext,
                        onPressed: _next,
                        child: Text(
                          _editingFromReview ? 'Save and review' : 'Next',
                        ),
                      ),
                    ),
                  if (_step > 0) ...[
                    const SizedBox(height: 8),
                    TestKeys.semantics(
                      TestKeys.registerBack,
                      OutlinedButton(
                        key: TestKeys.registerBack,
                        onPressed: _isSubmitting ? null : _back,
                        child: const Text('Back'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _detailsFields() => [
    _LabeledField(
      label: 'Full name *',
      child: TestKeys.semantics(
        TestKeys.registerFullName,
        TextFormField(
          key: TestKeys.registerFullName,
          controller: _nameController,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          validator: (value) => Validators.registrationName(value),
          decoration: const InputDecoration(
            hintText: 'Juan Dela Cruz',
            helperText: 'As printed on your DCPH ID',
          ),
        ),
      ),
    ),
    _LabeledField(
      label: 'Email *',
      child: TestKeys.semantics(
        TestKeys.registerEmail,
        TextFormField(
          key: TestKeys.registerEmail,
          controller: _emailController,
          keyboardType: TextInputType.emailAddress,
          textCapitalization: TextCapitalization.none,
          textInputAction: TextInputAction.next,
          autocorrect: false,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          inputFormatters: InputFormatters.maxLength(InputRules.emailMaxLength),
          validator: Validators.email,
          decoration: const InputDecoration(
            hintText: 'juan.delacruz@gmail.com',
          ),
        ),
      ),
    ),
    _LabeledField(
      label: 'Phone number *',
      child: TestKeys.semantics(
        TestKeys.registerContact,
        TextFormField(
          key: TestKeys.registerContact,
          controller: _contactController,
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.next,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          inputFormatters: InputFormatters.phone(),
          validator: Validators.philippineMobile,
          decoration: const InputDecoration(
            hintText: '09171234567',
            helperText: '11 digits, starting with 09',
          ),
        ),
      ),
    ),
  ];

  List<Widget> _passwordFields() => [
    _LabeledField(
      label: 'Password *',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TestKeys.semantics(
            TestKeys.registerPassword,
            TextFormField(
              key: TestKeys.registerPassword,
              controller: _passwordController,
              obscureText: _obscurePassword,
              textInputAction: TextInputAction.next,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              onChanged: (_) => setState(() {}),
              validator: Validators.password,
              decoration: InputDecoration(
                // No example password here: a hint under a password box
                // is a suggestion, and the checklist below already
                // shows the shape without proposing one to reuse.
                hintText: 'Create a password',
                suffixIcon: TestKeys.semantics(
                  TestKeys.registerPasswordVisibility,
                  IconButton(
                    key: TestKeys.registerPasswordVisibility,
                    tooltip: _obscurePassword
                        ? 'Show password'
                        : 'Hide password',
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          _PasswordCriteriaCard(password: _passwordController.text),
        ],
      ),
    ),
    _LabeledField(
      label: 'Confirm password *',
      child: TestKeys.semantics(
        TestKeys.registerConfirmPassword,
        TextFormField(
          key: TestKeys.registerConfirmPassword,
          controller: _confirmPasswordController,
          obscureText: _obscureConfirmPassword,
          textInputAction: TextInputAction.done,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          validator: (value) => Validators.confirmPassword(
            value,
            original: _passwordController.text,
          ),
          decoration: InputDecoration(
            hintText: 'Re-enter password',
            suffixIcon: TestKeys.semantics(
              TestKeys.registerConfirmVisibility,
              IconButton(
                key: TestKeys.registerConfirmVisibility,
                tooltip: _obscureConfirmPassword
                    ? 'Show password'
                    : 'Hide password',
                onPressed: () => setState(() {
                  _obscureConfirmPassword = !_obscureConfirmPassword;
                }),
                icon: Icon(
                  _obscureConfirmPassword
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  ];

  List<Widget> _verificationFields() => [
    Text('Membership verification *', style: fieldLabelStyle(context)),
    const SizedBox(height: 8),
    const Text('Provide a DCPH ID photo or an invite code to continue.'),
    const SizedBox(height: 12),
    Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppStatusColors.confirmedTint,
        borderRadius: const BorderRadius.all(AppRadii.sm),
        border: Border.all(
          color: AppStatusColors.confirmed.withValues(alpha: 0.28),
        ),
      ),
      child: Text(
        _verificationBannerText(),
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: AppStatusColors.confirmed),
      ),
    ),
    const SizedBox(height: 16),
    _LabeledField(
      label: 'DCPH ID photo (optional)',
      child: Semantics(
        button: true,
        label: 'Add or change DCPH ID photo',
        child: TestKeys.semantics(
          TestKeys.registerPickPhoto,
          GestureDetector(
            key: TestKeys.registerPickPhoto,
            onTap: _isSubmitting ? null : _chooseDcphIdPhotoSource,
            child: Container(
              height: 140,
              decoration: BoxDecoration(
                color: AppColors.surfaceAlt,
                borderRadius: const BorderRadius.all(AppRadii.sm),
                border: Border.all(
                  color: _dcphIdPhoto != null
                      ? AppStatusColors.success
                      : AppColors.border,
                ),
              ),
              child: _dcphIdPhoto != null
                  ? ClipRRect(
                      borderRadius: const BorderRadius.all(AppRadii.sm),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.file(
                            File(_dcphIdPhoto!.path),
                            fit: BoxFit.cover,
                          ),
                          Positioned(
                            top: 8,
                            right: 8,
                            child: Material(
                              color: AppColors.ink.withValues(alpha: 0.54),
                              borderRadius: BorderRadius.circular(20),
                              child: TestKeys.semantics(
                                TestKeys.registerRemovePhoto,
                                InkWell(
                                  key: TestKeys.registerRemovePhoto,
                                  borderRadius: BorderRadius.circular(20),
                                  onTap: () =>
                                      setState(() => _dcphIdPhoto = null),
                                  child: const Padding(
                                    padding: EdgeInsets.all(6),
                                    child: Icon(
                                      Icons.close_rounded,
                                      color: AppColors.surface,
                                      size: 18,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  // F28: the label sat hard against the box's border on a
                  // narrow screen. It now has its own inset and wraps
                  // centred inside it instead of touching the edge.
                  : Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.photo_camera_outlined,
                            size: 32,
                            color: AppColors.textTertiary,
                          ),
                          const SizedBox(height: 8),
                          Flexible(
                            child: Text(
                              'Tap to take or upload your DCPH ID photo',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: AppColors.textSecondary),
                            ),
                          ),
                        ],
                      ),
                    ),
            ),
          ),
        ),
      ),
    ),
    _LabeledField(
      label: 'Invite code (optional)',
      child: TestKeys.semantics(
        TestKeys.registerInviteCode,
        TextFormField(
          key: TestKeys.registerInviteCode,
          controller: _inviteCodeController,
          autocorrect: false,
          enableSuggestions: false,
          textCapitalization: TextCapitalization.none,
          textInputAction: TextInputAction.next,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          onChanged: (_) => setState(() {}),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9]')),
            LengthLimitingTextInputFormatter(10),
          ],
          validator: (value) {
            final trimmed = value?.trim() ?? '';
            if (trimmed.isEmpty) {
              return null;
            }
            if (trimmed.length != 10) {
              return 'Enter the full 10-character invite code';
            }
            if (!RegExp(r'[A-Z]').hasMatch(trimmed) ||
                !RegExp(r'[a-z]').hasMatch(trimmed) ||
                !RegExp(r'\d').hasMatch(trimmed)) {
              return 'Invite code must include uppercase, lowercase, and a number';
            }
            return null;
          },
          decoration: const InputDecoration(
            hintText: 'Ab3dE6fGh1',
            helperText:
                'Use an invite code if you do not have a DCPH ID photo. Invite codes: Renier Express on Facebook',
            helperMaxLines: 3,
          ),
        ),
      ),
    ),
  ];

  List<Widget> _reviewFields() => [
    _reviewSection(
      title: 'Details',
      step: 0,
      editKey: TestKeys.registerReviewEditDetails,
      children: [
        _reviewValue('Full name', _nameController.text.trim()),
        _reviewValue('Email', _emailController.text.trim()),
        _reviewValue('Phone number', _contactController.text.trim()),
      ],
    ),
    _reviewSection(
      title: 'Password',
      step: 1,
      editKey: TestKeys.registerReviewEditPassword,
      children: const [Text('Password set')],
    ),
    _reviewSection(
      title: 'Verify membership',
      step: 2,
      editKey: TestKeys.registerReviewEditMembership,
      children: [
        if (_dcphIdPhoto != null) const Text('DCPH ID photo added'),
        if (_inviteCodeController.text.trim().isNotEmpty)
          _reviewValue('Invite code', _inviteCodeController.text.trim()),
        const SizedBox(height: 8),
        Text(_verificationBannerText()),
      ],
    ),
    // The terms box is a form field like any other, so ticking it
    // re-runs the validator and clears the error immediately instead
    // of leaving it up until the next submit (F30).
    FormField<bool>(
      initialValue: _agreedToTerms,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      validator: (value) =>
          (value ?? false) ? null : 'You need to accept the terms to continue.',
      builder: (termsField) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TestKeys.semantics(
            TestKeys.registerTerms,
            CheckboxListTile(
              key: TestKeys.registerTerms,
              value: _agreedToTerms,
              onChanged: (value) {
                final agreed = value ?? false;
                setState(() => _agreedToTerms = agreed);
                termsField.didChange(agreed);
              },
              controlAffinity: ListTileControlAffinity.leading,
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'I agree to the Terms of Service and Privacy Policy *',
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text.rich(
            TextSpan(
              text: 'Read the ',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
              children: [
                TextSpan(
                  text: 'Terms of Service',
                  recognizer: _termsRecognizer,
                  style: _consentLinkStyle(context),
                ),
                const TextSpan(text: ' and the '),
                TextSpan(
                  text: 'Privacy Policy',
                  recognizer: _privacyRecognizer,
                  style: _consentLinkStyle(context),
                ),
                const TextSpan(text: ' before creating an account.'),
              ],
            ),
          ),
          if (termsField.hasError) ...[
            const SizedBox(height: 8),
            _MessageBanner(message: termsField.errorText!),
          ],
        ],
      ),
    ),
  ];

  Widget _reviewValue(String label, String value) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        Text(value, style: Theme.of(context).textTheme.bodyLarge),
      ],
    ),
  );

  Widget _reviewSection({
    required String title,
    required int step,
    required Key editKey,
    required List<Widget> children,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              TestKeys.semantics(
                editKey,
                TextButton(
                  key: editKey,
                  onPressed: _isSubmitting ? null : () => _editStep(step),
                  child: Text(
                    step == 2
                        ? 'Edit membership'
                        : 'Edit ${title.toLowerCase()}',
                  ),
                ),
              ),
            ],
          ),
          ...children,
        ],
      ),
    ),
  );

  /// Shared by both consent links so Terms and Privacy Policy read as the same
  /// kind of control.
  TextStyle? _consentLinkStyle(BuildContext context) {
    return Theme.of(context).textTheme.bodySmall?.copyWith(
      color: AppColors.primary,
      fontWeight: FontWeight.w700,
    );
  }

  bool _hasVerificationMethod(String inviteCode) {
    return _dcphIdPhoto != null || inviteCode.isNotEmpty;
  }

  String _verificationBannerText() {
    final inviteCode = _inviteCodeController.text.trim();
    if (inviteCode.isNotEmpty) {
      return 'Auto-approved; code valid once, for 20 min';
    }
    if (_dcphIdPhoto != null) {
      return 'Admin review required before booking';
    }
    return 'DCPH ID photo or admin invite code required';
  }

  String _normalizePhilippinePhoneNumber(String value) {
    return value.trim();
  }
}

/// The inline message box used for form-level errors (verification method,
/// terms agreement, and failures coming back from the API).
class _MessageBanner extends StatelessWidget {
  const _MessageBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppStatusColors.errorTint,
        borderRadius: const BorderRadius.all(AppRadii.sm),
        border: Border.all(
          color: AppStatusColors.error.withValues(alpha: 0.28),
        ),
      ),
      child: Text(
        message,
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: AppStatusColors.error),
      ),
    );
  }
}

class _LabeledField extends StatelessWidget {
  const _LabeledField({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: fieldLabelStyle(context)),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

class _PasswordCriteriaCard extends StatelessWidget {
  const _PasswordCriteriaCard({required this.password});

  final String password;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: const BorderRadius.all(AppRadii.md),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Password must include:',
            style: textTheme.bodySmall?.copyWith(
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          for (final rule in PasswordRule.values)
            _PasswordCriteriaRow(
              label: rule.label,
              met: rule.isMetBy(password),
            ),
        ],
      ),
    );
  }
}

class _PasswordCriteriaRow extends StatelessWidget {
  const _PasswordCriteriaRow({required this.label, required this.met});

  final String label;
  final bool met;

  @override
  Widget build(BuildContext context) {
    final color = met ? AppStatusColors.success : AppColors.textSecondary;

    return Semantics(
      label: '$label: ${met ? 'met' : 'not met'}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          children: [
            Icon(
              met ? Icons.check_circle_outline_outlined : Icons.radio_button_unchecked_rounded,
              size: 16,
              color: color,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
