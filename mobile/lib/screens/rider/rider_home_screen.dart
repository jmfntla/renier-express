import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../config/design_tokens.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../widgets/app_ui.dart';

class RiderHomeScreen extends ConsumerStatefulWidget {
  const RiderHomeScreen({super.key});

  @override
  ConsumerState<RiderHomeScreen> createState() => _RiderHomeScreenState();
}

class _RiderHomeScreenState extends ConsumerState<RiderHomeScreen> {
  late Future<List<RouteStop>> _routeStopsFuture;

  @override
  void initState() {
    super.initState();
    _routeStopsFuture = _loadRouteStops();
  }

  Future<List<RouteStop>> _loadRouteStops() {
    final session = ref.read(sessionProvider);
    final token = session?.accessToken;
    if (token == null || token.isEmpty) {
      return Future.value(const []);
    }

    return ref.read(backendRepositoryProvider).riderTodayRoute(token);
  }

  Future<void> _refresh() async {
    final future = _loadRouteStops();
    setState(() => _routeStopsFuture = future);
    await future;
  }

  void _openNotifications() {
    context.push('/rider/notifications');
  }

  void _openRoute() {
    context.push('/rider/route');
  }

  Future<void> _logout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign out'),
        content: const Text('Do you want to sign out of the rider app?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      ref.read(sessionProvider.notifier).logout();
    }
  }

  @override
  Widget build(BuildContext context) {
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
          if (index == 2) {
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
          final activeBatchId = stops.isNotEmpty ? stops.first.batchId : 'No batch';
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
                      NotificationBellButton(
                        onPressed: _openNotifications,
                      ),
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
                                  ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.white,
                                      foregroundColor: AppColors.primary,
                                      minimumSize: const Size(140, 36),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 0,
                                      ),
                                    ),
                                    onPressed: _openRoute,
                                    child: const Text('Continue Delivery'),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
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
                          ...groupedBatches.entries.toList().asMap().entries.map((entry) {
                            final batchId = entry.value.key;
                            final batchStops = entry.value.value;
                            final completed =
                                batchStops.where((stop) => stop.isCompleted).length;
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
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 18,
                          ),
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
                                child: const Icon(
                                  Icons.check_rounded,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(width: 14),
                              Text(
                                '$completedStops deliveries completed today',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ],
                          ),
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
                        style: Theme.of(context)
                            .textTheme
                            .headlineSmall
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
