import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../config/design_tokens.dart';
import '../../config/test_keys.dart';
import '../../providers/session_provider.dart';
import '../../utils/error_messages.dart';
import '../../utils/validators.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/form_scroll.dart';
import '../../widgets/verification_code_field.dart';

/// Used only when the API answers without a message of its own. The wording of
/// the acknowledgement belongs to the backend
/// (`AuthService.passwordResetAcknowledgement`), so the screen shows what the
/// server actually said rather than keeping a second promise here.
const _fallbackAcknowledgement =
    'If an account exists for that email, we have sent it a 6-digit reset '
    'code. It expires in 10 minutes.';

/// Self-service password reset in two steps: ask for a code, then spend it.
///
/// The backend mails a 6-digit code rather than a link — there is no deep-link
/// handling in this app and no web page for a link to land on. Step two is on
/// this same screen so the code never has to survive a navigation, and the
/// email typed in step one is carried forward rather than asked for twice.
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key, this.initialEmail});

  /// Pre-filled from the login screen's email box as a convenience. The field
  /// below is still the one that is read on submit, so what the user sees is
  /// always what is sent.
  final String? initialEmail;

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

enum _Step { requestCode, enterCode, done }

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _requestFormKey = GlobalKey<FormState>();
  final _resetFormKey = GlobalKey<FormState>();
  late final TextEditingController _emailController;
  final _codeController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  _Step _step = _Step.requestCode;
  bool _isSubmitting = false;
  bool _obscurePassword = true;
  String? _error;
  String? _acknowledgement;

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController(
      text: widget.initialEmail?.trim() ?? '',
    );
  }

  @override
  void dispose() {
    _emailController.dispose();
    _codeController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _requestCode() async {
    if (_isSubmitting) {
      return;
    }
    if (!_requestFormKey.currentState!.validate()) {
      scrollToFirstFormError(_requestFormKey.currentContext);
      return;
    }

    setState(() {
      _isSubmitting = true;
      _error = null;
    });

    try {
      final message = await ref
          .read(backendRepositoryProvider)
          .requestPasswordReset(_emailController.text.trim());
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _acknowledgement = (message == null || message.isEmpty)
              ? _fallbackAcknowledgement
              : message;
          _step = _Step.enterCode;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _error = describeError(ref, error);
        });
      }
    }
  }

  Future<void> _submitNewPassword() async {
    if (_isSubmitting) {
      return;
    }
    if (!_resetFormKey.currentState!.validate()) {
      scrollToFirstFormError(_resetFormKey.currentContext);
      return;
    }

    setState(() {
      _isSubmitting = true;
      _error = null;
    });

    try {
      await ref
          .read(backendRepositoryProvider)
          .resetPassword(
            email: _emailController.text.trim(),
            code: _codeController.text.trim(),
            newPassword: _passwordController.text,
          );
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _step = _Step.done;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _error = describeError(ref, error);
        });
      }
    }
  }

  /// Back to step one, keeping the email. The server enforces a cooldown, so
  /// this is a route back to the request button rather than a resend of its
  /// own — the message it answers with explains any wait.
  void _startOver() {
    setState(() {
      _step = _Step.requestCode;
      _codeController.clear();
      _error = null;
      _acknowledgement = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AppShell(
      child: Column(
        children: [
          CenteredTitleBar(
            title: 'Reset Password',
            leading: TestKeys.semantics(
              TestKeys.forgotPasswordBack,
              IconButton(
                key: TestKeys.forgotPasswordBack,
                onPressed: () => context.go('/login'),
                icon: const Icon(LucideIcons.chevronLeft, size: 18),
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              children: [
                const SizedBox(height: 20),
                Text(switch (_step) {
                  _Step.requestCode => 'Forgot your password?',
                  _Step.enterCode => 'Check your email',
                  _Step.done => 'Password updated',
                }, style: Theme.of(context).textTheme.headlineSmall),
                const SizedBox(height: 8),
                Text(
                  switch (_step) {
                    _Step.requestCode =>
                      '6-digit reset code via registered email',
                    _Step.enterCode =>
                      _acknowledgement ?? _fallbackAcknowledgement,
                    _Step.done =>
                      'Other devices signed out; sign in with new password',
                  },
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 20),
                switch (_step) {
                  _Step.requestCode => _buildRequestForm(context),
                  _Step.enterCode => _buildResetForm(context),
                  _Step.done => const _ResetDoneCard(),
                },
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRequestForm(BuildContext context) {
    return Form(
      key: _requestFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Email', style: fieldLabelStyle(context)),
          const SizedBox(height: 8),
          TestKeys.semantics(
            TestKeys.forgotPasswordEmail,
            TextFormField(
              key: TestKeys.forgotPasswordEmail,
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              textCapitalization: TextCapitalization.none,
              textInputAction: TextInputAction.done,
              autocorrect: false,
              enabled: !_isSubmitting,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              inputFormatters: InputFormatters.maxLength(
                InputRules.emailMaxLength,
              ),
              onFieldSubmitted: (_) => _requestCode(),
              validator: Validators.email,
              decoration: const InputDecoration(
                hintText: 'juan.delacruz@gmail.com',
                helperText: 'Registered email',
              ),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            _MessageBanner(message: _error!),
          ],
          const SizedBox(height: 16),
          TestKeys.semantics(
            TestKeys.forgotPasswordSubmit,
            ElevatedButton(
              key: TestKeys.forgotPasswordSubmit,
              onPressed: _isSubmitting ? null : _requestCode,
              child: Text(_isSubmitting ? 'Sending code...' : 'Send Code'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResetForm(BuildContext context) {
    return Form(
      key: _resetFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TestKeys.semantics(
            TestKeys.forgotPasswordResult,
            SurfaceCard(
              key: TestKeys.forgotPasswordResult,
              tint: AppStatusColors.successTint,
              borderColor: AppStatusColors.success.withValues(alpha: 0.28),
              child: Row(
                children: [
                  const Icon(
                    LucideIcons.mailCheck,
                    color: AppStatusColors.success,
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Sent to ${_emailController.text.trim()}',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text('6-digit code', style: fieldLabelStyle(context)),
          const SizedBox(height: 8),
          TestKeys.semantics(
            TestKeys.forgotPasswordCode,
            VerificationCodeField(
              fieldKey: TestKeys.forgotPasswordCode,
              controller: _codeController,
              enabled: !_isSubmitting,
            ),
          ),
          const SizedBox(height: 14),
          Text('New password', style: fieldLabelStyle(context)),
          const SizedBox(height: 8),
          TestKeys.semantics(
            TestKeys.forgotPasswordNewPassword,
            TextFormField(
              key: TestKeys.forgotPasswordNewPassword,
              controller: _passwordController,
              obscureText: _obscurePassword,
              enabled: !_isSubmitting,
              textInputAction: TextInputAction.next,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              decoration: InputDecoration(
                hintText: 'At least 8 characters',
                helperText: 'Uppercase, lowercase, number, special character',
                helperMaxLines: 2,
                suffixIcon: TestKeys.semantics(
                  TestKeys.forgotPasswordVisibility,
                  IconButton(
                    key: TestKeys.forgotPasswordVisibility,
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                    icon: Icon(
                      _obscurePassword
                          ? LucideIcons.eye
                          : LucideIcons.eyeOff,
                      size: 20,
                    ),
                  ),
                ),
              ),
              validator: (value) =>
                  Validators.password(value, label: 'New password'),
            ),
          ),
          const SizedBox(height: 14),
          Text('Confirm new password', style: fieldLabelStyle(context)),
          const SizedBox(height: 8),
          TestKeys.semantics(
            TestKeys.forgotPasswordRepeat,
            TextFormField(
              key: TestKeys.forgotPasswordRepeat,
              controller: _confirmController,
              obscureText: _obscurePassword,
              enabled: !_isSubmitting,
              textInputAction: TextInputAction.done,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              decoration: const InputDecoration(hintText: 'Repeat it'),
              onFieldSubmitted: (_) => _submitNewPassword(),
              validator: (value) => Validators.confirmPassword(
                value,
                original: _passwordController.text,
              ),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            _MessageBanner(message: _error!),
          ],
          const SizedBox(height: 16),
          TestKeys.semantics(
            TestKeys.forgotPasswordConfirm,
            ElevatedButton(
              key: TestKeys.forgotPasswordConfirm,
              onPressed: _isSubmitting ? null : _submitNewPassword,
              child: Text(_isSubmitting ? 'Updating...' : 'Set New Password'),
            ),
          ),
          const SizedBox(height: 8),
          TestKeys.semantics(
            TestKeys.forgotPasswordUseOther,
            TextButton(
              key: TestKeys.forgotPasswordUseOther,
              onPressed: _isSubmitting ? null : _startOver,
              child: const Text('Use a different email'),
            ),
          ),
        ],
      ),
    );
  }
}

/// The end state. It stays on this screen instead of riding a snackbar out
/// from under the user on the way back to login (F65).
class _ResetDoneCard extends StatelessWidget {
  const _ResetDoneCard();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SurfaceCard(
          tint: AppStatusColors.successTint,
          borderColor: AppStatusColors.success.withValues(alpha: 0.28),
          child: Row(
            children: [
              const Icon(
                LucideIcons.circleCheck,
                color: AppStatusColors.success,
                size: 22,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Your password has been changed.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        TestKeys.semantics(
          TestKeys.forgotPasswordBackToLogin,
          ElevatedButton(
            key: TestKeys.forgotPasswordBackToLogin,
            onPressed: () => context.go('/login'),
            child: const Text('Back to Login'),
          ),
        ),
      ],
    );
  }
}

/// The inline message box used for failures coming back from the API. Matches
/// the banner the register screen uses for the same job.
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
