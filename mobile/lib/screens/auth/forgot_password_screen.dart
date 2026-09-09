import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../config/design_tokens.dart';
import '../../config/test_keys.dart';
import '../../providers/session_provider.dart';
import '../../utils/error_messages.dart';
import '../../widgets/app_ui.dart';

final _emailRegex = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

/// Used only when the API answers without a message of its own. The wording of
/// the acknowledgement belongs to the backend
/// (`AuthService.passwordResetAcknowledgement`), so the screen shows what the
/// server actually said rather than keeping a second promise here.
const _fallbackAcknowledgement =
    'Your request has been sent. If an account exists for that email, an admin '
    'will contact you to reset your password.';

/// Requests an admin-fulfilled password reset.
///
/// The backend sends no email and no reset link: `POST /auth/forgot-password`
/// notifies every admin, who verify the requester's identity and then set a new
/// password from the member profile. The copy on this screen has to say that
/// (F65) — the login screen used to promise a reset link that never arrives.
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

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _emailController;
  bool _isSubmitting = false;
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
    super.dispose();
  }

  Future<void> _submit() async {
    // One request per visit: the result state replaces the form, so there is
    // no second tap to de-duplicate once it is showing.
    if (_isSubmitting || _acknowledgement != null) {
      return;
    }
    if (!_formKey.currentState!.validate()) {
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

  @override
  Widget build(BuildContext context) {
    return AppShell(
      child: Column(
        children: [
          CenteredTitleBar(
            title: 'Reset Password',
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
                  'Forgot your password?',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  'Renier Express does not email reset links. Send your request '
                  'here and an admin will verify who you are, then set a new '
                  'password on your account and pass it to you.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 20),
                if (_acknowledgement != null)
                  _RequestSentCard(message: _acknowledgement!)
                else
                  _buildRequestForm(context),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRequestForm(BuildContext context) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Email', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          TestKeys.semantics(
            TestKeys.forgotPasswordEmail,
            TextFormField(
              key: TestKeys.forgotPasswordEmail,
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              enabled: !_isSubmitting,
              validator: (value) {
                final trimmed = value?.trim() ?? '';
                if (trimmed.isEmpty) {
                  return 'Email is required';
                }
                if (!_emailRegex.hasMatch(trimmed)) {
                  return 'Enter a valid email address';
                }
                return null;
              },
              decoration: const InputDecoration(
                hintText: 'you@email.com',
                helperText: 'Use the email you registered with',
                helperMaxLines: 2,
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
              onPressed: _isSubmitting ? null : _submit,
              child: Text(
                _isSubmitting ? 'Sending request...' : 'Send Reset Request',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The result state. It stays on this screen instead of riding a snackbar out
/// from under the user on the way back to login (F65).
class _RequestSentCard extends StatelessWidget {
  const _RequestSentCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TestKeys.semantics(
          TestKeys.forgotPasswordResult,
          SurfaceCard(
            key: TestKeys.forgotPasswordResult,
            tint: AppColors.tealTint,
            borderColor: AppColors.teal,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.mark_email_read_outlined,
                      color: AppColors.teal,
                      size: 22,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Request sent',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  message,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Nothing else is needed from you here. Keep an eye on the '
                  'contact number and email on your account.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        TestKeys.semantics(
          TestKeys.forgotPasswordBackToLogin,
          OutlinedButton(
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
