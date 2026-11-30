import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../config/design_tokens.dart';
import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../utils/error_messages.dart';
import '../../utils/philippine_time.dart';
import '../../utils/simulated_clock.dart';
import '../../utils/status_palette.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/profile_avatar.dart';
import '../../widgets/live_refresh.dart';
import '../../widgets/simulated_clock_banner.dart';
import '../../widgets/offline_banner.dart';

class RiderHomeScreen extends ConsumerStatefulWidget {
  const RiderHomeScreen({super.key});

  @override
  ConsumerState<RiderHomeScreen> createState() => _RiderHomeScreenState();
}

class _RiderHomeScreenState extends ConsumerState<RiderHomeScreen>
    with LiveRefreshMixin {
  late Future<List<RouteStop>> _routeStopsFuture;
  late Future<RiderEarningsSummary> _earningsFuture;
  late Future<List<NotificationItem>> _notificationsFuture;
  Timer? _countdownTimer;
  bool _isHandlingInsertion = false;

  @override
  void initState() {
    super.initState();
    _routeStopsFuture = _loadRouteStops();
    _earningsFuture = _loadEarnings();
    _notificationsFuture = _loadNotifications();
    unawaited(_preloadRiderPages());
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() {});
      }
    });
    startLiveRefresh();
  }

  @override
  Future<void> onLiveRefresh() => _silentRefresh();

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  Future<List<RouteStop>> _loadRouteStops({bool forceRefresh = false}) {
    final session = ref.read(sessionProvider);
    final token = session?.accessToken;
    if (token == null || token.isEmpty) {
      return Future.value(const []);
    }

    return ref
        .read(backendRepositoryProvider)
        .riderTodayRoute(token, forceRefresh: forceRefresh);
  }

  Future<List<NotificationItem>> _loadNotifications({
    bool forceRefresh = false,
  }) async {
    final session = ref.read(sessionProvider);
    final token = session?.accessToken;
    if (token == null || token.isEmpty) {
      _setUnreadFlag(false);
      return const [];
    }

    try {
      final notifications = await ref
          .read(backendRepositoryProvider)
          .notifications(
            token,
            limit: 20,
            offset: 0,
            forceRefresh: forceRefresh,
          );
      _setUnreadFlag(notifications.any((item) => !item.isRead));
      return notifications;
    } catch (error) {
      debugPrint('Failed to refresh notification badge: $error');
      return const [];
    }
  }

  Future<RiderEarningsSummary> _loadEarnings({bool forceRefresh = false}) {
    final session = ref.read(sessionProvider);
    final token = session?.accessToken;
    if (token == null || token.isEmpty) {
      return Future.value(
        const RiderEarningsSummary(
          totalCompleted: 0,
          totalEarningsPhp: 0,
          todayCompleted: 0,
          todayEarningsPhp: 0,
          history: [],
        ),
      );
    }

    // The earnings card only mounts after the route succeeds. Listen now so
    // errors are handled even when that card is absent, while preserving the
    // failed future for the card's existing error state.
    return ref
        .read(backendRepositoryProvider)
        .riderEarnings(token, forceRefresh: forceRefresh)
      ..ignore();
  }

  Future<void> _refresh() async {
    final routeFuture = _loadRouteStops(forceRefresh: true);
    final earningsFuture = _loadEarnings(forceRefresh: true);
    final notificationsFuture = _loadNotifications(forceRefresh: true);
    if (!mounted) {
      return;
    }
    setState(() {
      _routeStopsFuture = routeFuture;
      _earningsFuture = earningsFuture;
      _notificationsFuture = notificationsFuture;
    });
    try {
      await Future.wait([routeFuture, earningsFuture, notificationsFuture]);
    } catch (_) {
      // The FutureBuilders above display load failures.
    }
  }

  /// Background refresh: swaps in already-resolved data so the dashboard does
  /// not flash back through its loading state on every poll.
  Future<void> _silentRefresh() async {
    final results = await Future.wait([
      _loadRouteStops(forceRefresh: true),
      _loadEarnings(forceRefresh: true),
      _loadNotifications(forceRefresh: true),
    ]);
    if (!mounted) {
      return;
    }
    setState(() {
      _routeStopsFuture = Future<List<RouteStop>>.value(
        results[0] as List<RouteStop>,
      );
      _earningsFuture = Future<RiderEarningsSummary>.value(
        results[1] as RiderEarningsSummary,
      );
      _notificationsFuture = Future<List<NotificationItem>>.value(
        results[2] as List<NotificationItem>,
      );
    });
  }

  Future<void> _preloadRiderPages() async {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return;
    }
    await ref.read(backendRepositoryProvider).preloadRiderPrimaryData(token);
  }

  void _openNotifications() {
    context.go('/rider/notifications');
  }

  Future<void> _openRoute() async {
    await context.push('/rider/route');
    if (mounted) {
      await _refresh();
    }
  }

  Future<void> _openBatch(String batchId) async {
    await context.push('/rider/route?batchId=$batchId');
    if (mounted) {
      await _refresh();
    }
  }

  // Earnings lives outside the rider shell and its back button pops, so it has
  // to be pushed. Refresh on return like _openBatch so today's figure is fresh.
  Future<void> _openEarnings() async {
    await context.push('/rider/earnings');
    if (mounted) {
      await _refresh();
    }
  }

  String _currentStopLabel(List<RouteStop> stops) {
    final current =
        stops
            .where(
              (s) =>
                  !s.isCompleted &&
                  s.orderStatus != 'delivered' &&
                  s.orderStatus != 'failed_attempt',
            )
            .toList()
          ..sort((a, b) => a.sequence.compareTo(b.sequence));
    if (current.isNotEmpty && current.first.type == 'PICKUP') {
      return 'Continue Pickup';
    }
    return 'Continue Delivery';
  }

  void _continueDelivery(List<RouteStop> stops) {
    final sortedStops = [...stops]
      ..sort((a, b) => a.sequence.compareTo(b.sequence));

    final currentStop = sortedStops
        .where(
          (stop) =>
              !stop.isCompleted &&
              stop.orderStatus != 'delivered' &&
              stop.orderStatus != 'failed_attempt',
        )
        .firstOrNull;

    if (currentStop != null) {
      context
          .push(
            '/rider/execute/${currentStop.orderId}/${currentStop.stopId}',
            extra: currentStop,
          )
          .then((_) {
            if (mounted) _refresh();
          });
      return;
    }

    _openRoute();
  }

  Future<void> _acceptInsertion({
    required String batchId,
    required String orderId,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return;
    }

    setState(() => _isHandlingInsertion = true);
    try {
      await ref
          .read(backendRepositoryProvider)
          .acceptIntradayInsertion(token, batchId: batchId, orderId: orderId);
      showSuccessSnackBarOn(messenger, 'Insertion accepted and route updated.');
      if (mounted) await _refresh();
    } catch (error) {
      showErrorSnackBarOn(messenger, describeError(ref, error));
    } finally {
      if (mounted) {
        setState(() => _isHandlingInsertion = false);
      }
    }
  }

  Future<void> _declineInsertion({
    required String batchId,
    required String orderId,
  }) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Decline Insertion'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.of(context).pop('Too far from route'),
            child: const Text('Too far from route'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.of(context).pop('Vehicle capacity full'),
            child: const Text('Vehicle capacity full'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.of(context).pop('Schedule conflict'),
            child: const Text('Schedule conflict'),
          ),
        ],
      ),
    );
    if (reason == null || !mounted) {
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return;
    }

    setState(() => _isHandlingInsertion = true);
    try {
      await ref
          .read(backendRepositoryProvider)
          .declineIntradayInsertion(
            token,
            batchId: batchId,
            orderId: orderId,
            reason: reason,
          );
      showSuccessSnackBarOn(messenger, 'Insertion declined.');
      if (mounted) await _refresh();
    } catch (error) {
      showErrorSnackBarOn(messenger, describeError(ref, error));
    } finally {
      if (mounted) {
        setState(() => _isHandlingInsertion = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(sessionProvider);
    final now = philippineNow();

    return FutureBuilder<List<RouteStop>>(
      future: _routeStopsFuture,
      builder: (context, snapshot) {
        final stops = snapshot.data ?? const <RouteStop>[];
        final groupedBatches = <String, List<RouteStop>>{};
        for (final stop in stops) {
          groupedBatches.putIfAbsent(stop.batchId, () => []).add(stop);
        }
        final batchSnapshots = groupedBatches.entries
            .map(
              (entry) => _RiderBatchSnapshot.fromStops(entry.key, entry.value),
            )
            .toList(growable: false);
        final activeBatch = batchSnapshots
            .cast<_RiderBatchSnapshot?>()
            .firstWhere(
              (batch) => batch != null && batch.remainingStops > 0,
              orElse: () => null,
            );
        final completedStops = activeBatch?.completedStops ?? 0;
        final remainingStops = activeBatch?.remainingStops ?? 0;
        final offlineSyncedAt = ref
            .read(backendRepositoryProvider)
            .offlineDataTimestamp('rider.route.today');

        return Column(
          children: [
            // Every role's Home tab wears the same bar (F7): the wordmark on
            // the left, the bell on the right. The rider's own name moved
            // into the greeting line below, where the admin and member homes
            // already carry it.
            GreetingHeader(
              eyebrow: 'Renier Express',
              name: user?.fullName ?? 'Rider',
              avatar: HomeProfileAvatar(name: user?.fullName ?? 'Rider'),
              greeting:
                  '${philippineGreeting()}, ${(user?.fullName ?? 'Rider').split(' ').first}',
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Today: ${formatPhilippineCalendarDate(now, 'EEEE, MMMM d, yyyy')}',
                  ),
                  Text('${formatPhilippineCalendarDate(now, 'h:mm a')} PHT'),
                ],
              ),
              trailing: NotificationBellButton(
                onPressed: _openNotifications,
                hasUnread: ref.watch(unreadNotificationsProvider),
              ),
            ),
            const SimulatedClockBanner(),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _refresh,
                child: ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    if (offlineSyncedAt != null)
                      OfflineDataBanner(syncedAt: offlineSyncedAt),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (snapshot.connectionState ==
                              ConnectionState.waiting)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 32),
                              child: Center(child: CircularProgressIndicator()),
                            )
                          else if (snapshot.hasError)
                            TestKeys.semantics(
                              TestKeys.riderHomeError,
                              EmptyStateCard(
                                key: TestKeys.riderHomeError,
                                icon: Icons.error_outline_rounded,
                                title: 'Failed to load route',
                                message: describeError(ref, snapshot.error),
                              ),
                            )
                          else ...[
                            if (activeBatch != null)
                              TestKeys.semantics(
                                TestKeys.riderHomeActiveBatchOpen,
                                InkWell(
                                  key: TestKeys.riderHomeActiveBatchOpen,
                                  borderRadius: const BorderRadius.all(
                                    AppRadii.md,
                                  ),
                                  onTap: () => _openBatch(activeBatch.batchId),
                                  child: Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(18),
                                    decoration: const BoxDecoration(
                                      color: AppColors.ink,
                                      borderRadius: BorderRadius.all(
                                        AppRadii.md,
                                      ),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'Active Batch',
                                          style: TextStyle(
                                            color: Colors.white70,
                                            fontSize: 13,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          activeBatch.displayCode,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 22,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          '${activeBatch.completedStops} of ${activeBatch.totalStops} completed',
                                          style: const TextStyle(
                                            color: Colors.white,
                                          ),
                                        ),
                                        const SizedBox(height: 10),
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            999,
                                          ),
                                          child: LinearProgressIndicator(
                                            minHeight: 6,
                                            value:
                                                activeBatch.progress.fraction,
                                            backgroundColor: Colors.white24,
                                            valueColor:
                                                const AlwaysStoppedAnimation<
                                                  Color
                                                >(AppColors.primary),
                                          ),
                                        ),
                                        const SizedBox(height: 12),
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 8,
                                          children: [
                                            _TinyPill(
                                              label:
                                                  '${activeBatch.deliveryStops} deliveries',
                                              background: Colors.white24,
                                              foreground: Colors.white,
                                            ),
                                            _TinyPill(
                                              label:
                                                  '${activeBatch.pickupStops} pickups',
                                              background: Colors.white24,
                                              foreground: Colors.white,
                                            ),
                                            _TinyPill(
                                              label: activeBatch.hubLabel,
                                              background: Colors.white24,
                                              foreground: Colors.white,
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          activeBatch.metaLine,
                                          style: const TextStyle(
                                            color: Colors.white70,
                                          ),
                                        ),
                                        const SizedBox(height: 14),
                                        Row(
                                          children: [
                                            Text(
                                              '$remainingStops',
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 28,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            const Expanded(
                                              child: Text(
                                                'stops remaining',
                                                style: TextStyle(
                                                  color: Colors.white,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        // Its own full-width row: beside the
                                        // count it squeezed "stops remaining"
                                        // into a mid-word break at large text.
                                        const SizedBox(height: 12),
                                        SizedBox(
                                          width: double.infinity,
                                          child: TestKeys.semantics(
                                            TestKeys.riderContinueDelivery,
                                            ElevatedButton(
                                              key: TestKeys
                                                  .riderContinueDelivery,
                                              style: ElevatedButton.styleFrom(
                                                backgroundColor:
                                                    AppColors.primary,
                                                foregroundColor: Colors.white,
                                                minimumSize:
                                                    const Size.fromHeight(46),
                                              ),
                                              onPressed: () =>
                                                  _continueDelivery(
                                                    activeBatch.stops,
                                                  ),
                                              child: Text(
                                                _currentStopLabel(
                                                  activeBatch.stops,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              )
                            else
                              TestKeys.semantics(
                                TestKeys.riderHomeNoActiveBatch,
                                const EmptyStateCard(
                                  key: TestKeys.riderHomeNoActiveBatch,
                                  icon: Icons.route_rounded,
                                  title: 'No active batch',
                                  message:
                                      'Assigned route batches will appear here once optimized.',
                                ),
                              ),
                            const SizedBox(height: 16),
                            FutureBuilder<List<NotificationItem>>(
                              future: _notificationsFuture,
                              builder: (context, notificationSnapshot) {
                                final alert = _activeInsertionAlert(
                                  notificationSnapshot.data ?? const [],
                                );
                                if (alert == null) {
                                  return const SizedBox.shrink();
                                }

                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 16),
                                  child: _IntradayAlertBanner(
                                    alert: alert,
                                    isBusy: _isHandlingInsertion,
                                    onAccept: () => _acceptInsertion(
                                      batchId: alert.batchId,
                                      orderId: alert.orderId,
                                    ),
                                    onDecline: () => _declineInsertion(
                                      batchId: alert.batchId,
                                      orderId: alert.orderId,
                                    ),
                                  ),
                                );
                              },
                            ),
                            Text(
                              'Assigned Batches (${batchSnapshots.length})',
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                            const SizedBox(height: 12),
                            if (batchSnapshots.isEmpty)
                              TestKeys.semantics(
                                TestKeys.riderHomeNoBatches,
                                const EmptyStateCard(
                                  key: TestKeys.riderHomeNoBatches,
                                  icon: Icons.route_rounded,
                                  title: 'No active batches',
                                  message:
                                      'Assigned route batches will appear here once optimized.',
                                ),
                              )
                            else
                              ...batchSnapshots.asMap().entries.map((entry) {
                                final batch = entry.value;
                                final accent = entry.key.isEven
                                    ? AppColors.accent
                                    : AppColors.amber;
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: TestKeys.semantics(
                                    TestKeys.riderBatchCard(batch.displayCode),
                                    _AssignedBatchCard(
                                      key: TestKeys.riderBatchCard(
                                        batch.displayCode,
                                      ),
                                      batchId: batch.displayCode,
                                      deliveries: batch.deliveryStops,
                                      pickups: batch.pickupStops,
                                      routeMeta: batch.metaLine,
                                      pickupWindow: batch.dateLine,
                                      status: batch.isBatchCompleted
                                          ? 'Completed'
                                          : 'Ready',
                                      // The pill used to take `accent`, which
                                      // alternates by row position, so whether a
                                      // batch read as done depended on where it
                                      // sat in the list.
                                      statusStyle: statusStyleFor(
                                        batch.isBatchCompleted
                                            ? 'completed'
                                            : 'active',
                                      ),
                                      hub: batch.hubLabel,
                                      accent: accent,
                                      onTap: () => _openBatch(batch.batchId),
                                    ),
                                  ),
                                );
                              }),
                            const SizedBox(height: 16),
                            FutureBuilder<RiderEarningsSummary>(
                              future: _earningsFuture,
                              builder: (context, earningsSnapshot) {
                                final earnings = earningsSnapshot.data;
                                final isLoading =
                                    earningsSnapshot.connectionState ==
                                    ConnectionState.waiting;
                                return _EarningsCard(
                                  completedToday:
                                      earnings?.todayCompleted ??
                                      completedStops,
                                  earningsTodayPhp:
                                      earnings?.todayEarningsPhp ??
                                      completedStops * 50,
                                  isLoading: isLoading,
                                  hasError: earningsSnapshot.hasError,
                                  onTap: _openEarnings,
                                );
                              },
                            ),
                          ],
                        ],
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

  _IntradayAlert? _activeInsertionAlert(List<NotificationItem> notifications) {
    for (final notification in notifications) {
      final data = notification.data;
      if (notification.isRead ||
          data == null ||
          data['type'] != 'intraday_insertion') {
        continue;
      }

      final orderId = data['orderId'] as String?;
      final batchId = data['batchId'] as String?;
      if (orderId == null ||
          orderId.isEmpty ||
          batchId == null ||
          batchId.isEmpty) {
        continue;
      }

      final expiresAt = DateTime.tryParse(data['expiresAt'] as String? ?? '');
      if (expiresAt != null && !expiresAt.isAfter(SimulatedClock.now())) {
        continue;
      }

      return _IntradayAlert(
        orderId: orderId,
        batchId: batchId,
        pickupAddress: data['pickupAddress'] as String? ?? 'New pickup',
        distanceKm: (data['distanceKm'] as num?)?.toDouble(),
        expiresAt: expiresAt,
      );
    }
    return null;
  }

  void _setUnreadFlag(bool hasUnread) {
    ref.read(unreadNotificationsProvider.notifier).state = hasUnread;
  }
}

class _IntradayAlert {
  const _IntradayAlert({
    required this.orderId,
    required this.batchId,
    required this.pickupAddress,
    this.distanceKm,
    this.expiresAt,
  });

  final String orderId;
  final String batchId;
  final String pickupAddress;
  final double? distanceKm;
  final DateTime? expiresAt;
}

class _IntradayAlertBanner extends StatelessWidget {
  const _IntradayAlertBanner({
    required this.alert,
    required this.isBusy,
    required this.onAccept,
    required this.onDecline,
  });

  final _IntradayAlert alert;
  final bool isBusy;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) {
    final remaining = alert.expiresAt?.difference(SimulatedClock.now());
    final countdown = remaining == null
        ? 'Respond soon'
        : '${remaining.inMinutes.clamp(0, 99).toString().padLeft(2, '0')}:${(remaining.inSeconds % 60).clamp(0, 59).toString().padLeft(2, '0')} left';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.amberTint,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.amber),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.flash_on_rounded, color: AppColors.amber),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Same-day pickup request',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              InfoPill(
                label: countdown,
                backgroundColor: Colors.white,
                foregroundColor: AppStatusColors.warning,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            alert.distanceKm == null
                ? alert.pickupAddress
                : '${alert.pickupAddress} - ${alert.distanceKm!.toStringAsFixed(1)} km away',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TestKeys.semantics(
                  TestKeys.riderHomeDecline,
                  OutlinedButton(
                    key: TestKeys.riderHomeDecline,
                    onPressed: isBusy ? null : onDecline,
                    child: const Text('Decline'),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TestKeys.semantics(
                  TestKeys.riderHomeAccept,
                  ElevatedButton(
                    key: TestKeys.riderHomeAccept,
                    onPressed: isBusy ? null : onAccept,
                    child: Text(isBusy ? 'Working...' : 'Accept'),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EarningsCard extends StatelessWidget {
  const _EarningsCard({
    required this.completedToday,
    required this.earningsTodayPhp,
    required this.isLoading,
    required this.hasError,
    required this.onTap,
  });

  final int completedToday;
  final int earningsTodayPhp;
  final bool isLoading;
  final bool hasError;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final amount = NumberFormat.currency(
      locale: 'en_PH',
      symbol: 'PHP ',
      decimalDigits: 0,
    ).format(earningsTodayPhp);

    return TestKeys.semantics(
      TestKeys.riderHomeEarningsCard,
      InkWell(
        key: TestKeys.riderHomeEarningsCard,
        borderRadius: const BorderRadius.all(AppRadii.md),
        onTap: onTap,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: const BorderRadius.all(AppRadii.md),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              isLoading
                  ? Container(
                      width: 40,
                      height: 40,
                      padding: const EdgeInsets.all(11),
                      decoration: BoxDecoration(
                        color: AppColors.accentTint,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.accent,
                      ),
                    )
                  : const IconTile(
                      icon: Icons.payments_rounded,
                      color: AppColors.accent,
                      background: AppColors.accentTint,
                    ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hasError ? 'Earnings unavailable' : '$amount today',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$completedToday deliveries completed today',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.textTertiary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AssignedBatchCard extends StatelessWidget {
  const _AssignedBatchCard({
    super.key,
    required this.batchId,
    required this.deliveries,
    required this.pickups,
    required this.routeMeta,
    required this.pickupWindow,
    required this.status,
    required this.statusStyle,
    required this.hub,
    required this.accent,
    required this.onTap,
  });

  final String batchId;
  final int deliveries;
  final int pickups;
  final String routeMeta;
  final String pickupWindow;
  final String status;
  final StatusStyle statusStyle;
  final String hub;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: const BorderRadius.all(AppRadii.md),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: onTap,
              borderRadius: const BorderRadius.all(AppRadii.md),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            batchId,
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                        _TinyPill(
                          label: status,
                          background: statusStyle.background,
                          foreground: statusStyle.foreground,
                          icon: statusStyle.icon,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Text(
                          '$deliveries',
                          style: Theme.of(context).textTheme.headlineSmall
                              ?.copyWith(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'deliveries',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: AppColors.textSecondary),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Text(
                          '$pickups',
                          style: Theme.of(context).textTheme.headlineSmall
                              ?.copyWith(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'pickups',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: AppColors.textSecondary),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      routeMeta,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    Text(
                      pickupWindow,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        _TinyPill(
                          label: hub,
                          background: accent == AppColors.accent
                              ? AppColors.accentTint
                              : AppColors.primaryTint,
                          foreground: accent,
                        ),
                        const Spacer(),
                        TestKeys.semantics(
                          TestKeys.riderHomeViewBatch(batchId),
                          OutlinedButton(
                            key: TestKeys.riderHomeViewBatch(batchId),
                            onPressed: onTap,
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(96, 30),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                            ),
                            child: const Text('View Batch'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TinyPill extends StatelessWidget {
  const _TinyPill({
    required this.label,
    required this.background,
    required this.foreground,
    this.icon,
  });

  final String label;
  final Color background;
  final Color foreground;

  /// Set on status pills so the state is not carried by colour alone.
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: const BorderRadius.all(AppRadii.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: foreground),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: foreground,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _RiderBatchSnapshot {
  const _RiderBatchSnapshot({
    required this.batchId,
    required this.displayCode,
    required this.stops,
    required this.progress,
    required this.pickupStops,
    required this.deliveryStops,
    required this.hubLabel,
    required this.metaLine,
    required this.dateLine,
  });

  factory _RiderBatchSnapshot.fromStops(String batchId, List<RouteStop> stops) {
    final sortedStops = [...stops]
      ..sort((a, b) => a.sequence.compareTo(b.sequence));
    final first = sortedStops.first;
    final pickupStops = sortedStops
        .where((stop) => stop.type == 'PICKUP')
        .length;
    final deliveryStops = sortedStops
        .where((stop) => stop.type == 'DELIVERY')
        .length;
    final distance = first.batchDistanceKm;
    final duration = first.batchDurationHours;
    final metrics = <String>[];
    if (distance != null && distance > 0) {
      metrics.add('${distance.toStringAsFixed(1)} km');
    }
    if (duration != null && duration > 0) {
      metrics.add('~${duration.toStringAsFixed(1)} hrs');
    }
    final metaLine = metrics.isEmpty
        ? 'Tap to view batch details'
        : metrics.join(' | ');
    final dateLine = first.batchDate == null || first.batchDate!.isEmpty
        ? 'Scheduled for today'
        : 'Scheduled: ${formatPhilippineRaw(first.batchDate, 'MMM d, yyyy')}';

    return _RiderBatchSnapshot(
      batchId: batchId,
      displayCode: first.batchCode ?? 'Batch',
      stops: sortedStops,
      // Same helper the route screen's summary card counts with, so the two
      // screens cannot report different progress for one batch.
      progress: RouteProgress.fromStops(sortedStops),
      pickupStops: pickupStops,
      deliveryStops: deliveryStops,
      hubLabel: formatStatusLabel(first.hub ?? 'bulacan'),
      metaLine: metaLine,
      dateLine: dateLine,
    );
  }

  final String batchId;
  final String displayCode;
  final List<RouteStop> stops;
  final RouteProgress progress;
  final int pickupStops;
  final int deliveryStops;
  final String hubLabel;
  final String metaLine;
  final String dateLine;

  int get completedStops => progress.completed;
  int get remainingStops => progress.remaining;
  int get totalStops => progress.total;

  /// Read from the stop rows, like the count beside it. Treating a pickup stop
  /// as done because its *order* had moved on made the assigned-batch card say
  /// "Completed" over an active-batch card that said "0 of 4 completed"; a
  /// pickup stop left open while the order advances is a backend defect to
  /// surface, not one for this card to absorb.
  bool get isBatchCompleted => progress.isComplete;
}
