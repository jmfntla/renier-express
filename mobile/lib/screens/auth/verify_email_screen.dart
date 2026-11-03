import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/design_tokens.dart';
import '../../config/test_keys.dart';
import '../../providers/session_provider.dart';
import '../../utils/error_messages.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/verification_code_field.dart';

/// Confirms the email already on the account, using the code registration
/// mailed out.
///
/// Reaching this screen is never forced: an unconfirmed address does not block
/// login, because admin approval is already the gate that decides what a
/// member can do and a second wall would only lock out people who mistyped.
/// What it does gate is self-service password reset, which is the argument the
/// banner makes for coming here.
class VerifyEmailScreen extends ConsumerStatefulWidget {
  const VerifyEmailScreen({super.key});

  @override
  ConsumerState<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends ConsumerState<VerifyEmailScreen> {
  final _formKey = GlobalKey<FormState>();
  final _codeController = TextEditingController();

  bool _isSubmitting = false;
  bool _isResending = false;
  String? _error;
  String? _notice;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting || !_formKey.currentState!.validate()) {
      return;
    }
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return;
    }

    setState(() {
      _isSubmitting = true;
      _error = null;
      _notice = null;
    });

    try {
      await ref
          .read(backendRepositoryProvider)
          .verifyEmail(token, _codeController.text.trim());
      await ref
          .read(sessionProvider.notifier)
          .markEmailVerified(DateTime.now().toUtc().toIso8601String());

      if (!mounted) return;
      Navigator.of(context).pop();
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Email confirmed')));
    } catch (error) {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _error = describeError(ref, error);
        });
      }
    }
  }

  Future<void> _resend() async {
    if (_isResending) {
      return;
    }
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return;
    }

    setState(() {
      _isResending = true;
      _error = null;
      _notice = null;
    });

    try {
      final message = await ref
          .read(backendRepositoryProvider)
          .resendEmailVerification(token);
      if (mounted) {
        setState(() {
          _isResending = false;
          _notice = message ?? 'A new code is on its way.';
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _isResending = false;
          // The cooldown comes back as an ordinary error, and its message
          // already says how long is left, so it is shown as-is.
          _error = describeError(ref, error);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final email = ref.watch(sessionProvider)?.email ?? '';
    final busy = _isSubmitting || _isResending;

    return AppShell(
      child: Column(
        children: [
          CenteredTitleBar(
            title: 'Confirm Email',
            leading: TestKeys.semantics(
              TestKeys.verifyEmailBack,
              IconButton(
                key: TestKeys.verifyEmailBack,
                onPressed: busy ? null : () => Navigator.of(context).pop(),
                icon: const Icon(LucideIcons.chevronLeft, size: 18),
              ),
            ),
          ),
          Expanded(
            child: Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                children: [
                  const SizedBox(height: 20),
                  Text(
                    'Confirm your email',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '6-digit code sent to $email',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text('6-digit code', style: fieldLabelStyle(context)),
                  const SizedBox(height: 8),
                  TestKeys.semantics(
                    TestKeys.verifyEmailCode,
                    VerificationCodeField(
                      fieldKey: TestKeys.verifyEmailCode,
                      controller: _codeController,
                      enabled: !busy,
                      onSubmitted: _submit,
                    ),
                  ),
                  if (_notice != null) ...[
                    const SizedBox(height: 12),
                    _Banner(
                      message: _notice!,
                      tint: AppStatusColors.confirmedTint,
                      border: AppStatusColors.confirmed,
                      text: AppStatusColors.confirmed,
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    _Banner(
                      message: _error!,
                      tint: AppStatusColors.errorTint,
                      border: AppStatusColors.error,
                      text: AppStatusColors.error,
                    ),
                  ],
                  const SizedBox(height: 20),
                  TestKeys.semantics(
                    TestKeys.verifyEmailSubmit,
                    ElevatedButton(
                      key: TestKeys.verifyEmailSubmit,
                      onPressed: busy ? null : _submit,
                      child: Text(_isSubmitting ? 'Confirming...' : 'Confirm'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TestKeys.semantics(
                    TestKeys.verifyEmailResend,
                    TextButton(
                      key: TestKeys.verifyEmailResend,
                      onPressed: busy ? null : _resend,
                      child: Text(
                        _isResending ? 'Sending...' : 'Send another code',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({
    required this.message,
    required this.tint,
    required this.border,
    required this.text,
  });

  final String message;
  final Color tint;
  final Color border;
  final Color text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: tint,
        borderRadius: const BorderRadius.all(AppRadii.sm),
        border: Border.all(color: border.withValues(alpha: 0.28)),
      ),
      child: Text(
        message,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: text),
      ),
    );
  }
}
