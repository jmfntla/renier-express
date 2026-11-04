import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/design_tokens.dart';
import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../utils/error_messages.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/form_screen.dart';

/// Full-screen picker for adding unassigned stops to an editable batch.
///
/// This used to be a bottom sheet that closed *before* the moves went out, so
/// a failure threw the selection away, and it fired every move at once, so a
/// same-day delivery could reach the server before its pickup and be refused
/// ("the pickup must be in the batch before the delivery can be added").
/// Here the moves run while the screen is open, pickups first; a failure keeps
/// whatever did not go in selected, and the screen pops with the ids that were
/// added once all of them are in.
class BatchAddOrdersScreen extends ConsumerStatefulWidget {
  const BatchAddOrdersScreen({
    required this.batch,
    required this.loadStops,
    required this.addStop,
    super.key,
  });

  final BatchDetail batch;

  /// Fetches the stops that may join [batch]; called again by Try again.
  final Future<List<BatchStopDetail>> Function() loadStops;

  /// Moves one stop into [batch]. Throwing keeps that stop selected.
  final Future<void> Function(String stopId) addStop;

  @override
  ConsumerState<BatchAddOrdersScreen> createState() =>
      _BatchAddOrdersScreenState();
}

class _BatchAddOrdersScreenState extends ConsumerState<BatchAddOrdersScreen> {
  /// Below this many rows the whole list fits on a phone screen and a search
  /// field is only in the way.
  static const _searchThreshold = 6;

  final _searchCtrl = TextEditingController();
  late Future<List<BatchStopDetail>> _stopsFuture;
  final Set<String> _selectedIds = <String>{};

  /// Stops already moved in by a run that then failed part-way. They leave
  /// the list, and the screen returns them even if the admin leaves without
  /// retrying the rest, so the batch underneath still refreshes.
  final List<String> _addedIds = <String>[];
  bool _adding = false;
  String? _addError;

