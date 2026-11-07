import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../utils/date_display.dart';
import '../../utils/error_messages.dart';
import '../../utils/validators.dart';
import '../../widgets/app_ui.dart';

class AccountDeletionScreen extends ConsumerStatefulWidget {
  const AccountDeletionScreen({super.key});
  @override
  ConsumerState<AccountDeletionScreen> createState() =>
      _AccountDeletionScreenState();
}

class _AccountDeletionScreenState extends ConsumerState<AccountDeletionScreen> {
  final _password = TextEditingController();
  final _reason = TextEditingController();
  final _form = GlobalKey<FormState>();
  late Future<AccountDeletionRequest?> _future;
  bool _busy = false;
  bool _obscure = true;
  String? _error;
  String get _token => ref.read(sessionProvider)?.accessToken ?? '';
  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<AccountDeletionRequest?> _load() =>
      ref.read(backendRepositoryProvider).deletionRequest(_token);
  void _refresh() {
    setState(() {
      _future = _load();
      _error = null;
    });
  }

  @override
  void dispose() {
    _password.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _submit({bool cancel = false}) async {
    if (!cancel && !_form.currentState!.validate()) return;
    final confirmed = await showAppConfirmationDialog(
      context: context,
      title: cancel
          ? 'Cancel your deletion request?'
          : 'Request account deletion?',
      message: cancel
          ? 'Your account will stay as it is.'
          : 'An administrator will review your request within 30 days.',
      confirmLabel: cancel ? 'Cancel request' : 'Send request',
      destructive: !cancel,
    );
    if (!confirmed || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repo = ref.read(backendRepositoryProvider);
      if (cancel) {
        await repo.cancelDeletionRequest(_token);
      } else {
        await repo.requestDeletion(
          _token,
          currentPassword: _password.text,
          reason: _reason.text.trim(),
        );
      }
      if (!mounted) return;
      _password.clear();
      _refresh();
    } catch (error) {
      if (mounted) setState(() => _error = describeError(ref, error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AppShell(
    child: Column(
      children: [
        CenteredTitleBar(
          title: 'Delete account',
          leading: TestKeys.semantics(
            TestKeys.accountDeleteBack,
            IconButton(
              key: TestKeys.accountDeleteBack,
              tooltip: 'Back',
              onPressed: _busy ? null : () => context.pop(),
              icon: const Icon(Icons.arrow_back_rounded),
            ),
          ),
        ),
        Expanded(
          child: FutureBuilder<AccountDeletionRequest?>(
            future: _future,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    Text(describeError(ref, snapshot.error)),
                    TestKeys.semantics(
                      TestKeys.accountDeleteRetry,
                      FilledButton(
                        key: TestKeys.accountDeleteRetry,
                        onPressed: _refresh,
                        child: const Text('Try again'),
                      ),
                    ),
                  ],
                );
              }
              final request = snapshot.data;
              return Form(
                key: _form,
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    if (_error != null)
                      Text(
                        _error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    if (request?.status == 'pending') ...[
                      SurfaceCard(
                        child: Text(
                          'Deletion requested on ${formatShortDate(request!.requestedAt)}. An administrator will review it within 30 days.',
                        ),
                      ),
                      const SizedBox(height: 16),
                      TestKeys.semantics(
                        TestKeys.accountDeleteCancel,
                        OutlinedButton(
                          key: TestKeys.accountDeleteCancel,
                          onPressed: _busy ? null : () => _submit(cancel: true),
                          child: const Text('Cancel request'),
                        ),
                      ),
                    ] else ...[
                      const Text(
                        'Ask an administrator to delete your account. Your name, contact details, saved addresses and sign-in will be removed. Booking records are kept as required by law. You can keep using the app until your request is handled.',
                      ),
                      if (request?.status == 'rejected')
                        Padding(
                          padding: const EdgeInsets.only(top: 16),
                          child: Text(
                            'Your last request was not approved: ${request!.decisionNote ?? ''}',
                          ),
                        ),
                      const SizedBox(height: 20),
                      TestKeys.semantics(
                        TestKeys.accountDeleteReason,
                        TextFormField(
                          key: TestKeys.accountDeleteReason,
                          controller: _reason,
                          enabled: !_busy,
                          maxLength: InputRules.rejectionReasonMaxLength,
                          decoration: const InputDecoration(
                            labelText: 'Reason (optional)',
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      TestKeys.semantics(
                        TestKeys.accountDeletePassword,
                        TextFormField(
                          key: TestKeys.accountDeletePassword,
                          controller: _password,
                          enabled: !_busy,
                          obscureText: _obscure,
                          textInputAction: TextInputAction.done,
                          autovalidateMode: AutovalidateMode.onUserInteraction,
                          enableSuggestions: false,
                          autocorrect: false,
                          validator: (value) => Validators.passwordPresent(
                            value,
                            label: 'Current password',
                          ),
                          decoration: InputDecoration(
                            labelText: 'Current password',
                            suffixIcon: TestKeys.semantics(
                              TestKeys.accountDeleteVisibility,
                              IconButton(
                                key: TestKeys.accountDeleteVisibility,
                                tooltip: _obscure
                                    ? 'Show password'
                                    : 'Hide password',
                                onPressed: _busy
                                    ? null
                                    : () =>
                                          setState(() => _obscure = !_obscure),
                                icon: Icon(
                                  _obscure
                                      ? Icons.visibility_outlined
                                      : Icons.visibility_off_outlined,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),
                      TestKeys.semantics(
                        TestKeys.accountDeleteSubmit,
                        FilledButton(
                          key: TestKeys.accountDeleteSubmit,
                          style: FilledButton.styleFrom(
                            backgroundColor: Theme.of(
                              context,
                            ).colorScheme.error,
                          ),
                          onPressed: _busy ? null : () => _submit(),
                          child: Text(
                            _busy ? 'Sending...' : 'Request deletion',
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
      ],
    ),
  );
}
