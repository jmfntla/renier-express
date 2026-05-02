import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../config/design_tokens.dart';
import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../providers/realtime_providers.dart';
import '../../providers/session_provider.dart';
import '../../widgets/app_ui.dart';

class RiderHomeScreen extends ConsumerStatefulWidget {
  const RiderHomeScreen({super.key});

  @override
  ConsumerState<RiderHomeScreen> createState() => _RiderHomeScreenState();
}

class _RiderHomeScreenState extends ConsumerState<RiderHomeScreen> {
  late Future<List<RouteStop>> _routeStopsFuture;
  late Future<RiderEarningsSummary> _earningsFuture;
  late Future<List<NotificationItem>> _notificationsFuture;
  Timer? _countdownTimer;
  Timer? _refreshTimer;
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
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 60),
      (_) => _refresh(),
    );
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _refreshTimer?.cancel();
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
  }) {
    final session = ref.read(sessionProvider);
    final token = session?.accessToken;
    if (token == null || token.isEmpty) {
      return Future.value(const []);
    }

    return ref
        .read(backendRepositoryProvider)
        .notifications(token, forceRefresh: forceRefresh);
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

    return ref
        .read(backendRepositoryProvider)
        .riderEarnings(token, forceRefresh: forceRefresh);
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
    await Future.wait([routeFuture, earningsFuture, notificationsFuture]);
  }

  Future<void> _preloadRiderPages() async {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return;
    }
    await ref.read(backendRepositoryProvider).preloadRiderPrimaryData(token);
  }

  void _openNotifications() {
    context.push('/rider/notifications');
  }

  Future<void> _openRoute() async {
    await context.push('/rider/route');
    if (mounted) {
      await _refresh();
    }
  }

  void _openEarnings() {
    context.push('/rider/history');
  }

  void _continueDelivery(List<RouteStop> stops) {
    final sortedStops = [...stops]
      ..sort((a, b) => a.sequence.compareTo(b.sequence));
    final outForDeliveryStop = sortedStops.where((stop) {
      return !stop.isCompleted &&
          stop.type == 'DELIVERY' &&
          stop.orderStatus == 'out_for_delivery';
    }).firstOrNull;

    if (outForDeliveryStop != null) {
      context
          .push(
            '/rider/pod/${outForDeliveryStop.orderId}/${outForDeliveryStop.stopId}',
            extra: outForDeliveryStop,
          )
          .then((_) {
            if (mounted) {
              _refresh();
            }
          });
      return;
    }

    final nextStop = sortedStops.where((stop) {
      return !stop.isCompleted &&
          stop.orderStatus != 'delivered' &&
          stop.orderStatus != 'failed_attempt';
    }).firstOrNull;

    if (nextStop != null) {
      context
          .push(
            '/rider/execute/${nextStop.orderId}/${nextStop.stopId}',
            extra: nextStop,
          )
          .then((_) {
            if (mounted) {
              _refresh();
            }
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
      messenger.showSnackBar(
        const SnackBar(content: Text('Insertion accepted and route updated.')),
      );
      await _refresh();
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
        ),
      );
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
      messenger.showSnackBar(
        const SnackBar(content: Text('Insertion declined.')),
      );
      await _refresh();
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isHandlingInsertion = false);
      }
    }
  }

  Future<void> _logout() async {
    final confirmed = await showAppConfirmationDialog(
      context: context,
      title: 'Sign out',
      message: 'Do you want to sign out of the rider app?',
      confirmLabel: 'Sign Out',
      destructive: true,
    );

    if (confirmed && mounted) {
      ref.read(sessionProvider.notifier).logout();
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<void>>(batchesChangesProvider, (_, next) {
      if (mounted) {
        unawaited(_refresh());
      }
    });
    ref.listen<AsyncValue<void>>(ordersChangesProvider, (_, next) {
      if (mounted) {
        unawaited(_refresh());
      }
    });
    ref.listen<AsyncValue<void>>(notificationsChangesProvider, (_, next) {
      if (mounted) {
        unawaited(_refresh());
      }
    });
    ref.listen<AsyncValue<void>>(stopsChangesProvider, (_, next) {
      if (mounted) {
        unawaited(_refresh());
      }
    });

    final user = ref.watch(sessionProvider);
    final now = DateTime.now();

    return AppShell(
      bottomNavigationBar: AppNavBar(
        currentIndex: 0,
        items: const [
          AppNavItem(icon: Icons.grid_view_rounded, label: 'Batches'),
          AppNavItem(icon: Icons.history_rounded, label: 'History'),
          AppNavItem(icon: Icons.notifications_none_rounded, label: 'Alerts'),
          AppNavItem(icon: Icons.person_outline_rounded, label: 'Profile'),
        ],
        onTap: (index) {
          if (index == 1) {
            _openEarnings();
          } else if (index == 2) {
            _openNotifications();
          } else if (index == 3) {
            _logout();
          }
        },
      ),
      child: FutureBuilder<List<RouteStop>>(
        future: _routeStopsFuture,
        builder: (context, snapshot) {
          final stops = snapshot.data ?? const <RouteStop>[];
          final completedStops = stops.where((stop) => stop.isCompleted).length;
          final remainingStops = stops.length - completedStops;
          final activeBatchId = stops.isNotEmpty
              ? stops.first.batchId
              : 'No batch';
          final groupedBatches = <String, List<RouteStop>>{};
          for (final stop in stops) {
            groupedBatches.putIfAbsent(stop.batchId, () => []).add(stop);
          }

          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                Container(
                  height: 56,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  decoration: const BoxDecoration(
                    color: AppColors.surface,
                    border: Border(bottom: BorderSide(color: AppColors.border)),
                  ),
                  child: Row(
                    children: [
                      const SizedBox(width: 24),
                      Expanded(
                        child: Text(
                          user?.fullName ?? 'Rider User',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      NotificationBellButton(onPressed: _openNotifications),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Today: ${DateFormat('EEEE, MMMM d, yyyy').format(now)}',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        DateFormat('h:mm a').format(now),
                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 18),
                      if (snapshot.connectionState == ConnectionState.waiting)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 32),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      else if (snapshot.hasError)
                        EmptyStateCard(
                          icon: Icons.error_outline_rounded,
                          title: 'Failed to load route',
                          message: '${snapshot.error}',
                        )
                      else ...[
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AppColors.primary,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Active Batch',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                activeBatchId,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '$completedStops of ${stops.length} completed',
                                style: const TextStyle(color: Colors.white),
                              ),
                              const SizedBox(height: 10),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(999),
                                child: LinearProgressIndicator(
                                  minHeight: 6,
                                  value: stops.isEmpty
                                      ? 0
                                      : completedStops / stops.length,
                                  backgroundColor: Colors.white38,
                                  valueColor:
                                      const AlwaysStoppedAnimation<Color>(
                                        Color(0xFFFFD4D8),
                                      ),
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
                                      style: TextStyle(color: Colors.white),
                                    ),
                                  ),
                                  TestKeys.semantics(
                                    TestKeys.riderContinueDelivery,
                                    ElevatedButton(
                                      key: TestKeys.riderContinueDelivery,
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: Colors.white,
                                        foregroundColor: AppColors.primary,
                                        minimumSize: const Size(140, 36),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 0,
                                        ),
                                      ),
                                      onPressed: stops.isEmpty
                                          ? null
                                          : () => _continueDelivery(stops),
                                      child: const Text('Continue Delivery'),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        FutureBuilder<List<NotificationItem>>(
                          future: _notificationsFuture,
                          builder: (context, notificationSnapshot) {
                            final alert = _activeInsertionAlert(
                              notificationSnapshot.data ?? const [],
                            );
                            if (alert == null || activeBatchId == 'No batch') {
                              return const SizedBox.shrink();
                            }

                            return Padding(
                              padding: const EdgeInsets.only(bottom: 16),
                              child: _IntradayAlertBanner(
                                alert: alert,
                                isBusy: _isHandlingInsertion,
                                onAccept: () => _acceptInsertion(
                                  batchId: activeBatchId,
                                  orderId: alert.orderId,
                                ),
                                onDecline: () => _declineInsertion(
                                  batchId: activeBatchId,
                                  orderId: alert.orderId,
                                ),
                              ),
                            );
                          },
                        ),
                        Text(
                          'Assigned Batches (${groupedBatches.length})',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 12),
                        if (groupedBatches.isEmpty)
                          const EmptyStateCard(
                            icon: Icons.route_rounded,
                            title: 'No active batches',
                            message:
                                'Assigned route batches will appear here once optimized.',
                          )
                        else
                          ...groupedBatches.entries.toList().asMap().entries.map((
                            entry,
                          ) {
                            final batchId = entry.value.key;
                            final batchStops = entry.value.value;
                            final completed = batchStops
                                .where((stop) => stop.isCompleted)
                                .length;
                            final accent = entry.key.isEven
                                ? AppColors.teal
                                : AppColors.amber;
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: _AssignedBatchCard(
                                batchId: batchId,
                                deliveries: batchStops.length,
                                routeMeta:
                                    '$completed/${batchStops.length} completed',
                                pickupWindow:
                                    'Scheduled: ${batchStops.first.scheduledDate}',
                                status: completed == batchStops.length
                                    ? 'Completed'
                                    : 'Ready',
                                hub: batchStops.first.type,
                                accent: accent,
                                onTap: _openRoute,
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
                                  earnings?.todayCompleted ?? completedStops,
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
          );
        },
      ),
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
      if (orderId == null || orderId.isEmpty) {
        continue;
      }

      final expiresAt = DateTime.tryParse(data['expiresAt'] as String? ?? '');
      if (expiresAt != null && !expiresAt.isAfter(DateTime.now())) {
        continue;
      }

      return _IntradayAlert(
        orderId: orderId,
        pickupAddress: data['pickupAddress'] as String? ?? 'New pickup',
        distanceKm: (data['distanceKm'] as num?)?.toDouble(),
        expiresAt: expiresAt,
      );
    }
    return null;
  }
}

class _IntradayAlert {
  const _IntradayAlert({
    required this.orderId,
    required this.pickupAddress,
    this.distanceKm,
    this.expiresAt,
  });

  final String orderId;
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
    final remaining = alert.expiresAt?.difference(DateTime.now());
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
                foregroundColor: AppColors.amber,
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
                child: OutlinedButton(
                  onPressed: isBusy ? null : onDecline,
                  child: const Text('Decline'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton(
                  onPressed: isBusy ? null : onAccept,
                  child: Text(isBusy ? 'Working...' : 'Accept'),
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

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
        decoration: BoxDecoration(
          color: AppColors.tealTint,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: const BoxDecoration(
                color: AppColors.teal,
                shape: BoxShape.circle,
              ),
              child: isLoading
                  ? const Padding(
                      padding: EdgeInsets.all(10),
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.payments_rounded, color: Colors.white),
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
            const Icon(Icons.chevron_right_rounded, color: AppColors.teal),
          ],
        ),
      ),
    );
  }
}

class _AssignedBatchCard extends StatelessWidget {
  const _AssignedBatchCard({
    required this.batchId,
    required this.deliveries,
    required this.routeMeta,
    required this.pickupWindow,
    required this.status,
    required this.hub,
    required this.accent,
    required this.onTap,
  });

  final String batchId;
  final int deliveries;
  final String routeMeta;
  final String pickupWindow;
  final String status;
  final String hub;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
        boxShadow: const [
          BoxShadow(
            color: AppColors.shadow,
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 114,
            decoration: BoxDecoration(
              color: accent,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          batchId,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      _TinyPill(
                        label: status,
                        background: accent == AppColors.teal
                            ? AppColors.tealTint
                            : AppColors.amberTint,
                        foreground: accent,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Text(
                        '$deliveries',
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(color: AppColors.primary),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'stops',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: AppColors.textSecondary,
                        ),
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
                        background: accent == AppColors.teal
                            ? AppColors.tealTint
                            : AppColors.primaryTint,
                        foreground: accent,
                      ),
                      const Spacer(),
                      OutlinedButton(
                        onPressed: onTap,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(96, 30),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                        ),
                        child: const Text('View Route'),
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
  }
}

class _TinyPill extends StatelessWidget {
  const _TinyPill({
    required this.label,
    required this.background,
    required this.foreground,
  });

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: foreground,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