  @override
  void initState() {
    super.initState();
    _stopsFuture = widget.loadStops();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  bool get _isDirty => _selectedIds.isNotEmpty;

  void _retryLoad() {
    setState(() {
      _stopsFuture = widget.loadStops();
    });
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

  Future<void> _submit(List<BatchStopDetail> stops) async {
    if (_adding || _selectedIds.isEmpty) return;
    FocusScope.of(context).unfocus();
    final picked = [
      for (final stop in stops)
        if (_selectedIds.contains(stop.id)) stop,
    ];
    setState(() {
      _adding = true;
      _addError = null;
    });

    final failures = <Object>[];
    Future<void> attempt(BatchStopDetail stop) async {
      try {
        await widget.addStop(stop.id);
        _addedIds.add(stop.id);
        _selectedIds.remove(stop.id);
      } catch (error) {
        failures.add(error);
      }
    }

    // A same-day delivery is refused unless its pickup is already in the
    // batch, so every pickup lands before any delivery is sent.
    await Future.wait(picked.where((s) => s.kind.isPickup).map(attempt));
    await Future.wait(picked.where((s) => !s.kind.isPickup).map(attempt));

    if (!mounted) return;
    if (failures.isEmpty) {
      Navigator.of(context).pop(List<String>.unmodifiable(_addedIds));
      return;
    }
    final reason = describeError(
      ref,
      failures.first,
      fallback:
          'Could not add these stops. Check your connection and try again.',
    );
    final addedNow = picked.length - failures.length;
    setState(() {
      _adding = false;
      _addError = addedNow == 0
          ? reason
          : 'Added $addedNow of ${picked.length}. '
                '${failures.length} still selected: $reason';
    });
  }

  Future<void> _leave() async {
    if (_adding) return;
    if (_isDirty) {
      final discard = await confirmDiscardChanges(
        context,
        title: 'Discard selection?',
        message:
            '${_countLabel(_selectedIds.length)} selected will not be added '
            'to ${widget.batch.displayCode}.',
      );
      if (!discard || !mounted) return;
    }
    Navigator.of(
      context,
    ).pop(_addedIds.isEmpty ? null : List<String>.unmodifiable(_addedIds));
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_adding && !_isDirty && _addedIds.isEmpty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: AppShell(
        child: Column(
          children: [
            CenteredTitleBar(
              title: 'Add stops',
              leading: TestKeys.semantics(
                TestKeys.adminBatchOrdersClose,
                IconButton(
                  key: TestKeys.adminBatchOrdersClose,
                  tooltip: 'Close',
                  onPressed: _adding ? null : _leave,
                  icon: const Icon(Icons.close_rounded),
                ),
              ),
            ),
            Expanded(
              child: FutureBuilder<List<BatchStopDetail>>(
                future: _stopsFuture,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return _buildLoadError(snapshot.error);
                  }
                  final stops = [
                    for (final stop
                        in snapshot.data ?? const <BatchStopDetail>[])
                      if (!_addedIds.contains(stop.id)) stop,
                  ];
                  if (stops.isEmpty) return _buildEmpty();
                  return _buildPicker(stops);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildIntro() {
    return Text(
      'Stops without a batch for ${widget.batch.displayCode} '
      '(${formatStatusLabel(widget.batch.hub)}, same date). '
      'Pickup and delivery are listed separately.',
      style: Theme.of(
        context,
      ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
    );
  }

  Widget _buildLoadError(Object? error) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        TestKeys.semantics(
          TestKeys.adminBatchOrdersError,
          EmptyStateCard(
            key: TestKeys.adminBatchOrdersError,
            icon: Icons.error_outline_rounded,
            title: "We couldn't load stops. Try again.",
            message: describeError(ref, error),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        TestKeys.semantics(
          TestKeys.adminBatchOrdersRetry,
          ElevatedButton(
            key: TestKeys.adminBatchOrdersRetry,
            onPressed: _retryLoad,
            child: const Text('Try Again'),
          ),
        ),
      ],
    );
  }

  Widget _buildEmpty() {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        _buildIntro(),
        const SizedBox(height: AppSpacing.md),
        TestKeys.semantics(
          TestKeys.adminBatchOrdersEmpty,
          EmptyStateCard(
            key: TestKeys.adminBatchOrdersEmpty,
            icon: Icons.inventory_2_outlined,
            title: 'No stops without a batch',
            message: _addedIds.isEmpty
                ? 'There are no stops without a batch for this date and hub.'
                : 'Every remaining stop for this date and hub is now in '
                      '${widget.batch.displayCode}.',
          ),
        ),
      ],
    );
  }

  Widget _buildPicker(List<BatchStopDetail> stops) {
    final query = _searchCtrl.text;
    final visible = stops.where((s) => batchStopMatches(s, query)).toList();
    final count = _selectedIds.length;

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              20,
              AppSpacing.md,
              20,
              AppSpacing.lg,
            ),
            children: [
              _buildIntro(),
              if (stops.length >= _searchThreshold) ...[
                const SizedBox(height: AppSpacing.sm),
                TestKeys.semantics(
                  TestKeys.adminBatchOrdersSearch,
                  TextField(
                    key: TestKeys.adminBatchOrdersSearch,
                    controller: _searchCtrl,
                    enabled: !_adding,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: 'Search booking code, name or address',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear search',
                              onPressed: () =>
                                  setState(() => _searchCtrl.clear()),
                              icon: const Icon(Icons.close_rounded),
                            ),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.sm),
              Semantics(
                liveRegion: true,
                child: Text(
                  query.trim().isEmpty
                      ? '$count of ${_countLabel(stops.length)} selected'
                      : '${visible.length} shown - $count selected',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              if (visible.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
                  child: Text(
                    'No stops match "${query.trim()}".',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              for (final stop in visible) ...[
                BatchStopPickTile(
                  stop: stop,
                  selected: _selectedIds.contains(stop.id),
                  onChanged: _adding ? null : (value) => _toggle(stop, value),
                ),
                const SizedBox(height: 12),
              ],
            ],
          ),
        ),
        FormSaveBar(
          buttonKey: TestKeys.adminBatchAddToBatch,
          saving: _adding,
          error: _addError,
          label: count == 0
              ? 'Select stops to add'
              : 'Add ${_countLabel(count)}',
          onPressed: count == 0 ? null : () => _submit(stops),
        ),
      ],
    );
  }
}

String _countLabel(int count) => '$count stop${count == 1 ? '' : 's'}';

/// One selectable stop in the add-orders and split-batch screens.
///
/// Shows what an admin needs to choose without opening the stop: the
/// reference, whether it is the pickup or the delivery half, who the rider
/// meets and where, the other end of the order, the time window and the item.
class BatchStopPickTile extends StatelessWidget {
  const BatchStopPickTile({
    super.key,
    required this.stop,
    required this.selected,
    required this.onChanged,
    this.accent = AppColors.primary,
    this.accentTint = AppColors.primaryTint,
    this.showMoveArrow = false,
  });

  final BatchStopDetail stop;
  final bool selected;

  /// Null disables the row (while a request is in flight).
  final ValueChanged<bool>? onChanged;
  final Color accent;
  final Color accentTint;

  /// Marks a selected row as leaving, for the split screen.
  final bool showMoveArrow;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final target = stop.target;
    final isPickup = target.isPickup;
    final typeColor = isPickup ? AppStatusColors.success : AppColors.primary;
    final window = (stop.timeWindowPreference ?? '').trim();
    final item = (stop.itemDescription ?? '').trim();
    final toggle = onChanged == null ? null : () => onChanged!(!selected);

    return TestKeys.semantics(
      TestKeys.adminBatchStopPick(stop.id),
      InkWell(
        key: TestKeys.adminBatchStopPick(stop.id),
        onTap: toggle,
        borderRadius: const BorderRadius.all(AppRadii.md),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: selected ? accentTint : AppColors.surface,
            borderRadius: const BorderRadius.all(AppRadii.md),
            border: Border.all(color: selected ? accent : AppColors.border),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Checkbox(
                value: selected,
                activeColor: accent,
                onChanged: toggle == null ? null : (_) => toggle(),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            stop.referenceCode ?? stop.id,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.labelMedium?.copyWith(
                              color: AppColors.textSecondary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        InfoPill(
                          label: isPickup ? 'Pickup' : 'Delivery',
                          backgroundColor: typeColor.withValues(alpha: 0.12),
                          foregroundColor: typeColor,
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      target.targetLine,
                      style: textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      target.address,
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.textTertiary,
                      ),
                    ),
                    if (target.counterpartLine != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        target.counterpartLine!,
                        style: textTheme.bodyMedium?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                    if (window.isNotEmpty || item.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        [
                          if (window.isNotEmpty) formatStatusLabel(window),
                          if (item.isNotEmpty) item,
                        ].join(' - '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (showMoveArrow && selected)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Icon(
                    Icons.arrow_forward_rounded,
                    size: 16,
                    color: accent,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Matches a stop against a free-text filter: reference, either party, either
/// address, or the item.
bool batchStopMatches(BatchStopDetail stop, String query) {
  final needle = query.trim().toLowerCase();
  if (needle.isEmpty) return true;
  return [
    stop.referenceCode,
    stop.contactName,
    stop.address,
    stop.recipientName,
    stop.senderName,
    stop.pickupAddress,
    stop.dropoffAddress,
    stop.itemDescription,
  ].any((field) => (field ?? '').toLowerCase().contains(needle));
}
