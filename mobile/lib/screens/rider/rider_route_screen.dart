import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../config/design_tokens.dart';
import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../utils/error_messages.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/live_refresh.dart';
import '../../widgets/offline_banner.dart';
import '../../widgets/route_preview_map.dart';

class RiderRouteScreen extends ConsumerStatefulWidget {
  const RiderRouteScreen({super.key, this.initialBatchId});

  final String? initialBatchId;

  @override
  ConsumerState<RiderRouteScreen> createState() => _RiderRouteScreenState();
}

class _RiderRouteScreenState extends ConsumerState<RiderRouteScreen>
    with LiveRefreshMixin {
  late Future<List<RouteStop>> _routeFuture;
  late String? _selectedBatchId;
  bool _isMarkingArrivedAtHub = false;

  @override
  void initState() {
    super.initState();
    _selectedBatchId = widget.initialBatchId;
    _routeFuture = _load();
    startLiveRefresh();
  }

  @override
  Future<void> onLiveRefresh() => _silentRefresh();

  Future<List<RouteStop>> _load({bool forceRefresh = false}) {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return Future.value(const []);
    }
    return ref
        .read(backendRepositoryProvider)
        .riderTodayRoute(token, forceRefresh: forceRefresh);
  }

  Future<void> _refresh() async {
    final future = _load(forceRefresh: true);
    if (!mounted) {
      return;
    }
    setState(() {
      _routeFuture = future;
    });
    await future;
  }

  /// Background refresh: swaps in already-resolved stops so the route does not
  /// flash back through its loading state on every poll.
  Future<void> _silentRefresh() async {
    final stops = await _load(forceRefresh: true);
    if (!mounted) {
      return;
    }
    setState(() {
      _routeFuture = Future<List<RouteStop>>.value(stops);
    });
  }

  Future<void> _openActions(RouteStop stop) async {
    await context.push(
      '/rider/execute/${stop.orderId}/${stop.stopId}',
      extra: stop,
    );
    if (mounted) {
      await _refresh();
    }
  }

  Future<void> _markArrivedAtHub(String batchId, int pendingCount) async {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return;
    }

    final confirmed = await showAppConfirmationDialog(
      context: context,
      title: 'Mark all picked up items as arrived at hub?',
      message:
          'This will update all picked-up items in this batch as arrived at hub.',
      confirmLabel: 'Mark all',
    );
    if (!confirmed || !mounted) {
      return;
    }

    setState(() => _isMarkingArrivedAtHub = true);
    try {
      await ref
          .read(backendRepositoryProvider)
          .markBatchArrivedAtHub(token, batchId: batchId);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Marked $pendingCount picked-up item${pendingCount == 1 ? '' : 's'} as arrived at hub.',
          ),
        ),
      );
      await _refresh();
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(describeError(ref, error))));
    } finally {
      if (mounted) {
        setState(() => _isMarkingArrivedAtHub = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppShell(
      child: FutureBuilder<List<RouteStop>>(
        future: _routeFuture,
        builder: (context, snapshot) {
          final allStops = snapshot.data ?? const <RouteStop>[];
          final stops = _selectedBatchId == null
              ? allStops
              : allStops
                    .where((stop) => stop.batchId == _selectedBatchId)
                    .toList(growable: false);
          final batchLabels = stops
              .map((stop) => stop.batchCode ?? stop.batchId)
              .where((value) => value.trim().isNotEmpty)
              .toSet();
          final screenTitle = batchLabels.length == 1
              ? batchLabels.first
              : 'Today\'s Route';
          final offlineSyncedAt = ref
              .read(backendRepositoryProvider)
              .offlineDataTimestamp('rider.route.today');
          return Column(
            children: [
              CenteredTitleBar(
                title: screenTitle,
                leading: TestKeys.semantics(
                  TestKeys.riderRouteBack,
                  IconButton(
                    key: TestKeys.riderRouteBack,
                    onPressed: () {
                      if (context.canPop()) {
                        context.pop();
                      } else {
                        context.go('/rider');
                      }
                    },
                    icon: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 18,
                    ),
                  ),
                ),
              ),
              if (offlineSyncedAt != null)
                OfflineDataBanner(syncedAt: offlineSyncedAt),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _refresh,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                    children: [
                      snapshot.connectionState == ConnectionState.waiting
                          ? const Padding(
                              padding: EdgeInsets.symmetric(vertical: 48),
                              child: Center(child: CircularProgressIndicator()),
                            )
                          : snapshot.hasError
                          ? TestKeys.semantics(
                              TestKeys.riderRouteError,
                              EmptyStateCard(
                                key: TestKeys.riderRouteError,
                                icon: Icons.error_outline_rounded,
                                title: 'Unable to load route',
                                message: describeError(ref, snapshot.error),
                              ),
                            )
                          : allStops.isEmpty
                          ? TestKeys.semantics(
                              TestKeys.riderRouteNoRoute,
                              const EmptyStateCard(
                                key: TestKeys.riderRouteNoRoute,
                                icon: Icons.route_rounded,
                                title: 'No assigned route today',
                                message:
                                    'Optimized rider batches will appear here once assigned.',
                              ),
                            )
                          : stops.isEmpty
                          ? TestKeys.semantics(
                              TestKeys.riderRouteBatchUnavailable,
                              const EmptyStateCard(
                                key: TestKeys.riderRouteBatchUnavailable,
                                icon: Icons.inventory_2_outlined,
                                title: 'Batch not available',
                                message:
                                    'This batch is no longer part of the rider route.',
                              ),
                            )
                          : _buildRouteContent(context, stops),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildRouteContent(BuildContext context, List<RouteStop> stops) {
    final sortedStops = [...stops]
      ..sort((a, b) => a.sequence.compareTo(b.sequence));
    // One counting helper for this card and the home screen's batch card, so
    // the two cannot disagree about the same batch.
    final progress = RouteProgress.fromStops(sortedStops);
    final ongoingStops = sortedStops
        .where((stop) => !stop.isCompleted)
        .toList(growable: false);
    final finishedStops = sortedStops
        .where((stop) => stop.isCompleted)
        .toList(growable: false);
    final activeStop = ongoingStops.cast<RouteStop?>().firstWhere(
      (s) => !s!.isCompleted,
      orElse: () => null,
    );
    final pickedUpStops = finishedStops
        .where(
          (stop) =>
              stop.type == 'PICKUP' &&
              (stop.orderStatus == 'picked_up' ||
                  stop.orderStatus == 'in_transit'),
        )
        .toList(growable: false);
    final arrivedAtHubStops = finishedStops
        .where(
          (stop) =>
              stop.type == 'PICKUP' &&
              !pickedUpStops.any((item) => item.stopId == stop.stopId),
        )
        .toList(growable: false);
    final deliveredStops = finishedStops
        .where(
          (stop) => stop.type == 'DELIVERY' && stop.orderStatus == 'delivered',
        )
        .toList(growable: false);
    final pendingHubUpdates = sortedStops
        .where(
          (stop) =>
              stop.type == 'PICKUP' &&
              stop.isCompleted &&
              (stop.orderStatus == 'picked_up' ||
                  stop.orderStatus == 'in_transit'),
        )
        .length;
    final batchIds = sortedStops.map((stop) => stop.batchId).toSet();
    final summaryBatchId = batchIds.length == 1 ? batchIds.first : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _RouteSummaryCard(progress: progress),
        const SizedBox(height: 16),
        _RoutePreviewCard(stops: sortedStops),
        const SizedBox(height: 16),
        Text('Ongoing Stops', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        if (ongoingStops.isEmpty)
          const SurfaceCard(child: Text('No remaining stops in this batch.'))
        else
          ...ongoingStops.map((stop) {
            final isActive =
                activeStop != null && stop.stopId == activeStop.stopId;
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _RouteStopCard(
                stop: stop,
                isActive: isActive,
                onTap: () => _openActions(stop),
              ),
            );
          }),
        _buildStopSection(
          context,
          title: 'Picked up',
          stops: pickedUpStops,
          emptyMessage: 'Picked up stops will appear here once collected.',
          trailing: summaryBatchId == null || pendingHubUpdates == 0
              ? null
              : TestKeys.semantics(
                  TestKeys.riderRouteArrivedAtHub,
                  TextButton(
                    key: TestKeys.riderRouteArrivedAtHub,
                    onPressed: _isMarkingArrivedAtHub
                        ? null
                        : () => _markArrivedAtHub(
                            summaryBatchId,
                            pendingHubUpdates,
                          ),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(0, 44),
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text(
                      _isMarkingArrivedAtHub
                          ? 'Updating...'
                          : 'Mark all as arrived at hub',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
        ),
        _buildStopSection(
          context,
          title: 'Arrived at hub',
          stops: arrivedAtHubStops,
          emptyMessage:
              'Stops arrived at hub will appear here once they are turned in.',
        ),
        _buildStopSection(
          context,
          title: 'Delivered',
          stops: deliveredStops,
          emptyMessage: 'Delivered stops will appear here once completed.',
        ),
      ],
    );
  }

  Widget _buildStopSection(
    BuildContext context, {
    required String title,
    required List<RouteStop> stops,
    required String emptyMessage,
    Widget? trailing,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final shouldStack = trailing != null && constraints.maxWidth < 360;

            if (shouldStack) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 8),
                  Align(alignment: Alignment.centerRight, child: trailing),
                ],
              );
            }

            return Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleLarge),
                const Spacer(),
                ?trailing,
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        if (stops.isEmpty)
          SurfaceCard(child: Text(emptyMessage))
        else
          ...stops.map((stop) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _RouteStopCard(
                stop: stop,
                isActive: false,
                onTap: () => _openActions(stop),
              ),
            );
          }),
      ],
    );
  }
}

