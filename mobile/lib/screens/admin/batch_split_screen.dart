import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/design_tokens.dart';
import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../utils/error_messages.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/form_screen.dart';
import 'batch_add_orders_screen.dart';

/// Full-screen picker for splitting some of a batch's stops into a new batch.
///
/// This used to be a bottom sheet followed by a "Split batch?" dialog that
/// only repeated the count already on the button. The before/after counts now
/// sit on the screen itself, so the button is the one confirmation. The split
/// runs while the screen is open: a failure keeps the selection, and the screen
/// pops with the moved stop ids only once the split succeeds.
class BatchSplitScreen extends ConsumerStatefulWidget {
  const BatchSplitScreen({
    required this.batch,
    required this.onSplit,
    super.key,
  });

  final BatchDetail batch;

  /// Moves [stopIds] into a new batch. Throwing keeps the screen open.
  final Future<void> Function(List<String> stopIds) onSplit;

  @override
  ConsumerState<BatchSplitScreen> createState() => _BatchSplitScreenState();
}

class _BatchSplitScreenState extends ConsumerState<BatchSplitScreen> {
  final Set<String> _selectedIds = <String>{};
  bool _splitting = false;
  String? _splitError;

  List<BatchStopDetail> get _stops => widget.batch.stops;
  int get _movingCount => _selectedIds.length;
  int get _stayingCount => _stops.length - _selectedIds.length;
  bool get _allSelected =>
      _stops.isNotEmpty && _selectedIds.length == _stops.length;

  /// The server refuses an empty selection and one that would leave the
  /// original batch empty ("At least one stop must remain").
  bool get _canSubmit => _selectedIds.isNotEmpty && !_allSelected;

  /// Same-day orders whose pickup and delivery the current selection would
  /// put in different batches. Moving a stop one at a time keeps such a pair
  /// together; the split endpoint does not, so the screen says so.
  List<String> get _separatedPairs {
    final byOrder = <String, List<BatchStopDetail>>{};
    for (final stop in _stops) {
      byOrder.putIfAbsent(stop.orderId, () => []).add(stop);
    }
    final separated = <String>[];
    for (final pair in byOrder.values) {
      if (pair.length < 2) continue;
      final hasPickup = pair.any((s) => s.kind.isPickup);
      final hasDelivery = pair.any((s) => !s.kind.isPickup);
      final first = pair.first;
      final sameDay =
          first.preferredPickupDate != null &&
          first.preferredPickupDate == first.preferredDeliveryDate;
      final moving = pair.where((s) => _selectedIds.contains(s.id)).length;
      if (hasPickup &&
          hasDelivery &&
          sameDay &&
          moving > 0 &&
          moving < pair.length) {
        separated.add(first.referenceCode ?? first.orderId);
      }
    }
    return separated;
  }

  void _toggle(BatchStopDetail stop, bool selected) {
    setState(() {
      if (selected) {
        _selectedIds.add(stop.id);
      } else {
        _selectedIds.remove(stop.id);
      }
    });
  }

