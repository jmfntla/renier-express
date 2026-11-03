import '../../config/test_keys.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/design_tokens.dart';
import '../../providers/session_provider.dart';
import '../../utils/error_messages.dart';
import '../../utils/validators.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/form_scroll.dart';
import '../../widgets/profile_avatar.dart';
import '../../widgets/verification_code_field.dart';

// ── Shared page scaffold ──────────────────────────────────────────────────────

/// Full-page shell every account form shares: a titled bar with a back button,
/// a scrolling body, and a save button pinned above the keyboard so the primary
/// action stays reachable on the small screens riders use.
class _AccountFormPage extends StatelessWidget {
  const _AccountFormPage({
    required this.title,
    required this.icon,
    required this.iconTint,
    required this.iconBg,
    required this.headline,
    this.description,
    required this.formKey,
    required this.children,
    required this.submitLabel,
    required this.loading,
    required this.onSubmit,
    this.serverError,
    this.header,
  });

  final String title;
  final IconData icon;
  final Color iconTint;
  final Color iconBg;
  final String headline;
  final String? description;
  final GlobalKey<FormState> formKey;
  final List<Widget> children;
  final String submitLabel;
  final bool loading;
  final VoidCallback onSubmit;
  final String? serverError;
  final Widget? header;

  // Only non-obvious instructions warrant a line beneath the form headline.
  bool get _hasDescription => description != null;

  @override
  Widget build(BuildContext context) {
    return AppShell(
      child: Column(
        children: [
          CenteredTitleBar(
            title: title,
            leading: TestKeys.semantics(
              TestKeys.accountBack,
              IconButton(
                key: TestKeys.accountBack,
                onPressed: loading ? null : () => Navigator.of(context).pop(),
                icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
              ),
            ),
          ),
          Expanded(
            child: Form(
              key: formKey,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
                children: [
                  if (header != null) ...[header!, const SizedBox(height: 20)],
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: iconBg,
                          borderRadius: const BorderRadius.all(AppRadii.sm),
                        ),
                        child: Icon(icon, color: iconTint, size: 22),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              headline,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            if (_hasDescription) ...[
                              const SizedBox(height: 4),
                              Text(
                                description!,
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(
                                      color: AppColors.textSecondary,
                                      height: 1.45,
                                    ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  if (serverError != null) ...[
                    _ErrorBanner(message: serverError!),
                    const SizedBox(height: 16),
                  ],
                  SurfaceCard(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: children,
                    ),
                  ),
                ],
              ),
            ),
          ),
          _SubmitBar(label: submitLabel, loading: loading, onSubmit: onSubmit),
        ],
      ),
    );
  }
}

class _SubmitBar extends StatelessWidget {
  const _SubmitBar({
    required this.label,
    required this.loading,
    required this.onSubmit,
  });

  final String label;
  final bool loading;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          // Lift the button clear of the keyboard when one is open.
          padding: EdgeInsets.fromLTRB(
            16,
            12,
            16,
            12 + MediaQuery.of(context).viewInsets.bottom,
          ),
          child: TestKeys.semantics(
            TestKeys.accountSubmit,
            FilledButton(
              key: TestKeys.accountSubmit,
              onPressed: loading ? null : onSubmit,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.all(AppRadii.sm),
                ),
              ),
              child: loading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(label),
            ),
          ),
        ),
      ),
    );
  }
}

/// Label above a field. Reads better than a floating label on a full page,
/// where there is room to keep the prompt visible while typing.
class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.primaryTint,
        borderRadius: const BorderRadius.all(AppRadii.sm),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 18,
            color: AppColors.primary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppColors.primaryPressed,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ToggleVisibility extends StatelessWidget {
  const _ToggleVisibility({
    required this.slot,
    required this.obscure,
    required this.onToggle,
  });

  final String slot;
  final bool obscure;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return TestKeys.semantics(
      TestKeys.accountPasswordVisibility(slot),
      IconButton(
        key: TestKeys.accountPasswordVisibility(slot),
        icon: Icon(
          obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
          size: 20,
          color: AppColors.textSecondary,
        ),
        onPressed: onToggle,
        tooltip: obscure ? 'Show password' : 'Hide password',
      ),
    );
  }
}