class _RouteSummaryCard extends StatelessWidget {
  const _RouteSummaryCard({required this.progress});

  final RouteProgress progress;

  @override
  Widget build(BuildContext context) {
    final allDone = progress.isComplete;
    final accent = allDone ? AppColors.accent : AppColors.primary;

    return SurfaceCard(
      tint: allDone ? AppColors.accentTint : AppColors.primaryTint,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                allDone ? Icons.check_circle_rounded : Icons.route_rounded,
                color: accent,
                size: 22,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  allDone
                      ? 'All stops completed'
                      : 'Current: ${(progress.currentKind ?? StopKind.delivery).title} stop',
                  style: Theme.of(
                    context,
                  ).textTheme.titleMedium?.copyWith(color: accent),
                ),
              ),
              // The figure and the bar are both the completed count, which is
              // what the home screen's batch card reports too. The current
              // stop's position is a different number and gets its own line
              // below; it used to be printed here under a "/ N Stops" label
              // above a bar bound to the count.
              Text(
                '${progress.completed} / ${progress.total} Done',
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(color: accent),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              minHeight: 6,
              value: progress.fraction,
              // A white track on a tinted card reads as a filled bar, so an
              // untouched route looked finished. A washed-out accent reads as
              // the empty part of the same bar.
              backgroundColor: accent.withValues(alpha: 0.2),
              valueColor: AlwaysStoppedAnimation<Color>(accent),
            ),
          ),
          if (!allDone && progress.currentSequence != null) ...[
            const SizedBox(height: 8),
            Text(
              'On stop ${progress.currentSequence} of ${progress.total} - ${progress.remaining} remaining',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
            ),
          ],
        ],
      ),
    );
  }
}