  Future<void> _submit() async {
    if (_splitting || !_canSubmit) return;
    // Keep the batch's route order rather than the order rows were tapped in.
    final stopIds = [
      for (final stop in _stops)
        if (_selectedIds.contains(stop.id)) stop.id,
    ];
    setState(() {
      _splitting = true;
      _splitError = null;
    });
    try {
      await widget.onSplit(stopIds);
      if (!mounted) return;
      Navigator.of(context).pop(stopIds);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _splitting = false;
        _splitError = describeError(
          ref,
          error,
          fallback:
              'Could not split this batch. Check your connection and try again.',
        );
      });
    }
  }

  Future<void> _leave() async {
    if (_splitting) return;
    if (_selectedIds.isNotEmpty) {
      final discard = await confirmDiscardChanges(
        context,
        title: 'Discard selection?',
        message: '${widget.batch.displayCode} will not be split.',
      );
      if (!discard || !mounted) return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final code = widget.batch.displayCode;
    final separated = _separatedPairs;
    final tooFew = _stops.length < 2;

    return PopScope(
      canPop: !_splitting && _selectedIds.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: AppShell(
        child: Column(
          children: [
            CenteredTitleBar(
              title: 'Split Batch',
              leading: TestKeys.semantics(
                TestKeys.adminBatchSplitClose,
                IconButton(
                  key: TestKeys.adminBatchSplitClose,
                  tooltip: 'Close',
                  onPressed: _splitting ? null : _leave,
                  icon: const Icon(Icons.close_rounded),
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  20,
                  AppSpacing.md,
                  20,
                  AppSpacing.lg,
                ),
                children: [
                  Text(
                    'The stops you select move to a new batch for the same '
                    'date, hub and rider. The rest stay in $code.',
                    style: textTheme.bodyMedium?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  Text(
                    'A hub is the base a batch runs from.',
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  if (tooFew)
                    const EmptyStateCard(
                      icon: Icons.call_split_rounded,
                      title: 'Nothing to split',
                      message:
                          'A batch needs at least two stops to split, since '
                          'one has to stay behind.',
                    )
                  else ...[
                    // Live two-bin counter
                    Row(
                      children: [
                        Expanded(
                          child: _SplitBinChip(
                            label: code,
                            count: _stayingCount,
                            accent: _stayingCount > 0
                                ? AppColors.primary
                                : AppStatusColors.error,
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 8),
                          child: Icon(
                            Icons.arrow_forward_rounded,
                            size: 16,
                            color: AppColors.textTertiary,
                          ),
                        ),
                        Expanded(
                          child: _SplitBinChip(
                            label: 'New Batch',
                            count: _movingCount,
                            accent: _movingCount > 0
                                ? AppColors.accent
                                : AppColors.textTertiary,
                          ),
                        ),
                      ],
                    ),
                    if (_allSelected) ...[
                      const SizedBox(height: AppSpacing.sm),
                      _SplitNotice(
                        color: AppStatusColors.error,
                        message:
                            'At least one stop must stay in $code. Clear one '
                            'to continue.',
                      ),
                    ],
                    if (separated.isNotEmpty) ...[
                      const SizedBox(height: AppSpacing.sm),
                      _SplitNotice(
                        color: AppStatusColors.warning,
                        message:
                            '${separated.join(', ')}: same-day pickup and '
                            'delivery would end up in different batches. '
                            'Select both stops to keep them together.',
                      ),
                    ],
                    const SizedBox(height: AppSpacing.xs),
                    // Select All / Clear shortcuts
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TestKeys.semantics(
                          TestKeys.adminBatchSplitSelectAll,
                          TextButton(
                            key: TestKeys.adminBatchSplitSelectAll,
                            onPressed: _allSelected || _splitting
                                ? null
                                : () => setState(() {
                                    _selectedIds.addAll(
                                      _stops.map((s) => s.id),
                                    );
                                  }),
                            child: const Text('Select All'),
                          ),
                        ),
                        Text(
                          ' - ',
                          style: textTheme.bodySmall?.copyWith(
                            color: AppColors.textTertiary,
                          ),
                        ),
                        TestKeys.semantics(
                          TestKeys.adminBatchSplitClear,
                          TextButton(
                            key: TestKeys.adminBatchSplitClear,
                            onPressed: _selectedIds.isEmpty || _splitting
                                ? null
                                : () => setState(() => _selectedIds.clear()),
                            child: const Text('Clear'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    for (final stop in _stops) ...[
                      BatchStopPickTile(
                        stop: stop,
                        selected: _selectedIds.contains(stop.id),
                        accent: AppColors.primary,
                        accentTint: AppColors.primaryTint,
                        showMoveArrow: true,
                        onChanged: _splitting
                            ? null
                            : (value) => _toggle(stop, value),
                      ),
                      const SizedBox(height: 12),
                    ],
                  ],
                ],
              ),
            ),
            if (!tooFew)
              FormSaveBar(
                buttonKey: TestKeys.adminBatchSplitSubmit,
                saving: _splitting,
                error: _splitError,
                label: _movingCount == 0
                    ? 'Select stops to move'
                    : 'Move $_movingCount '
                          '${_movingCount == 1 ? 'stop' : 'stops'} to new batch',
                onPressed: _canSubmit ? _submit : null,
              ),
          ],
        ),
      ),
    );
  }
}

class _SplitNotice extends StatelessWidget {
  const _SplitNotice({required this.color, required this.message});

  final Color color;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.sm),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: const BorderRadius.all(AppRadii.sm),
          border: Border.all(color: color.withValues(alpha: 0.28)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.info_outline_rounded, size: 18, color: color),
            const SizedBox(width: AppSpacing.xs),
            Expanded(
              child: Text(
                message,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SplitBinChip extends StatelessWidget {
  const _SplitBinChip({
    required this.label,
    required this.count,
    required this.accent,
  });

  final String label;
  final int count;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: const BorderRadius.all(AppRadii.md),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: accent,
              fontWeight: FontWeight.w700,
            ),
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            '$count ${count == 1 ? 'stop' : 'stops'}',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: accent,
            ),
          ),
        ],
      ),
    );
  }
}
