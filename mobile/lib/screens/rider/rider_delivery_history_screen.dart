import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../config/design_tokens.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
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
  String _dateFilter = 'all';
  String _statusFilter = 'all';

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

  List<RiderDeliveryItem> _applyFilters(List<RiderDeliveryItem> deliveries) {
    return deliveries.where((d) {
      if (_statusFilter == 'delivered' && d.status != 'delivered') {
        return false;
      }
      if (_statusFilter == 'failed' &&
          d.status != 'failed_attempt' &&
          d.status != 'returned_to_sender') {
        return false;
      }
      if (_dateFilter != 'all') {
        final completedDate = DateTime.tryParse(d.completedAt ?? '');
        if (completedDate == null) {
          return false;
        }
        final today = DateUtils.dateOnly(DateTime.now());
        if (_dateFilter == 'today' &&
            !DateUtils.isSameDay(completedDate, today)) {
          return false;
        }
        if (_dateFilter == 'this_week' &&
            completedDate.isBefore(
              today.subtract(Duration(days: today.weekday - 1)),
            )) {
          return false;
        }
        if (_dateFilter == 'this_month' &&
            (completedDate.month != today.month ||
                completedDate.year != today.year)) {
          return false;
        }
      }
      return true;
    }).toList();
  }

  void _cycleDateFilter() {
    setState(() {
      _dateFilter = switch (_dateFilter) {
        'all' => 'today',
        'today' => 'this_week',
        'this_week' => 'this_month',
        _ => 'all',
      };
    });
  }

  void _cycleStatusFilter() {
    setState(() {
      _statusFilter = switch (_statusFilter) {
        'all' => 'delivered',
        'delivered' => 'failed',
        _ => 'all',
      };
    });
  }

  String _dateFilterLabel() {
    return switch (_dateFilter) {
      'today' => 'Today',
      'this_week' => 'This Week',
      'this_month' => 'This Month',
      _ => 'All Dates',
    };
  }

  String _statusFilterLabel() {
    return switch (_statusFilter) {
      'delivered' => 'Delivered',
      'failed' => 'Failed',
      _ => 'All Status',
    };
  }

  @override
  Widget build(BuildContext context) {
    return AppShell(
      bottomNavigationBar: AppNavBar(
        currentIndex: 1,
        items: const [
          AppNavItem(icon: Icons.grid_view_rounded, label: 'Batches'),
          AppNavItem(icon: Icons.history_rounded, label: 'History'),
          AppNavItem(icon: Icons.notifications_none_rounded, label: 'Alerts'),
          AppNavItem(icon: Icons.person_outline_rounded, label: 'Profile'),
        ],
        onTap: (index) {
          if (index == 0) {
            context.go('/rider');
          } else if (index == 2) {
            context.push('/rider/notifications');
          } else if (index == 3) {
            _logout();
          }
        },
      ),
      child: FutureBuilder<RiderDeliveryHistory>(
        future: _historyFuture,
        builder: (context, snapshot) {
          final history = snapshot.data;
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                const CenteredTitleBar(title: 'Delivery History'),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                  child: snapshot.connectionState == ConnectionState.waiting
                      ? const Padding(
                          padding: EdgeInsets.symmetric(vertical: 48),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      : snapshot.hasError
                      ? EmptyStateCard(
                          icon: Icons.error_outline_rounded,
                          title: 'Unable to load history',
                          message: '${snapshot.error}',
                        )
                      : history == null
                      ? const EmptyStateCard(
                          icon: Icons.history_rounded,
                          title: 'No deliveries yet',
                          message: 'Completed deliveries will appear here.',
                        )
                      : Builder(
                          builder: (_) {
                            final filtered = _applyFilters(history.deliveries);
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _HistoryStats(history: history),
                                const SizedBox(height: 16),
                                Row(
                                  children: [
                                    _FilterChip(
                                      label: _dateFilterLabel(),
                                      onPressed: _cycleDateFilter,
                                    ),
                                    const SizedBox(width: 10),
                                    _FilterChip(
                                      label: _statusFilterLabel(),
                                      onPressed: _cycleStatusFilter,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 18),
                                Text(
                                  'Deliveries (${filtered.length})',
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                                const SizedBox(height: 12),
                                if (filtered.isEmpty)
                                  const EmptyStateCard(
                                    icon: Icons.local_shipping_outlined,
                                    title: 'No matching deliveries',
                                    message: 'Try changing the filters above.',
                                  )
                                else
                                  ...filtered.map(
                                    (delivery) => Padding(
                                      padding: const EdgeInsets.only(
                                        bottom: 12,
                                      ),
                                      child: _RiderDeliveryCard(
                                        delivery: delivery,
                                        onTap: () =>
                                            _openDetail(delivery.orderId),
                                      ),
                                    ),
                                  ),
                              ],
                            );
                          },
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

class _HistoryStats extends StatelessWidget {
  const _HistoryStats({required this.history});

  final RiderDeliveryHistory history;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      padding: const EdgeInsets.symmetric(vertical: 18),
      child: Row(
        children: [
          _StatNumber(label: 'Total', value: history.total.toString()),
          Container(width: 1, height: 42, color: AppColors.border),
          _StatNumber(
            label: 'Completed',
            value: history.completed.toString(),
            color: AppColors.teal,
          ),
          Container(width: 1, height: 42, color: AppColors.border),
          _StatNumber(
            label: 'Failed',
            value: history.failed.toString(),
            color: AppColors.primary,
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
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
      label: Text(label),
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        minimumSize: const Size(0, 36),
      ),
    );
  }
}

class _RiderDeliveryCard extends StatelessWidget {
  const _RiderDeliveryCard({required this.delivery, required this.onTap});

  final RiderDeliveryItem delivery;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final completedAt = _formatTimestamp(delivery.completedAt);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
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
              width: 7,
              height: 104,
              decoration: BoxDecoration(
                color: _isFailed(delivery.status)
                    ? AppColors.primary
                    : AppColors.teal,
                borderRadius: const BorderRadius.horizontal(
                  left: Radius.circular(16),
                ),
              ),
            ),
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
                          Text(
                            _routeLabel(delivery),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            delivery.recipientName,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            completedAt,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: AppColors.teal),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    InfoPill(
                      label: _isFailed(delivery.status)
                          ? 'Failed'
                          : 'Delivered',
                      backgroundColor: _isFailed(delivery.status)
                          ? AppColors.primaryTint
                          : AppColors.tealTint,
                      foregroundColor: _isFailed(delivery.status)
                          ? AppColors.primary
                          : AppColors.teal,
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

  String _routeLabel(RiderDeliveryItem delivery) {
    final pickup = delivery.pickupAddress.split(',').first.trim();
    final dropoff = delivery.dropoffAddress.split(',').first.trim();
    if (pickup.isEmpty) {
      return dropoff;
    }
    if (dropoff.isEmpty) {
      return pickup;
    }
    return '$pickup -> $dropoff';
  }

  String _formatTimestamp(String? raw) {
    final parsed = DateTime.tryParse(raw ?? '');
    if (parsed == null) {
      return 'Delivered';
    }
    return 'Delivered at ${DateFormat('h:mm a').format(parsed.toLocal())}';
  }

  bool _isFailed(String status) {
    return status == 'failed_attempt' || status == 'returned_to_sender';
  }
}
