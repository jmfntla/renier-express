import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/design_tokens.dart';
import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../utils/error_messages.dart';
import '../../utils/philippine_time.dart';
import '../../widgets/app_ui.dart';

const _minReasonLength = 10;
const _maxReasonLength = 500;
const _reasonTooShort = 'Enter a reason of at least 10 characters.';
const _none = 'None';

/// The admin-only card for a booking whose personal text was removed by
/// retention.
///
/// The decrypted archive lives only in this widget's state: it is not cached
/// by the repository, not written to storage and not put in a provider, so
/// `Hide`, leaving the screen or disposing the card drops it.
class BookingArchiveCard extends ConsumerStatefulWidget {
  const BookingArchiveCard({
    required this.bookingId,
    required this.hasArchive,
    super.key,
  });

  final String bookingId;
  final bool hasArchive;

  @override
  ConsumerState<BookingArchiveCard> createState() => _BookingArchiveCardState();
}

class _BookingArchiveCardState extends ConsumerState<BookingArchiveCard> {
  BookingArchive? _archive;
  List<BookingArchiveUnlock>? _history;
  String? _historyError;
  bool _historyLoading = false;
  int _historyRequest = 0;

  @override
  void initState() {
    super.initState();
    if (widget.hasArchive) {
      unawaited(_loadHistory(rebuild: false));
    }
  }

  @override
  void didUpdateWidget(BookingArchiveCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.bookingId != widget.bookingId) {
      _archive = null;
      _history = null;
      _historyError = null;
    }
    if (widget.hasArchive &&
        (!oldWidget.hasArchive || oldWidget.bookingId != widget.bookingId)) {
      unawaited(_loadHistory(rebuild: false));
    }
  }

  String? get _token {
    final token = ref.read(sessionProvider)?.accessToken;
    return token == null || token.isEmpty ? null : token;
  }

  /// [rebuild] is false when called from initState or didUpdateWidget, which
  /// are about to build anyway.
  Future<void> _loadHistory({bool rebuild = true}) async {
    final token = _token;
    if (token == null) {
      return;
    }
    final request = ++_historyRequest;
    _historyLoading = true;
    _historyError = null;
    if (rebuild) {
      setState(() {});
    }
    try {
      final history = await ref
          .read(backendRepositoryProvider)
          .bookingArchiveUnlocks(token, widget.bookingId);
      if (!mounted || request != _historyRequest) {
        return;
      }
      setState(() {
        _history = history;
        _historyLoading = false;
      });
    } catch (error) {
      if (!mounted || request != _historyRequest) {
        return;
      }
      setState(() {
        _historyError = describeError(ref, error);
        _historyLoading = false;
      });
    }
  }

  Future<BookingArchive> _unlock(String reason) async {
    final token = _token;
    if (token == null) {
      throw StateError('Your session has expired. Please sign in again.');
    }
    try {
      return await ref
          .read(backendRepositoryProvider)
          .unlockBookingArchive(token, widget.bookingId, reason);
    } finally {
      // Failed attempts are recorded too, so the history refreshes after
      // every attempt, not only the successful ones.
      if (mounted) {
        unawaited(_loadHistory());
      }
    }
  }

  Future<void> _openDialog() async {
    final archive = await showDialog<BookingArchive>(
      context: context,
      builder: (_) => _UnlockDialog(onUnlock: _unlock),
    );
    if (archive == null || !mounted) {
      return;
    }
    setState(() => _archive = archive);
  }

  void _hide() {
    setState(() => _archive = null);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final archive = _archive;
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(title: 'Archived details'),
          const SizedBox(height: 8),
          Text(
            widget.hasArchive
                ? "The recipient's details were removed from this booking "
                      'and sealed in an encrypted archive.'
                : "The recipient's details were removed from this booking "
                      'before the archive existed.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          if (widget.hasArchive) ...[
            const SizedBox(height: 16),
            if (archive == null)
              SizedBox(
                width: double.infinity,
                child: TestKeys.semantics(
                  TestKeys.bookingArchiveUnlock,
                  OutlinedButton.icon(
                    key: TestKeys.bookingArchiveUnlock,
                    onPressed: _openDialog,
                    icon: const Icon(Icons.lock_open_rounded, size: 18),
                    label: const Text('Unlock archived details'),
                  ),
                ),
              )
            else ...[
              _ArchiveContents(archive: archive),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: TestKeys.semantics(
                  TestKeys.bookingArchiveHide,
                  OutlinedButton(
                    key: TestKeys.bookingArchiveHide,
                    onPressed: _hide,
                    child: const Text('Hide'),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            _HistorySection(
              history: _history,
              error: _historyError,
              loading: _historyLoading,
              onRetry: _loadHistory,
            ),
          ],
        ],
      ),
    );
  }
}

