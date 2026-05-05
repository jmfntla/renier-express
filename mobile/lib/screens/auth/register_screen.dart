import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../config/design_tokens.dart';
import '../../config/test_keys.dart';
import '../../providers/session_provider.dart';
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
  final _facebookController = TextEditingController();
  bool _agreedToTerms = false;
  bool _isSubmitting = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  String? _error;
  XFile? _dcphIdPhoto;

  @override
  void initState() {
    super.initState();
    _inviteCodeController.text = widget.initialInviteCode?.trim() ?? '';
  }

  @override
  void dispose() {
    _inviteCodeController.dispose();
    _nameController.dispose();
    _emailController.dispose();
    _contactController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _facebookController.dispose();
    super.dispose();
  }

  Future<void> _pickDcphIdPhoto() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 1200,
      maxHeight: 1200,
      imageQuality: 85,
    );
    if (picked != null) {
      setState(() => _dcphIdPhoto = picked);
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    if (!_agreedToTerms) {
      setState(() => _error = 'You need to accept the terms to continue.');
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
            .uploadImage(
              accessToken: '',
              bucket: 'dcph-ids',
              file: _dcphIdPhoto!,
            );
      }

      await ref
          .read(sessionProvider.notifier)
          .register(
            inviteCode: _inviteCodeController.text.trim(),
            fullName: _nameController.text.trim(),
            email: _emailController.text.trim(),
            contactNumber: _contactController.text.trim(),
            password: _passwordController.text,
            dcphIdPhotoPath: dcphIdPhotoPath,
          );
      if (mounted) {
        context.go('/member');
      }
    } catch (error) {
      setState(() => _error = error.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppShell(
      child: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          children: [
            CenteredTitleBar(
              title: 'Create Account',
              leading: IconButton(
                onPressed: () => context.go('/login'),
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Join the trusted delivery service for DCPH collectors. Use an admin invite code for instant approval, or register normally for manual review.',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),
            _LabeledField(
              label: 'Invite Code (Optional)',
              child: TestKeys.semantics(
                TestKeys.registerInviteCode,
                TextFormField(
                  key: TestKeys.registerInviteCode,
                  controller: _inviteCodeController,
                  autocorrect: false,
                  enableSuggestions: false,
                  textCapitalization: TextCapitalization.none,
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
                    helperText: 'Case-sensitive. Leave blank for normal pending approval.',
                  ),
                ),
              ),
            ),
            _LabeledField(
              label: 'Full Name',
              child: TestKeys.semantics(
                TestKeys.registerFullName,
                TextFormField(
                  key: TestKeys.registerFullName,
                  controller: _nameController,
                  textCapitalization: TextCapitalization.words,
                  validator: _requiredField,
                  decoration: const InputDecoration(hintText: 'Juan Dela Cruz'),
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
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Email is required';
                    }
                    if (!value.contains('@')) {
                      return 'Enter a valid email address';
                    }
                    return null;
                  },
                  decoration: const InputDecoration(hintText: 'you@email.com'),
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
                  validator: _requiredField,
                  decoration: const InputDecoration(
                    hintText: '+63 9XX XXX XXXX',
                  ),
                ),
              ),
            ),
            _LabeledField(
              label: 'Password',
              child: TestKeys.semantics(
                TestKeys.registerPassword,
                TextFormField(
                  key: TestKeys.registerPassword,
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Password is required';
                    }
                    if (value.length < 8) {
                      return 'Use at least 8 characters';
                    }
                    return null;
                  },
                  decoration: InputDecoration(
                    hintText: 'Enter password',
                    suffixIcon: IconButton(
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
            _LabeledField(
              label: 'Confirm Password',
              child: TestKeys.semantics(
                TestKeys.registerConfirmPassword,
                TextFormField(
                  key: TestKeys.registerConfirmPassword,
                  controller: _confirmPasswordController,
                  obscureText: _obscureConfirmPassword,
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Confirm your password';
                    }
                    if (value != _passwordController.text) {
                      return 'Passwords do not match';
                    }
                    return null;
                  },
                  decoration: InputDecoration(
                    hintText: 'Re-enter password',
                    suffixIcon: IconButton(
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
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF7FF),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                _inviteCodeController.text.trim().isEmpty
                    ? 'DCPH membership verification is required before booking goes live.'
                    : 'Invite code registrations are auto-approved after successful verification. Codes expire after 20 minutes and can only be used once.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            const SizedBox(height: 16),
            _LabeledField(
              label: 'DCPH ID Photo (Optional)',
              child: GestureDetector(
                onTap: _isSubmitting ? null : _pickDcphIdPhoto,
                child: Container(
                  height: 140,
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
                                    borderRadius: BorderRadius.circular(20),
                                    onTap: () =>
                                        setState(() => _dcphIdPhoto = null),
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
                      : Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.add_a_photo_outlined,
                              size: 32,
                              color: AppColors.textTertiary,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Tap to upload your DCPH ID',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: AppColors.textSecondary),
                            ),
                          ],
                        ),
                ),
              ),
            ),
            _LabeledField(
              label: 'Facebook Profile URL (Optional)',
              child: TextFormField(
                controller: _facebookController,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  hintText: 'https://facebook.com/yourprofile',
                ),
              ),
            ),
            const SizedBox(height: 4),
            TestKeys.semantics(
              TestKeys.registerTerms,
              CheckboxListTile(
                key: TestKeys.registerTerms,
                value: _agreedToTerms,
                onChanged: (value) =>
                    setState(() => _agreedToTerms = value ?? false),
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'I agree to the Terms of Service and Privacy Policy',
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.primaryTint,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.primary),
                ),
                child: Text(
                  _error!,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.primaryPressed,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            TestKeys.semantics(
              TestKeys.registerSubmit,
              ElevatedButton(
                key: TestKeys.registerSubmit,
                onPressed: _isSubmitting ? null : _submit,
                child: Text(_isSubmitting ? 'Registering...' : 'Register'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String? _requiredField(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'This field is required';
    }
    return null;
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