class _RoutePreviewCard extends StatelessWidget {
  const _RoutePreviewCard({required this.stops});

  final List<RouteStop> stops;

  @override
  Widget build(BuildContext context) {
    final validStops = stops
        .where(
          (stop) =>
              stop.latitude.abs() > 0.0001 || stop.longitude.abs() > 0.0001,
        )
        .toList(growable: false);
    if (validStops.isEmpty) {
      return TestKeys.semantics(
        TestKeys.riderRoutePreviewEmpty,
        const EmptyStateCard(
          key: TestKeys.riderRoutePreviewEmpty,
          icon: Icons.map_outlined,
          title: 'Route preview unavailable',
          message: 'The assigned stops do not have map coordinates yet.',
        ),
      );
    }

    final hubs = validStops.map((stop) => stop.hub).whereType<String>().toSet();
    final hubId = hubs.length == 1 ? hubs.first : null;

    return SurfaceCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Route Preview',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Pan and zoom the map, then tap a stop pin to inspect its reference code.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: RoutePreviewMap(
              mapId: 'rider-route-preview',
              hubId: hubId,
              stops: validStops
                  .map(
                    (stop) => RoutePreviewStop(
                      id: stop.stopId,
                      sequence: stop.sequence,
                      latitude: stop.latitude,
                      longitude: stop.longitude,
                      isPickup: stop.kind.isPickup,
                      title: '${stop.sequence}. ${stop.kind.title}',
                      snippet: stop.referenceCode.isEmpty
                          ? stop.address
                          : stop.referenceCode,
                    ),
                  )
                  .toList(growable: false),
            ),
          ),
        ],
      ),
    );
  }
}

class _RouteStopCard extends StatelessWidget {
  const _RouteStopCard({
    required this.stop,
    required this.isActive,
    required this.onTap,
  });

  final RouteStop stop;
  final bool isActive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final target = stop.target;
    final isPickup = target.isPickup;
    final typeColor = isPickup ? AppColors.accent : AppColors.primary;
    final typeTint = isPickup ? AppColors.accentTint : AppColors.primaryTint;

    final cardTint = stop.isCompleted
        ? AppColors.accentTint
        : isActive
        ? typeTint
        : Colors.white;

