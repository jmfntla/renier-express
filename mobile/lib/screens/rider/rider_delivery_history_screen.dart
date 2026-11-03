import '../../config/test_keys.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../config/design_tokens.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../utils/error_messages.dart';
import '../../utils/philippine_time.dart';
import '../../utils/status_palette.dart';
import '../../widgets/app_ui.dart';

class RiderDeliveryHistoryScreen extends ConsumerStatefulWidget {
  const RiderDeliveryHistoryScreen({super.key});

  @override
  ConsumerState<RiderDeliveryHistoryScreen> createState() =>
      _RiderDeliveryHistoryScreenState();
}

class _RiderDeliveryHistoryScreenState
    extends ConsumerState<RiderDeliveryHistoryScreen> {
  late Future<RiderDeliveryHistory> _historyFuture;
  String _batchFilter = 'all';
  String _statusFilter = 'all';
  String _assignmentFilter = 'all';

  @override
  void initState() {
    super.initState();
    _historyFuture = _load();
  }

  Future<RiderDeliveryHistory> _load({bool forceRefresh = false}) {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return Future.error('You need to sign in again.');
    }
    return ref
        .read(backendRepositoryProvider)
        .riderDeliveries(token, forceRefresh: forceRefresh);
  }

  Future<void> _refresh() async {
    final future = _load(forceRefresh: true);
    setState(() {
      _historyFuture = future;
    });
    await future;
  }

  void _openDetail(String orderId) {
    context.push('/rider/bookings/$orderId');
  }

  List<RiderDeliveryItem> _applyFilters(List<RiderDeliveryItem> deliveries) {
    return deliveries.where((d) {
      if (_batchFilter != 'all') {
        final selectedKey = '${d.batchId ?? ''}|${d.batchDate}';
        if (selectedKey != _batchFilter) {
          return false;
        }
      }
      // Same buckets the header card counts with, so a filter can never
      // select rows the card then leaves out of every tile.
      if (_statusFilter == 'active' && d.bucket.isArchived) {
        return false;
      }
      if (_statusFilter == 'completed' &&
          d.bucket != RiderStatusBucket.completed) {
        return false;
      }
      if (_statusFilter == 'failed' && d.bucket != RiderStatusBucket.failed) {
        return false;
      }
      if (_assignmentFilter != 'all' && d.stopType != _assignmentFilter) {
        return false;
      }
      return true;
    }).toList();
  }

  Future<void> _selectBatchFilter(List<RiderDeliveryItem> deliveries) async {
    final options = <_FilterOption>[
      const _FilterOption(value: 'all', label: 'All batches'),
      ..._batchOptions(deliveries),
    ];
    final selected = await _showFilterSheet(
      title: 'Filter by batch',
      currentValue: _batchFilter,
      options: options,
    );
    if (selected == null || !mounted) {
      return;
    }
    setState(() => _batchFilter = selected);
  }

  Future<void> _selectStatusFilter() async {
    final selected = await _showFilterSheet(
      title: 'Filter by status',
      currentValue: _statusFilter,
      options: const [
        _FilterOption(value: 'all', label: 'All statuses'),
        _FilterOption(value: 'active', label: 'Current'),
        _FilterOption(value: 'completed', label: 'Completed'),
        _FilterOption(value: 'failed', label: 'Failed'),
      ],
    );
    if (selected == null || !mounted) {
      return;
    }
    setState(() => _statusFilter = selected);
  }

  Future<void> _selectAssignmentFilter() async {
    final selected = await _showFilterSheet(
      title: 'Filter by assignment',
      currentValue: _assignmentFilter,
      options: const [
        _FilterOption(value: 'all', label: 'Pickup and delivery'),
        _FilterOption(value: 'pickup', label: 'Pickup only'),
        _FilterOption(value: 'delivery', label: 'Delivery only'),
      ],
    );
    if (selected == null || !mounted) {
      return;
    }
    setState(() => _assignmentFilter = selected);
  }

  Future<String?> _showFilterSheet({
    required String title,
    required String currentValue,
    required List<_FilterOption> options,
  }) {
    return showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.45,
                ),
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    for (final option in options)
                      TestKeys.semantics(
                        TestKeys.riderHistoryFilter(option.value),
                        ListTile(
                          key: TestKeys.riderHistoryFilter(option.value),
                          shape: RoundedRectangleBorder(
                            borderRadius: const BorderRadius.all(AppRadii.md),
                          ),
                          leading: Icon(
                            option.value == currentValue
                                ? Icons.radio_button_checked_rounded
                                : Icons.radio_button_unchecked_rounded,
                            color: option.value == currentValue
                                ? AppColors.primary
                                : AppColors.textTertiary,
                          ),
                          title: Text(option.label),
                          onTap: () => Navigator.of(context).pop(option.value),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<_FilterOption> _batchOptions(List<RiderDeliveryItem> deliveries) {
    final seen = <String>{};
    final options = <_FilterOption>[];
    for (final delivery in deliveries) {
      final value = '${delivery.batchId ?? ''}|${delivery.batchDate}';
      if (seen.contains(value)) {
        continue;
      }
      seen.add(value);
      final labelCode = delivery.batchCode ?? delivery.batchId ?? 'Batch';
      final labelDate = delivery.batchDate.isEmpty
          ? 'No date'
          : formatPhilippineRaw(delivery.batchDate, 'MMM d, yyyy');
      options.add(
        _FilterOption(value: value, label: '$labelCode - $labelDate'),
      );
    }
    return options;
  }

  String _batchFilterLabel(List<RiderDeliveryItem> deliveries) {
    if (_batchFilter == 'all') {
      return 'All batches';
    }
    final option = _batchOptions(deliveries).firstWhere(
      (item) => item.value == _batchFilter,
      orElse: () => const _FilterOption(value: 'all', label: 'All batches'),
    );
    return option.label;
  }

  String _statusFilterLabel() {
    return switch (_statusFilter) {
      'active' => 'Current',
      'completed' => 'Completed',
      'failed' => 'Failed',
      _ => 'All statuses',
    };
  }

  String _assignmentFilterLabel() {
    return switch (_assignmentFilter) {
      'pickup' => 'Pickup only',
      'delivery' => 'Delivery only',
      _ => 'Pickup and delivery',
    };
  }

  Map<String, List<RiderDeliveryItem>> _groupByBatch(
    List<RiderDeliveryItem> deliveries,
  ) {
    final grouped = <String, List<RiderDeliveryItem>>{};
    for (final delivery in deliveries) {
      final key = '${delivery.batchId ?? ''}|${delivery.batchDate}';
      grouped.putIfAbsent(key, () => []).add(delivery);
    }
    return grouped;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<RiderDeliveryHistory>(
      future: _historyFuture,
      builder: (context, snapshot) {
        final history = snapshot.data;
        return Column(
          children: [
            const CenteredTitleBar(title: 'Delivery History'),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _refresh,
                child: ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                      child: snapshot.connectionState == ConnectionState.waiting
                          ? const Padding(
                              padding: EdgeInsets.symmetric(vertical: 48),
                              child: Center(child: CircularProgressIndicator()),
                            )
                          : snapshot.hasError
                          ? TestKeys.semantics(
                              TestKeys.riderHistoryError,
                              EmptyStateCard(
                                key: TestKeys.riderHistoryError,
                                icon: Icons.error_outline_outlined,
                                title: 'Unable to load history',
                                message: describeError(ref, snapshot.error),
                              ),
                            )
                          : history == null
                          ? TestKeys.semantics(
                              TestKeys.riderHistoryEmpty,
                              const EmptyStateCard(
                                key: TestKeys.riderHistoryEmpty,
                                icon: Icons.history_outlined,
                                title: 'No deliveries yet',
                                message:
                                    'Completed deliveries will appear here.',
                              ),
                            )
                          : Builder(
                              builder: (_) {
                                final filtered = _applyFilters(
                                  history.deliveries,
                                );
                                final tally = RiderHistoryTally.fromDeliveries(
                                  filtered,
                                );
                                final grouped = _groupByBatch(filtered);
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _HistoryStats(tally: tally),
                                    const SizedBox(height: 16),
                                    // One Wrap rather than hand-packed Rows: the
                                    // labels change with the selection, so a fixed
                                    // two-then-one split left a chip stranded on its
                                    // own line.
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        _FilterChip(
                                          slot: 'batch',
                                          icon: Icons.inventory_2_outlined,
                                          label: _batchFilterLabel(
                                            history.deliveries,
                                          ),
                                          active: _batchFilter != 'all',
                                          onPressed: () => _selectBatchFilter(
                                            history.deliveries,
                                          ),
                                        ),
                                        _FilterChip(
                                          slot: 'status',
                                          icon: Icons.flag_outlined,
                                          label: _statusFilterLabel(),
                                          active: _statusFilter != 'all',
                                          onPressed: _selectStatusFilter,
                                        ),
                                        _FilterChip(
                                          slot: 'assignment',
                                          icon: Icons.swap_vert_rounded,
                                          label: _assignmentFilterLabel(),
                                          active: _assignmentFilter != 'all',
                                          onPressed: _selectAssignmentFilter,
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 20),
                                    Row(
                                      children: [
                                        Text(
                                          'Assigned Orders',
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 4,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppColors.surfaceAlt,
                                            borderRadius:
                                                const BorderRadius.all(
                                                  AppRadii.pill,
                                                ),
                                            border: Border.all(
                                              color: AppColors.border,
                                            ),
                                          ),
                                          child: Text(
                                            '${filtered.length}',
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodySmall
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w700,
                                                  color:
                                                      AppColors.textSecondary,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 12),
                                    if (filtered.isEmpty)
                                      TestKeys.semantics(
                                        TestKeys.riderHistoryRangeEmpty,
                                        const EmptyStateCard(
                                          key: TestKeys.riderHistoryRangeEmpty,
                                          icon: Icons.local_shipping_outlined,
                                          title: 'No matching assigned orders',
                                          message:
                                              'Try changing the filters above.',
                                        ),
                                      )
                                    else
                                      ...grouped.entries.map((entry) {
                                        final items = entry.value;
                                        final first = items.first;
                                        final headerCode =
                                            first.batchCode ??
                                            first.batchId ??
                                            'Batch';
                                        final headerDate =
                                            first.batchDate.isEmpty
                                            ? 'No batch date'
                                            : formatPhilippineRaw(
                                                first.batchDate,
                                                'MMMM d, yyyy',
                                              );
                                        return Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                top: 4,
                                                bottom: 10,
                                              ),
                                              child: Text(
                                                '$headerCode - $headerDate',
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .titleMedium
                                                    ?.copyWith(
                                                      color: AppColors
                                                          .textSecondary,
                                                    ),
                                              ),
                                            ),
                                            ...items.map(
                                              (delivery) => Padding(
                                                padding: const EdgeInsets.only(
                                                  bottom: 12,
                                                ),
                                                child: TestKeys.semantics(
                                                  TestKeys.riderHistoryCard(
                                                    delivery.stopId,
                                                  ),
                                                  _RiderDeliveryCard(
                                                    key:
                                                        TestKeys.riderHistoryCard(
                                                          delivery.stopId,
                                                        ),
                                                    delivery: delivery,
                                                    onTap: () => _openDetail(
                                                      delivery.orderId,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        );
                                      }),
                                  ],
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// The row breakdown of the filtered list. Every row lands in exactly one
/// tile, so the four tiles add up to the total printed above them.
///
/// It used to read "Total / Completed / Failed", which is laid out as a
/// partition but is not one: every cancelled row and every row still moving
/// (66 total against 46 + 12 shown) belonged to no tile at all (F45). The
/// counts come from [RiderHistoryTally], where the total is their sum by
/// construction rather than a second pass over the list.
class _HistoryStats extends StatelessWidget {
  const _HistoryStats({required this.tally});

  final RiderHistoryTally tally;

  @override
  Widget build(BuildContext context) {
    final divider = Container(width: 1, height: 42, color: AppColors.border);
    return SurfaceCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '${tally.total}',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                tally.total == 1 ? 'assigned order' : 'assigned orders',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _StatNumber(
                label: 'Completed',
                value: tally.completed.toString(),
                color: AppStatusColors.success,
              ),
              divider,
              _StatNumber(
                label: 'Failed',
                value: tally.failed.toString(),
                color: AppStatusColors.warning,
              ),
              divider,
              _StatNumber(
                label: 'Cancelled',
                value: tally.cancelled.toString(),
                color: AppStatusColors.neutral,
              ),
              divider,
              // The rows the "Current" status filter selects. Spelled out
              // here because a tile labelled "Current" beside "Completed"
              // reads as a date range rather than a state.
              _StatNumber(
                label: 'In progress',
                value: tally.inProgress.toString(),
                color: AppStatusColors.inProgress,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StatNumber extends StatelessWidget {
  const _StatNumber({
    required this.label,
    required this.value,
    this.color = AppColors.textPrimary,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

/// Cycles one filter. Only a filter that is actually narrowing the list gets
/// the brand colour, so a default screen reads calm and the chips that are
/// hiding rows stand out.
class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.slot,
    required this.label,
    required this.onPressed,
    required this.active,
    required this.icon,
  });

  final String slot;
  final String label;
  final VoidCallback onPressed;
  final bool active;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final foreground = active ? AppColors.primary : AppColors.textSecondary;

    return TestKeys.semantics(
      TestKeys.riderHistoryFilterChip(slot),
      OutlinedButton.icon(
        key: TestKeys.riderHistoryFilterChip(slot),
        onPressed: onPressed,
        icon: Icon(icon, size: 16, color: foreground),
        label: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: foreground,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
            const SizedBox(width: 2),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 18,
              color: foreground,
            ),
          ],
        ),
        style: OutlinedButton.styleFrom(
          backgroundColor: active ? AppColors.primaryTint : AppColors.surface,
          side: BorderSide(
            color: active ? AppColors.primary : AppColors.borderStrong,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          minimumSize: const Size(0, 38),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(AppRadii.pill),
          ),
        ),
      ),
    );
  }
}

class _RiderDeliveryCard extends StatelessWidget {
  const _RiderDeliveryCard({
    super.key,
    required this.delivery,
    required this.onTap,
  });

  final RiderDeliveryItem delivery;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Keyed on the row's own status, not on its stop kind: the pill and the
    // meta line used to be decided by two helpers that both fell through to
    // the stop kind, so "Out for delivery" was amber on a pickup row and red
    // on the delivery row under it (F46).
    final palette = statusStyleFor(delivery.status);
    return InkWell(
      onTap: onTap,
      borderRadius: const BorderRadius.all(AppRadii.md),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: const BorderRadius.all(AppRadii.md),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            delivery.referenceCode,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: AppColors.textTertiary),
                          ),
                          const SizedBox(height: 5),
                          // The leg is spelled out and pilled on the right;
                          // it no longer carries a colour of its own, so red
                          // and amber mean one thing on this card.
                          Text(
                            'Assigned as ${delivery.kind.title}',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: AppColors.textSecondary,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          const SizedBox(height: 4),
                          // This stop's own destination rather than both of
                          // the order's endpoints: one ellipsised line only
                          // ever had room for the origin (F47).
                          Text(
                            delivery.target.addressLine,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          const SizedBox(height: 4),
                          // The person the rider met at *this* stop. Showing
                          // the order's recipient put the recipient's name on
                          // a row labelled "Assigned as Pickup".
                          Text(
                            delivery.target.name,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          Text(
                            delivery.target.role,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: AppColors.textTertiary),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _metaLabel(delivery),
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: palette.foreground),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'Order',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: AppColors.textTertiary),
                        ),
                        const SizedBox(height: 2),
                        InfoPill(
                          label: formatStatusLabel(delivery.status),
                          backgroundColor: palette.background,
                          foregroundColor: palette.foreground,
                          icon: palette.icon,
                        ),
                        const SizedBox(height: 8),
                        InfoPill(
                          label: delivery.kind.title,
                          backgroundColor: AppColors.surfaceAlt,
                          foregroundColor: AppColors.textSecondary,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _metaLabel(RiderDeliveryItem delivery) {
    if (parsePhilippineDisplayDateTime(delivery.completedAt) != null) {
      return '${_statusCopy(delivery.status)} at ${formatPhilippineRaw(delivery.completedAt, 'h:mm a')}';
    }
    if (delivery.scheduledDate != null && delivery.scheduledDate!.isNotEmpty) {
      return 'Scheduled for ${formatPhilippineRaw(delivery.scheduledDate, 'MMM d, yyyy')}';
    }
    return _statusCopy(delivery.status);
  }

  String _statusCopy(String status) {
    if (status == 'delivered') {
      return 'Delivered';
    }
    if (status == 'failed_attempt') {
      return 'Failed attempt';
    }
    if (status == 'returned_to_sender') {
      return 'Returned to sender';
    }
    return formatStatusLabel(status);
  }
}

class _FilterOption {
  const _FilterOption({required this.value, required this.label});

  final String value;
  final String label;
}