// ── Edit Profile ──────────────────────────────────────────────────────────────

class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _contactCtrl;

  bool _loading = false;
  String? _serverError;

  @override
  void initState() {
    super.initState();
    final session = ref.read(sessionProvider);
    _nameCtrl = TextEditingController(text: session?.fullName ?? '');
    _contactCtrl = TextEditingController(text: session?.contactNumber ?? '');
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _contactCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() => _serverError = null);
    if (!_formKey.currentState!.validate()) {
      scrollToFirstFormError(_formKey.currentContext);
      return;
    }

    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) return;

    setState(() => _loading = true);
    try {
      await ref
          .read(backendRepositoryProvider)
          .updateMyProfile(
            token,
            fullName: _nameCtrl.text,
            contactNumber: _contactCtrl.text,
          );

      await ref
          .read(sessionProvider.notifier)
          .updateProfile(
            fullName: _nameCtrl.text.trim(),
            contactNumber: _contactCtrl.text.trim(),
          );

      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile updated successfully')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _serverError = describeError(ref, e);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);

    return _AccountFormPage(
      title: 'Edit Profile',
      icon: Icons.person_outline_rounded,
      iconTint: AppColors.primary,
      iconBg: AppColors.primaryTint,
      headline: 'Your details',
      formKey: _formKey,
      serverError: _serverError,
      submitLabel: 'Save Changes',
      loading: _loading,
      onSubmit: _submit,
      header: Center(
        child: Column(
          children: [
            EditableProfileAvatar(
              fullName: session?.fullName ?? '',
              radius: 44,
            ),
          ],
        ),
      ),
      children: [
        const _FieldLabel('Full name'),
        TestKeys.semantics(
          TestKeys.accountFullName,
          TextFormField(
            key: TestKeys.accountFullName,
            controller: _nameCtrl,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            inputFormatters: InputFormatters.personName(),
            decoration: const InputDecoration(hintText: 'Juan Dela Cruz'),
            validator: (v) => Validators.personName(v, label: 'Full name'),
          ),
        ),
        const SizedBox(height: 20),
        const _FieldLabel('Contact number'),
        TestKeys.semantics(
          TestKeys.accountContact,
          TextFormField(
            key: TestKeys.accountContact,
            controller: _contactCtrl,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.done,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            inputFormatters: InputFormatters.phone(),
            decoration: const InputDecoration(hintText: '09171234567'),
            onFieldSubmitted: (_) => _submit(),
            // "At least 7 characters" accepted "1234567", which is not a number
            // any rider can call.
            validator: (v) =>
                Validators.philippineMobile(v, label: 'Contact number'),
          ),
        ),
      ],
    );
  }
}

// ── Change Email ──────────────────────────────────────────────────────────────

class ChangeEmailScreen extends ConsumerStatefulWidget {
  const ChangeEmailScreen({super.key});

  @override
  ConsumerState<ChangeEmailScreen> createState() => _ChangeEmailScreenState();
}

class _ChangeEmailScreenState extends ConsumerState<ChangeEmailScreen> {
  final _requestFormKey = GlobalKey<FormState>();
  final _confirmFormKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _codeCtrl = TextEditingController();

  bool _passwordObscure = true;
  bool _loading = false;
  String? _serverError;

  /// The address waiting on its code, or null while still collecting one.
  /// Seeded from the session so a change begun on this device and abandoned
  /// mid-way can be finished (or cancelled) on the next visit.
  String? _pendingEmail;

  @override
  void initState() {
    super.initState();
    _pendingEmail = ref.read(sessionProvider)?.pendingEmail;
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _codeCtrl.dispose();
    super.dispose();
  }