    // The stop's own destination leads; the other end of the order follows as
    // context. Rendering the order's endpoints made a pickup stop and a
    // delivery stop on the same order read identically.
    final nextAction = riderPrimaryAction(target.kind, stop.orderStatus);

    return TestKeys.semantics(
      TestKeys.riderStopItem(stop.stopId),
      InkWell(
        key: TestKeys.riderStopItem(stop.stopId),
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          decoration: BoxDecoration(
            color: cardTint,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            _SequenceBadge(
                              sequence: stop.sequence,
                              isCompleted: stop.isCompleted,
                              isActive: isActive,
                              typeColor: typeColor,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                stop.referenceCode.isNotEmpty
                                    ? stop.referenceCode
                                    : stop.orderId,
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: AppColors.textSecondary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                            if (stop.isCompleted)
                              _TypeChip(
                                label: 'Done',
                                color: AppColors.accent,
                                tint: AppColors.accentTint,
                              )
                            else
                              _TypeChip(
                                label: target.kind.chipLabel,
                                color: typeColor,
                                tint: typeTint,
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        _StopAddressRow(
                          icon: isPickup
                              ? Icons.radio_button_checked_rounded
                              : Icons.location_on_rounded,
                          iconColor: typeColor,
                          label: target.targetLine,
                          sublabel: target.address,
                        ),
                        if (target.counterpartLine != null) ...[
                          const SizedBox(height: 6),
                          _StopAddressRow(
                            icon: isPickup
                                ? Icons.location_on_outlined
                                : Icons.radio_button_checked_rounded,
                            iconColor: AppColors.textTertiary,
                            label: target.counterpartLine!,
                            dimmed: true,
                          ),
                        ],
                        // Cash is collected on the delivery leg only. This used
                        // to render on the pickup stop of the same order too,
                        // which invites collecting twice.
                        if (target.kind.collectsCash &&
                            stop.paymentOnDelivery &&
                            (stop.totalCollectionAmount ?? 0) > 0) ...[
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.primaryTint,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'COD: ${_formatPhp(stop.totalCollectionAmount ?? 0)}',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: AppColors.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                          ),
                        ],
                        if (isActive && !stop.isCompleted) ...[
                          const SizedBox(height: 12),
                          SizedBox(
                            width: double.infinity,
                            child: TestKeys.semantics(
                              TestKeys.riderRouteStopAction,
                              ElevatedButton(
                                key: TestKeys.riderRouteStopAction,
                                onPressed: onTap,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.primary,
                                  foregroundColor: Colors.white,
                                ),
                                child: Text(
                                  // Derived from the stop's own kind, so a
                                  // PICKUP stop can no longer offer "Capture POD
                                  // & Complete" because the *order* has moved on.
                                  nextAction == null
                                      ? 'Open Stop'
                                      : riderActionLabel(nextAction),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TypeChip extends StatelessWidget {
  const _TypeChip({
    required this.label,
    required this.color,
    required this.tint,
  });

  final String label;
  final Color color;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: tint,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

class _StopAddressRow extends StatelessWidget {
  const _StopAddressRow({
    required this.icon,
    required this.iconColor,
    required this.label,
    this.sublabel,
    this.dimmed = false,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final String? sublabel;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(
            icon,
            size: 14,
            color: dimmed ? AppColors.textTertiary : iconColor,
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: dimmed
                      ? AppColors.textTertiary
                      : AppColors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (sublabel != null) ...[
                const SizedBox(height: 1),
                Text(
                  sublabel!,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _SequenceBadge extends StatelessWidget {
  const _SequenceBadge({
    required this.sequence,
    required this.isCompleted,
    required this.isActive,
    required this.typeColor,
  });

  final int sequence;
  final bool isCompleted;
  final bool isActive;
  final Color typeColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: isCompleted
            ? AppColors.accentTint
            : isActive
            ? typeColor
            : AppColors.surfaceAlt,
        shape: BoxShape.circle,
        border: Border.all(
          color: isCompleted
              ? AppColors.accent
              : isActive
              ? typeColor
              : typeColor.withValues(alpha: 0.5),
        ),
      ),
      child: Center(
        child: Text(
          '$sequence',
          style: TextStyle(
            color: isCompleted
                ? AppColors.accent
                : isActive
                ? Colors.white
                : typeColor,
            fontWeight: FontWeight.w700,
            fontSize: 13,
          ),
        ),
      ),
    );
  }
}

String _formatPhp(double amount) => 'PHP ${amount.toStringAsFixed(2)}';