class _ArchiveContents extends StatelessWidget {
  const _ArchiveContents({required this.archive});

  final BookingArchive archive;

  @override
  Widget build(BuildContext context) {
    final order = archive.order;
    final notes = archive.statusHistory
        .where((note) => _present(note.remarks))
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ArchiveField(label: 'Recipient', value: order?.recipientName),
        _ArchiveField(label: 'Contact number', value: order?.recipientContact),
        _ArchiveField(label: 'Pickup address', value: order?.pickupAddress),
        _ArchiveField(label: 'Drop-off address', value: order?.dropoffAddress),
        _ArchiveField(label: 'Item', value: order?.itemDescription),
        _ArchiveField(label: 'Handling notes', value: order?.handlingNotes),
        _ArchiveField(
          label: 'Cancellation reason',
          value: order?.cancellationReason,
        ),
        _ArchiveList(
          label: 'Stops',
          items: [
            for (final stop in archive.stops)
              _ListItem(
                title: _present(stop.stopType)
                    ? formatStatusLabel(stop.stopType!)
                    : null,
                lines: [
                  stop.contactName,
                  stop.contactNumber,
                  stop.address,
                  stop.riderRemarks,
                ],
              ),
          ],
        ),
        _ArchiveList(
          label: 'Status notes',
          items: [
            for (final note in notes)
              _ListItem(title: _statusNoteTitle(note), lines: [note.remarks]),
          ],
        ),
        _ArchiveField(
          label: 'Delivery proof notes',
          value: archive.proofOfDelivery?.remarks,
        ),
        _ArchiveField(
          label: 'Pickup proof notes',
          value: archive.proofOfPickup?.remarks,
        ),
      ],
    );
  }

  String? _statusNoteTitle(ArchivedStatusNote note) {
    final parts = [
      if (_present(note.toStatus)) formatStatusLabel(note.toStatus!),
      if (_present(note.createdAt))
        formatPhilippineRaw(note.createdAt, 'MMM d, yyyy h:mm a'),
    ];
    return parts.isEmpty ? null : parts.join(' - ');
  }
}

bool _present(String? value) => value != null && value.trim().isNotEmpty;

class _ArchiveField extends StatelessWidget {
  const _ArchiveField({required this.label, required this.value});

  final String label;
  final String? value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: theme.textTheme.bodySmall),
          const SizedBox(height: 4),
          Text(
            _present(value) ? value!.trim() : _none,
            style: theme.textTheme.bodyLarge,
          ),
        ],
      ),
    );
  }
}

class _ListItem {
  const _ListItem({required this.title, required this.lines});

  final String? title;
  final List<String?> lines;
}

class _ArchiveList extends StatelessWidget {
  const _ArchiveList({required this.label, required this.items});

