import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../config/design_tokens.dart';
import '../../config/test_keys.dart';
import '../../providers/session_provider.dart';
import '../../utils/error_messages.dart';
import '../../widgets/app_ui.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  // Never pre-filled. A credential typed into a shipped build's login screen
  // by the app itself is a credential handed to whoever holds the phone.
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isSubmitting = false;
  bool _obscurePassword = true;
  String? _error;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _isSubmitting = true;
      _error = null;
    });

    try {
      await ref
          .read(sessionProvider.notifier)
          .login(_emailController.text, _passwordController.text);
    } catch (error) {
      if (mounted) {
        setState(() => _error = describeError(ref, error));
      }
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  Future<void> _forgotPassword() async {
    final email = _emailController.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(
        () => _error = 'Enter your email address above, then tap Forgot Password.',
      );
      return;
    }

    setState(() {
      _isSubmitting = true;
      _error = null;
    });

    try {
      await ref.read(backendRepositoryProvider).requestPasswordReset(email);
      if (mounted) {
        setState(() => _isSubmitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'If an account exists with that email, a reset link has been sent.',
            ),
          ),
        );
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

  void _prefill(String email, String password) {
    setState(() {
      _emailController.text = email;
      _passwordController.text = password;
      _error = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AppShell(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 72, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const AuthHeader(subtitle: 'Login to Your Account'),
            const SizedBox(height: 40),
            Text('Email', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            TestKeys.semantics(
              TestKeys.loginEmail,
              TextField(
                key: TestKeys.loginEmail,
                controller: _emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(hintText: 'member@email.com'),
              ),
            ),
            const SizedBox(height: 14),
            Text('Password', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            TestKeys.semantics(
              TestKeys.loginPassword,
              TextField(
                key: TestKeys.loginPassword,
                controller: _passwordController,
                obscureText: _obscurePassword,
                decoration: InputDecoration(
                  hintText: 'Enter password',
                  suffixIcon: IconButton(
                    onPressed: () {
                      setState(() => _obscurePassword = !_obscurePassword);
                    },
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TestKeys.semantics(
                TestKeys.loginForgotPassword,
                TextButton(
                  key: TestKeys.loginForgotPassword,
                  onPressed: _isSubmitting ? null : _forgotPassword,
                  child: const Text('Forgot Password?'),
                ),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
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
              TestKeys.loginSubmit,
              ElevatedButton(
                key: TestKeys.loginSubmit,
                onPressed: _isSubmitting ? null : _submit,
                child: Text(_isSubmitting ? 'Logging in...' : 'Login'),
              ),
            ),
            // Debug builds only. `kDebugMode` is a compile-time constant, so
            // the release AOT build drops this branch entirely — the seed
            // passwords below are not merely unreachable in a shipped APK,
            // they are not in the binary at all. Do not swap this for a
            // runtime flag (dotenv, RuntimeEnv), which would keep the string
            // literals in `libapp.so` for anyone who unzips the build.
            if (kDebugMode) ...[
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  _DemoChip(
                    label: 'Admin Demo',
                    onTap: () =>
                        _prefill('admin@renierexpress.local', 'admin123'),
                  ),
                  _DemoChip(
                    label: 'Member Demo',
                    onTap: () =>
                        _prefill('member@renierexpress.local', 'member123'),
                  ),
                  _DemoChip(
                    label: 'Rider Demo',
                    onTap: () =>
                        _prefill('rider@renierexpress.local', 'rider123'),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 140),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'Don\'t have an account? ',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                TestKeys.semantics(
                  TestKeys.loginRegisterLink,
                  GestureDetector(
                    key: TestKeys.loginRegisterLink,
                    onTap: () => context.go('/register'),
                    child: Text(
                      'Register',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DemoChip extends StatelessWidget {
  const _DemoChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: AppColors.border),
        ),
        child: Text(
          label,
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
        ),
      ),
    );
  }
}
