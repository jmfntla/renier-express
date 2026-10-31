import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../config/design_tokens.dart';
import '../../config/test_keys.dart';
import '../../providers/session_provider.dart';
import '../../utils/error_messages.dart';
import '../../utils/validators.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/form_scroll.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();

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
    // A malformed email is caught here rather than spent on a round trip that
    // can only come back as "invalid credentials", which reads as a wrong
    // password when the real problem is a typo in the address.
    if (!(_formKey.currentState?.validate() ?? false)) {
      scrollToFirstFormError(_formKey.currentContext);
      return;
    }

    setState(() {
      _isSubmitting = true;
      _error = null;
    });

    try {
      await ref
          .read(sessionProvider.notifier)
          .login(_emailController.text.trim(), _passwordController.text);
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

  /// Opens the reset request screen instead of firing a reset against whatever
  /// happens to be in the Email box (F65). The typed email rides along as a
  /// convenience, but the screen has its own field and its own submit.
  void _openForgotPassword() {
    final email = _emailController.text.trim();
    context.push('/forgot-password', extra: email.isEmpty ? null : email);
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
    // F26: the register link used to hang below a fixed 140px spacer, so an
    // inline error pushed it past the bottom of the screen. The content is now
    // laid out to at least fill the viewport with the leftover space as the
    // gap, which keeps the link on screen whether or not an error is showing
    // and still leaves it scrollable once the keyboard is up.
    const contentPadding = EdgeInsets.fromLTRB(24, 72, 24, 24);

    return AppShell(
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          padding: contentPadding,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: (constraints.maxHeight - contentPadding.vertical)
                  .clamp(0.0, double.infinity),
            ),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const AuthHeader(subtitle: 'Login to Your Account'),
                      const SizedBox(height: 40),
                      Text(
                        'Email',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      TestKeys.semantics(
                        TestKeys.loginEmail,
                        TextFormField(
                          key: TestKeys.loginEmail,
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
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'Password',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 8),
                      TestKeys.semantics(
                        TestKeys.loginPassword,
                        TextFormField(
                          key: TestKeys.loginPassword,
                          controller: _passwordController,
                          obscureText: _obscurePassword,
                          textInputAction: TextInputAction.done,
                          autovalidateMode: AutovalidateMode.onUserInteraction,
                          // Presence only. The strength rules belong on the forms
                          // that *set* a password; applying them here would lock
                          // out an account created before they tightened.
                          validator: Validators.passwordPresent,
                          onFieldSubmitted: (_) =>
                              _isSubmitting ? null : _submit(),
                          decoration: InputDecoration(
                            hintText: 'Enter password',
                            suffixIcon: TestKeys.semantics(
                              TestKeys.loginPasswordVisibility,
                              IconButton(
                                key: TestKeys.loginPasswordVisibility,
                                onPressed: () {
                                  setState(
                                    () => _obscurePassword = !_obscurePassword,
                                  );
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
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TestKeys.semantics(
                          TestKeys.loginForgotPassword,
                          TextButton(
                            key: TestKeys.loginForgotPassword,
                            onPressed: _isSubmitting
                                ? null
                                : _openForgotPassword,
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
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: AppColors.primaryPressed),
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      TestKeys.semantics(
                        TestKeys.loginSubmit,
                        ElevatedButton(
                          key: TestKeys.loginSubmit,
                          onPressed: _isSubmitting ? null : _submit,
                          child: Text(
                            _isSubmitting ? 'Logging in...' : 'Login',
                          ),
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
                            TestKeys.semantics(
                              TestKeys.loginDemoChip('Admin Demo'),
                              _DemoChip(
                                key: TestKeys.loginDemoChip('Admin Demo'),
                                label: 'Admin Demo',
                                onTap: () => _prefill(
                                  'admin@renierexpress.local',
                                  'admin123',
                                ),
                              ),
                            ),
                            TestKeys.semantics(
                              TestKeys.loginDemoChip('Member Demo'),
                              _DemoChip(
                                key: TestKeys.loginDemoChip('Member Demo'),
                                label: 'Member Demo',
                                onTap: () => _prefill(
                                  'member@renierexpress.local',
                                  'member123',
                                ),
                              ),
                            ),
                            TestKeys.semantics(
                              TestKeys.loginDemoChip('Rider Demo'),
                              _DemoChip(
                                key: TestKeys.loginDemoChip('Rider Demo'),
                                label: 'Rider Demo',
                                onTap: () => _prefill(
                                  'rider@renierexpress.local',
                                  'rider123',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 32),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'Don\'t have an account? ',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: AppColors.textSecondary),
                        ),
                        TestKeys.semantics(
                          TestKeys.loginRegisterLink,
                          GestureDetector(
                            key: TestKeys.loginRegisterLink,
                            onTap: () => context.go('/register'),
                            child: Text(
                              'Register',
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(
                                    color: AppColors.textPrimary,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DemoChip extends StatelessWidget {
  const _DemoChip({super.key, required this.label, required this.onTap});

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