  final String label;
  final List<_ListItem> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: theme.textTheme.bodySmall),
          const SizedBox(height: 4),
          if (items.isEmpty)
            Text(_none, style: theme.textTheme.bodyLarge)
          else
            for (final item in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (item.title != null)
                      Text(
                        item.title!,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    for (final line in item.lines.where(_present))
                      Text(line!.trim(), style: theme.textTheme.bodyLarge),
                    if (!item.lines.any(_present))
                      Text(_none, style: theme.textTheme.bodyLarge),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

class _HistorySection extends StatelessWidget {
  const _HistorySection({
    required this.history,
    required this.error,
    required this.loading,
    required this.onRetry,
  });

  final List<BookingArchiveUnlock>? history;
  final String? error;
  final bool loading;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final entries = history;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Unlock history',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        if (error != null) ...[
          Text(error!, style: TextStyle(color: theme.colorScheme.error)),
          const SizedBox(height: 8),
          TestKeys.semantics(
            TestKeys.bookingArchiveHistoryRetry,
            TextButton(
              key: TestKeys.bookingArchiveHistoryRetry,
              onPressed: loading ? null : onRetry,
              style: TextButton.styleFrom(minimumSize: const Size(88, 48)),
              child: const Text('Try again'),
            ),
          ),
        ] else if (entries == null)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(8),
              child: CircularProgressIndicator(),
            ),
          )
        else if (entries.isEmpty)
          Text(_none, style: theme.textTheme.bodyMedium)
        else
          for (final entry in entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _entryTitle(entry),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (entry.failed)
                    Text(
                      'Failed',
                      style: TextStyle(color: theme.colorScheme.error),
                    ),
                  Text(
                    entry.reason,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
      ],
    );
  }

  String _entryTitle(BookingArchiveUnlock entry) {
    final when = formatPhilippineRaw(entry.createdAt, 'MMM d, yyyy h:mm a');
    return '${entry.adminName} - $when';
  }
}

class _UnlockDialog extends ConsumerStatefulWidget {
  const _UnlockDialog({required this.onUnlock});

  final Future<BookingArchive> Function(String reason) onUnlock;

  @override
  ConsumerState<_UnlockDialog> createState() => _UnlockDialogState();
}

class _UnlockDialogState extends ConsumerState<_UnlockDialog> {
  final _form = GlobalKey<FormState>();
  final _reason = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  String? _validate(String? value) {
    final trimmed = value?.trim() ?? '';
    if (trimmed.length < _minReasonLength ||
        trimmed.length > _maxReasonLength) {
      return _reasonTooShort;
    }
    return null;
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final archive = await widget.onUnlock(_reason.text.trim());
      if (!mounted) {
        return;
      }
      Navigator.of(context).pop(archive);
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        _error = describeError(ref, error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        scrollable: true,
        title: const Text('Unlock archived details'),
        content: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Your name and reason are recorded and visible to other '
                'admins.',
              ),
              const SizedBox(height: 16),
              TestKeys.semantics(
                TestKeys.bookingArchiveReason,
                TextFormField(
                  key: TestKeys.bookingArchiveReason,
                  controller: _reason,
                  enabled: !_busy,
                  maxLength: _maxReasonLength,
                  minLines: 1,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Reason',
                    errorMaxLines: 3,
                  ),
                  validator: _validate,
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
              ],
            ],
          ),
        ),
        actions: [
          TestKeys.semantics(
            TestKeys.bookingArchiveCancel,
            TextButton(
              key: TestKeys.bookingArchiveCancel,
              onPressed: _busy ? null : () => Navigator.of(context).pop(),
              style: TextButton.styleFrom(minimumSize: const Size(88, 48)),
              child: const Text('Cancel'),
            ),
          ),
          TestKeys.semantics(
            TestKeys.bookingArchiveConfirm,
            FilledButton(
              key: TestKeys.bookingArchiveConfirm,
              onPressed: _busy ? null : _submit,
              style: FilledButton.styleFrom(minimumSize: const Size(88, 48)),
              child: _busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Unlock'),
            ),
          ),
        ],
      ),
    );
  }
}
