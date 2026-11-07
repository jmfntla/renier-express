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
import '../../widgets/live_refresh.dart';

class AdminDeletionRequestsScreen extends ConsumerStatefulWidget {
  const AdminDeletionRequestsScreen({super.key});
  @override
  ConsumerState<AdminDeletionRequestsScreen> createState() =>
      _AdminDeletionRequestsScreenState();
}

class _AdminDeletionRequestsScreenState
    extends ConsumerState<AdminDeletionRequestsScreen>
    with LiveRefreshMixin {
  late Future<List<AccountDeletionRequest>> _future;
  bool _busy = false;
  String? _error;
  String get _token => ref.read(sessionProvider)?.accessToken ?? '';
  @override
  void initState() {
    super.initState();
    _future = _load();
    startLiveRefresh();
  }

  Future<List<AccountDeletionRequest>> _load() => ref
      .read(backendRepositoryProvider)
      .adminDeletionRequests(_token, forceRefresh: true);
  Future<void> _refresh() async {
    final next = _load();
    setState(() {
      _future = next;
    });
    await next.then((_) {}, onError: (_) {});
  }

  @override
  Future<void> onLiveRefresh() async {
    if (_busy) return;
    final requests = await _load();
    if (mounted) {
      setState(() {
        _future = Future.value(requests);
      });
    }
  }

  Future<void> _decide(
    AccountDeletionRequest request, {
    required bool approve,
  }) async {
    String? reason;
    if (approve) {
      final confirmed = await showAppConfirmationDialog(
        context: context,
        title: 'Delete this account?',
        message:
            'This removes their personal details and signs them out everywhere. It cannot be undone.',
        confirmLabel: 'Delete account',
        destructive: true,
      );
      if (!confirmed) return;
    } else {
      reason = await showDialog<String>(
        context: context,
        builder: (_) => const _RejectDialog(),
      );
      if (reason == null) return;
    }
    if (!mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repo = ref.read(backendRepositoryProvider);
      if (approve) {
        await repo.approveDeletionRequest(_token, request.id);
      } else {
        await repo.rejectDeletionRequest(_token, request.id, reason: reason!);
      }
      if (mounted) await _refresh();
    } catch (error) {
      if (mounted) {
        setState(() => _error = describeError(ref, error));
        await _refresh();
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AppShell(
    child: Column(
      children: [
        CenteredTitleBar(
          title: 'Deletion requests',
          leading: TestKeys.semantics(
            TestKeys.adminDeletionRequestsBack,
            IconButton(
              key: TestKeys.adminDeletionRequestsBack,
              tooltip: 'Back',
              onPressed: () => context.pop(),
              icon: const Icon(Icons.arrow_back_rounded),
            ),
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        Expanded(
          child: FutureBuilder<List<AccountDeletionRequest>>(
            future: _future,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    EmptyStateCard(
                      icon: Icons.cloud_off_rounded,
                      title: 'Could not load deletion requests',
                      message: describeError(ref, snapshot.error),
                    ),
                    TestKeys.semantics(
                      TestKeys.adminDeletionRequestsRetry,
                      FilledButton(
                        key: TestKeys.adminDeletionRequestsRetry,
                        onPressed: _refresh,
                        child: const Text('Try again'),
                      ),
                    ),
                  ],
                );
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final requests = snapshot.data!;
              return RefreshIndicator(
                onRefresh: _refresh,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(20),
                  children: [
                    if (requests.isEmpty)
                      const EmptyStateCard(
                        icon: Icons.person_remove_outlined,
                        title: 'No deletion requests waiting.',
                        message: '',
                      ),
                    for (final request in requests)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: SurfaceCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                request.fullName ?? '',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              Text(request.role ?? ''),
                              Text(request.email ?? ''),
                              Text(
                                'Requested ${formatShortDate(request.requestedAt)} - ${request.daysWaiting} days ago',
                              ),
                              if (request.reason?.isNotEmpty == true)
                                Text(request.reason!),
                              if (request.blockers.isNotEmpty) ...[
                                const SizedBox(height: 12),
                                const Text('Cannot delete yet'),
                                for (final blocker in request.blockers)
                                  Text(blocker.message),
                              ],
                              if (request.profileId ==
                                  ref.watch(sessionProvider)?.id)
                                const Text(
                                  'Another administrator must handle your own request.',
                                ),
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 12,
                                children: [
                                  TestKeys.semantics(
                                    TestKeys.adminDeletionRequestsApprove(
                                      request.id,
                                    ),
                                    FilledButton(
                                      key:
                                          TestKeys.adminDeletionRequestsApprove(
                                            request.id,
                                          ),
                                      style: FilledButton.styleFrom(
                                        backgroundColor: Theme.of(
                                          context,
                                        ).colorScheme.error,
                                      ),
                                      onPressed:
                                          _busy ||
                                              request.blockers.isNotEmpty ||
                                              request.profileId ==
                                                  ref.watch(sessionProvider)?.id
                                          ? null
                                          : () =>
                                                _decide(request, approve: true),
                                      child: const Text('Approve'),
                                    ),
                                  ),
                                  TestKeys.semantics(
                                    TestKeys.adminDeletionRequestsReject(
                                      request.id,
                                    ),
                                    OutlinedButton(
                                      key: TestKeys.adminDeletionRequestsReject(
                                        request.id,
                                      ),
                                      onPressed:
                                          _busy ||
                                              request.profileId ==
                                                  ref.watch(sessionProvider)?.id
                                          ? null
                                          : () => _decide(
                                              request,
                                              approve: false,
                                            ),
                                      child: const Text('Reject'),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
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

class _RejectDialog extends StatefulWidget {
  const _RejectDialog();
  @override
  State<_RejectDialog> createState() => _RejectDialogState();
}

class _RejectDialogState extends State<_RejectDialog> {
  final _form = GlobalKey<FormState>();
  final _reason = TextEditingController();
  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Reject request'),
    content: Form(
      key: _form,
      child: TestKeys.semantics(
        TestKeys.adminDeletionRequestsReason,
        TextFormField(
          key: TestKeys.adminDeletionRequestsReason,
          controller: _reason,
          maxLength: InputRules.rejectionReasonMaxLength,
          decoration: const InputDecoration(labelText: 'Reason'),
          validator: (value) =>
              value == null || value.trim().isEmpty ? 'Enter a reason.' : null,
        ),
      ),
    ),
    actions: [
      TestKeys.semantics(
        TestKeys.adminDeletionRequestsRejectCancel,
        TextButton(
          key: TestKeys.adminDeletionRequestsRejectCancel,
          onPressed: () => Navigator.pop(context),
          style: TextButton.styleFrom(minimumSize: const Size(88, 48)),
          child: const Text('Cancel'),
        ),
      ),
      TestKeys.semantics(
        TestKeys.adminDeletionRequestsRejectConfirm,
        FilledButton(
          key: TestKeys.adminDeletionRequestsRejectConfirm,
          style: FilledButton.styleFrom(minimumSize: const Size(88, 48)),
          onPressed: () {
            if (_form.currentState!.validate()) {
              Navigator.pop(context, _reason.text.trim());
            }
          },
          child: const Text('Reject request'),
        ),
      ),
    ],
  );
}
