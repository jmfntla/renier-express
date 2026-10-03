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
  final _formKey = GlobalKey<FormState>();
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
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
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
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 6),
              Text(
                'Choose how you want to upload your ID photo.',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 16),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.camera_alt_outlined),
                title: const Text('Take a Photo'),
                subtitle: const Text('Open the camera and capture your ID'),
                onTap: () => Navigator.of(context).pop(ImageSource.camera),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.photo_library_outlined),
                title: const Text('Choose Existing Photo'),
                subtitle: const Text('Pick an ID photo from your gallery'),
                onTap: () => Navigator.of(context).pop(ImageSource.gallery),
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

  @override
  Widget build(BuildContext context) {
    // A selected photo's expanding Stack needs a bounded frame; only the text
    // prompt grows with the font size.
    final hasSelectedIdPhoto = _dcphIdPhoto != null;
    return AppShell(
      child: Form(
        key: _formKey,
        child: Column(
          children: [
            CenteredTitleBar(
              title: 'Create Account',
              leading: IconButton(
                onPressed: () => context.go('/login'),
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                children: [
                  const SizedBox(height: 20),
                  Text(
                    'Join the trusted delivery service for DCPH collectors. Upload your DCPH ID photo for standard verification, or use an admin invite code if you do not have a photo available.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'DCPH Verification',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF7FF),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _verificationBannerText(),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  const SizedBox(height: 16),
                  _LabeledField(
                    label: 'DCPH ID Photo (Primary)',
                    child: GestureDetector(
                      onTap: _isSubmitting ? null : _chooseDcphIdPhotoSource,
                      child: Container(
                        height: hasSelectedIdPhoto ? 140 : null,
                        constraints: const BoxConstraints(minHeight: 140),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceAlt,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _dcphIdPhoto != null
                                ? AppColors.teal
                                : AppColors.textTertiary.withValues(alpha: 0.3),
                          ),
                        ),
                        child: _dcphIdPhoto != null
                            ? ClipRRect(
                                borderRadius: BorderRadius.circular(11),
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
                                        color: Colors.black54,
                                        borderRadius: BorderRadius.circular(20),
                                        child: InkWell(
                                          borderRadius: BorderRadius.circular(
                                            20,
                                          ),
                                          onTap: () => setState(
                                            () => _dcphIdPhoto = null,
                                          ),
                                          child: const Padding(
                                            padding: EdgeInsets.all(6),
                                            child: Icon(
                                              Icons.close_rounded,
                                              color: Colors.white,
                                              size: 18,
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
                                      Icons.add_a_photo_outlined,
                                      size: 32,
                                      color: AppColors.textTertiary,
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                        'Tap to take or upload your DCPH ID photo',
                                        textAlign: TextAlign.center,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color: AppColors.textSecondary,
                                            ),
                                      ),
                                  ],
                                ),
                              ),
                      ),
                    ),
                  ),
                  _LabeledField(
                    label:
                        'Invite Code (Use Only If You Do Not Have a DCPH ID Photo)',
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
                          FilteringTextInputFormatter.allow(
                            RegExp(r'[A-Za-z0-9]'),
                          ),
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
                          // F27: the default single helper line ellipsised this to
                          // "Contact Renier Express on Facebook for i...", hiding
                          // what the user is being told to ask for.
                          helperText:
                              'Contact Renier Express on Facebook for invite code',
                          helperMaxLines: 2,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Personal Information',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 12),
                  _LabeledField(
                    label: 'Full Name',
                    child: TestKeys.semantics(
                      TestKeys.registerFullName,
                      TextFormField(
                        key: TestKeys.registerFullName,
                        controller: _nameController,
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.next,
                        autovalidateMode: AutovalidateMode.onUserInteraction,
                        inputFormatters: InputFormatters.personName(),
                        validator: (value) =>
                            Validators.personName(value, label: 'Full name'),
                        decoration: const InputDecoration(
                          hintText: 'Juan Dela Cruz',
                          helperText: 'As printed on your DCPH ID',
                        ),
                      ),
                    ),
                  ),
                  _LabeledField(
                    label: 'Email',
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
                        inputFormatters: InputFormatters.maxLength(
                          InputRules.emailMaxLength,
                        ),
                        validator: Validators.email,
                        decoration: const InputDecoration(
                          hintText: 'juan.delacruz@gmail.com',
                          helperText: 'Your codes and receipts are sent here',
                          helperMaxLines: 2,
                        ),
                      ),
                    ),
                  ),
                  _LabeledField(
                    label: 'Phone Number',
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
                          helperText:
                              'Philippine mobile number starting with 09',
                        ),
                      ),
                    ),
                  ),
                  _LabeledField(
                    label: 'Password',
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
                            autovalidateMode:
                                AutovalidateMode.onUserInteraction,
                            onChanged: (_) => setState(() {}),
                            validator: Validators.password,
                            decoration: InputDecoration(
                              // No example password here: a hint under a password box
                              // is a suggestion, and the checklist below already
                              // shows the shape without proposing one to reuse.
                              hintText: 'At least 8 characters',
                              suffixIcon: IconButton(
                                onPressed: () => setState(
                                  () => _obscurePassword = !_obscurePassword,
                                ),
                                icon: Icon(
                                  _obscurePassword
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        _PasswordCriteriaCard(
                          password: _passwordController.text,
                        ),
                      ],
                    ),
                  ),
                  _LabeledField(
                    label: 'Confirm Password',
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
                          suffixIcon: IconButton(
                            onPressed: () => setState(() {
                              _obscureConfirmPassword =
                                  !_obscureConfirmPassword;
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
                  const SizedBox(height: 4),
                  // The terms box is a form field like any other, so ticking it
                  // re-runs the validator and clears the error immediately instead
                  // of leaving it up until the next submit (F30).
                  FormField<bool>(
                    initialValue: _agreedToTerms,
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    validator: (value) => (value ?? false)
                        ? null
                        : 'You need to accept the terms to continue.',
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
                              'I agree to the Terms of Service and Privacy Policy',
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text.rich(
                          TextSpan(
                            text: 'Read the ',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: AppColors.textSecondary),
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
                              const TextSpan(
                                text: ' before creating an account.',
                              ),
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
                  if (_error != null) ...[
                    const SizedBox(height: 8),
                    _MessageBanner(message: _error!),
                  ],
                  const SizedBox(height: 16),
                  TestKeys.semantics(
                    TestKeys.registerSubmit,
                    ElevatedButton(
                      key: TestKeys.registerSubmit,
                      onPressed: _isSubmitting ? null : _submit,
                      child: Text(
                        _isSubmitting ? 'Registering...' : 'Register',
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
      return 'Invite code registrations are auto-approved after successful verification. Codes expire after 20 minutes and can only be used once.';
    }
    if (_dcphIdPhoto != null) {
      return 'Your DCPH ID photo will be reviewed before your booking access goes live.';
    }
    return 'Upload your DCPH ID photo first. If you do not have a photo, enter an admin invite code instead.';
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
        color: AppColors.primaryTint,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.primary),
      ),
      child: Text(
        message,
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: AppColors.primaryPressed),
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
          Text(label, style: Theme.of(context).textTheme.titleMedium),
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
        borderRadius: BorderRadius.circular(12),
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
          _PasswordCriteriaRow(
            label: 'At least 8 characters',
            met: password.length >= 8,
          ),
          _PasswordCriteriaRow(
            label: 'One uppercase letter',
            met: RegExp(r'[A-Z]').hasMatch(password),
          ),
          _PasswordCriteriaRow(
            label: 'One lowercase letter',
            met: RegExp(r'[a-z]').hasMatch(password),
          ),
          _PasswordCriteriaRow(
            label: 'One number',
            met: RegExp(r'\d').hasMatch(password),
          ),
          // Anything that is not a letter or a digit, matching
          // Validators.password. The checklist used to enumerate symbols, so a
          // password the validator accepted could still show this row unticked.
          _PasswordCriteriaRow(
            label: 'One special character',
            met: RegExp(r'[^A-Za-z0-9]').hasMatch(password),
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
    final color = met ? AppColors.teal : AppColors.textSecondary;

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Icon(
            met ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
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
    );
  }
}