  /// Step one: park the new address and have a code mailed to it. Nothing
  /// about the account changes here -- the address the member signs in with is
  /// still the old one until the code comes back.
  Future<void> _requestCode() async {
    FocusScope.of(context).unfocus();
    setState(() => _serverError = null);
    if (!_requestFormKey.currentState!.validate()) {
      scrollToFirstFormError(_requestFormKey.currentContext);
      return;
    }

    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) return;

    setState(() => _loading = true);
    try {
      final pending = await ref
          .read(backendRepositoryProvider)
          .changeEmail(
            token,
            newEmail: _emailCtrl.text.trim(),
            currentPassword: _passwordCtrl.text,
          );
      await ref.read(sessionProvider.notifier).setPendingEmail(pending);

      if (!mounted) return;
      setState(() {
        _pendingEmail = pending;
        _loading = false;
        _passwordCtrl.clear();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _serverError = describeError(ref, e);
        _loading = false;
      });
    }
  }

  /// Step two: spend the code and move the account onto the new address.
  Future<void> _confirmCode() async {
    FocusScope.of(context).unfocus();
    setState(() => _serverError = null);
    if (!_confirmFormKey.currentState!.validate()) {
      scrollToFirstFormError(_confirmFormKey.currentContext);
      return;
    }

    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) return;

    setState(() => _loading = true);
    try {
      final email = await ref
          .read(backendRepositoryProvider)
          .confirmEmailChange(token, _codeCtrl.text.trim());
      await ref.read(sessionProvider.notifier).applyEmailChange(email);

      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Email updated successfully')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _serverError = describeError(ref, e);
        _loading = false;
      });
    }
  }

  Future<void> _cancelPending() async {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) return;

    setState(() => _loading = true);
    try {
      await ref.read(backendRepositoryProvider).cancelEmailChange(token);
      await ref.read(sessionProvider.notifier).setPendingEmail(null);
      if (!mounted) return;
      setState(() {
        _pendingEmail = null;
        _codeCtrl.clear();
        _serverError = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _serverError = describeError(ref, e);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentEmail = ref.watch(sessionProvider)?.email ?? '';
    final pending = _pendingEmail;

    return _AccountFormPage(
      title: 'Change Email',
      icon: Icons.mail_outline_rounded,
      iconTint: AppColors.accent,
      iconBg: AppColors.accentTint,
      headline: pending == null ? 'Update your email' : 'Confirm the new email',
      description: pending == null
          ? 'Confirmation via 6-digit code to new email'
          : '6-digit code sent to $pending',
      formKey: pending == null ? _requestFormKey : _confirmFormKey,
      serverError: _serverError,
      submitLabel: pending == null ? 'Send Code' : 'Confirm New Email',
      loading: _loading,
      onSubmit: pending == null ? _requestCode : _confirmCode,
      header: SurfaceCard(
        tint: AppColors.surfaceAlt,
        borderColor: AppColors.border,
        child: Row(
          children: [
            const Icon(
              Icons.alternate_email_rounded,
              size: 18,
              color: AppColors.textSecondary,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Current email',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.textTertiary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    currentEmail,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      children: pending == null
          ? _requestFields(currentEmail)
          : _confirmFields(),
    );
  }

  List<Widget> _requestFields(String currentEmail) {
    return [
      const _FieldLabel('New email'),
      TestKeys.semantics(
        TestKeys.accountNewEmail,
        TextFormField(
          key: TestKeys.accountNewEmail,
          controller: _emailCtrl,
          keyboardType: TextInputType.emailAddress,
          textCapitalization: TextCapitalization.none,
          textInputAction: TextInputAction.next,
          autocorrect: false,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          inputFormatters: InputFormatters.maxLength(InputRules.emailMaxLength),
          decoration: const InputDecoration(
            hintText: 'juan.delacruz@gmail.com',
          ),
          validator: (v) {
            final shape = Validators.email(v, label: 'New email');
            if (shape != null) return shape;
            if ((v ?? '').trim().toLowerCase() == currentEmail.toLowerCase()) {
              return 'Must differ from current email';
            }
            return null;
          },
        ),
      ),
      const SizedBox(height: 20),
      const _FieldLabel('Current password'),
      TestKeys.semantics(
        TestKeys.accountCurrentPassword,
        TextFormField(
          key: TestKeys.accountCurrentPassword,
          controller: _passwordCtrl,
          obscureText: _passwordObscure,
          textInputAction: TextInputAction.done,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          decoration: InputDecoration(
            hintText: 'The password you sign in with',
            suffixIcon: _ToggleVisibility(
              slot: 'email_current',
              obscure: _passwordObscure,
              onToggle: () =>
                  setState(() => _passwordObscure = !_passwordObscure),
            ),
          ),
          onFieldSubmitted: (_) => _requestCode(),
          // Presence only, and untrimmed: an existing password is whatever it is,
          // spaces included, and the server is what says whether it is right.
          validator: (v) =>
              Validators.passwordPresent(v, label: 'Current password'),
        ),
      ),
    ];
  }

  List<Widget> _confirmFields() {
    return [
      const _FieldLabel('6-digit code'),
      TestKeys.semantics(
        TestKeys.accountChangeEmailCode,
        VerificationCodeField(
          fieldKey: TestKeys.accountChangeEmailCode,
          controller: _codeCtrl,
          enabled: !_loading,
          onSubmitted: _confirmCode,
        ),
      ),
      const SizedBox(height: 12),
      TestKeys.semantics(
        TestKeys.accountUseDifferentEmail,
        TextButton(
          key: TestKeys.accountUseDifferentEmail,
          onPressed: _loading ? null : _cancelPending,
          child: const Text('Use a different email'),
        ),
      ),
    ];
  }
}

// ── Change Password ───────────────────────────────────────────────────────────

class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  ConsumerState<ChangePasswordScreen> createState() =>
      _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends ConsumerState<ChangePasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _currentCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();

  bool _currentObscure = true;
  bool _newObscure = true;
  bool _confirmObscure = true;
  bool _loading = false;
  String? _serverError;

  @override
  void initState() {
    super.initState();
    // Redraw the strength meter as the new password is typed.
    _newCtrl.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _currentCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() => _serverError = null);
    if (!_formKey.currentState!.validate()) {
      scrollToFirstFormError(_formKey.currentContext);
      return;
    }

    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) return;

    setState(() => _loading = true);
    try {
      final result = await ref
          .read(backendRepositoryProvider)
          .changePassword(
            token,
            currentPassword: _currentCtrl.text,
            newPassword: _newCtrl.text,
          );

      await ref
          .read(sessionProvider.notifier)
          .updateProfile(
            accessToken: result['accessToken'] as String?,
            refreshToken: result['refreshToken'] as String?,
            expiresAt: result['expiresAt'] as int?,
          );

      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Password updated successfully')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _serverError = describeError(ref, e);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return _AccountFormPage(
      title: 'Change Password',
      icon: Icons.lock_outline_rounded,
      iconTint: AppColors.primary,
      iconBg: AppColors.primaryTint,
      headline: 'Choose a new password',
      formKey: _formKey,
      serverError: _serverError,
      submitLabel: 'Update Password',
      loading: _loading,
      onSubmit: _submit,
      children: [
        const _FieldLabel('Current password'),
        TestKeys.semantics(
          TestKeys.accountOldPassword,
          TextFormField(
            key: TestKeys.accountOldPassword,
            controller: _currentCtrl,
            obscureText: _currentObscure,
            textInputAction: TextInputAction.next,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            decoration: InputDecoration(
              hintText: 'The password you sign in with today',
              suffixIcon: _ToggleVisibility(
                slot: 'current',
                obscure: _currentObscure,
                onToggle: () =>
                    setState(() => _currentObscure = !_currentObscure),
              ),
            ),
            // The strength rules apply to the password being set, not to the one
            // already on the account, which may predate them.
            validator: (v) =>
                Validators.passwordPresent(v, label: 'Current password'),
          ),
        ),
        const SizedBox(height: 20),
        const _FieldLabel('New password'),
        TestKeys.semantics(
          TestKeys.accountNewPassword,
          TextFormField(
            key: TestKeys.accountNewPassword,
            controller: _newCtrl,
            obscureText: _newObscure,
            textInputAction: TextInputAction.next,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            decoration: InputDecoration(
              hintText: 'At least 8 characters',
              helperText: 'Uppercase, lowercase, number, special character',
              helperMaxLines: 2,
              suffixIcon: _ToggleVisibility(
                slot: 'new',
                obscure: _newObscure,
                onToggle: () => setState(() => _newObscure = !_newObscure),
              ),
            ),
            // The same rule registration and password reset apply. The server
            // still accepts six characters here; a form that let an account
            // settle on a weaker password than it could have registered with
            // would be a way around registration.
            validator: (v) {
              final strength = Validators.password(v, label: 'New password');
              if (strength != null) return strength;
              if (v == _currentCtrl.text) {
                return 'Must differ from current password';
              }
              return null;
            },
          ),
        ),
        if (_newCtrl.text.isNotEmpty) ...[
          const SizedBox(height: 12),
          _PasswordStrengthMeter(password: _newCtrl.text),
        ],
        const SizedBox(height: 20),
        const _FieldLabel('Confirm new password'),
        TestKeys.semantics(
          TestKeys.accountConfirmPassword,
          TextFormField(
            key: TestKeys.accountConfirmPassword,
            controller: _confirmCtrl,
            obscureText: _confirmObscure,
            textInputAction: TextInputAction.done,
            autovalidateMode: AutovalidateMode.onUserInteraction,
            decoration: InputDecoration(
              hintText: 'Re-enter your new password',
              suffixIcon: _ToggleVisibility(
                slot: 'confirm',
                obscure: _confirmObscure,
                onToggle: () =>
                    setState(() => _confirmObscure = !_confirmObscure),
              ),
            ),
            onFieldSubmitted: (_) => _submit(),
            validator: (v) =>
                Validators.confirmPassword(v, original: _newCtrl.text),
          ),
        ),
      ],
    );
  }
}

/// Advisory only — the validator is what decides. This says how far past the
/// minimum a password that already passes has got.
class _PasswordStrengthMeter extends StatelessWidget {
  const _PasswordStrengthMeter({required this.password});

  final String password;

  int get _score {
    var score = 0;
    if (password.length >= InputRules.passwordMinLength) score++;
    if (password.length >= 12) score++;
    if (RegExp(r'[A-Z]').hasMatch(password) &&
        RegExp(r'[a-z]').hasMatch(password)) {
      score++;
    }
    if (RegExp(r'[0-9]').hasMatch(password)) score++;
    if (RegExp(r'[^A-Za-z0-9]').hasMatch(password)) score++;
    return score.clamp(0, 4);
  }

  @override
  Widget build(BuildContext context) {
    const labels = ['Very weak', 'Weak', 'Fair', 'Good', 'Strong'];
    const colors = [
      AppColors.primary,
      AppColors.primary,
      AppColors.amber,
      AppColors.accent,
      AppColors.accent,
    ];
    final score = _score;

    return Row(
      children: [
        for (var i = 0; i < 4; i++) ...[
          Expanded(
            child: Container(
              height: 4,
              decoration: BoxDecoration(
                color: i < score ? colors[score] : AppColors.border,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          const SizedBox(width: 6),
        ],
        SizedBox(
          width: 74,
          child: Text(
            labels[score],
            textAlign: TextAlign.right,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: colors[score],
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}
