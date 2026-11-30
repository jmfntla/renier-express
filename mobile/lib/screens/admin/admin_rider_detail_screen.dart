import '../../config/test_keys.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/design_tokens.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../utils/error_messages.dart';
import '../../widgets/app_ui.dart';
import '../../utils/formatters.dart';
import '../../widgets/info_widgets.dart';

class AdminRiderDetailScreen extends ConsumerStatefulWidget {
  const AdminRiderDetailScreen({
    super.key,
    required this.riderId,
    this.from,
    this.to,
    this.riderName,
  });

  final String riderId;
  final String? from;
  final String? to;
  final String? riderName;

  @override
  ConsumerState<AdminRiderDetailScreen> createState() =>
      _AdminRiderDetailScreenState();
}

class _AdminRiderDetailScreenState
    extends ConsumerState<AdminRiderDetailScreen> {
  late Future<RiderAnalyticsSummary> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<RiderAnalyticsSummary> _load() async {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return RiderAnalyticsSummary(
        riderProfileId: widget.riderId,
        riderName: widget.riderName ?? '',
        completedDeliveries: 0,
        failedAttempts: 0,
        completionRate: 0,
        batchesAssigned: 0,
        deliveriesByDate: const [],
      );
    }
    return ref
        .read(backendRepositoryProvider)
        .riderAnalytics(
          token,
          widget.riderId,
          from: widget.from,
          to: widget.to,
          forceRefresh: true,
        );
  }

  String _formatDate(String key) {
    try {
      final parts = key.split('-');
      final d = DateTime(
        int.parse(parts[0]),
        int.parse(parts[1]),
        int.parse(parts[2]),
      );
      const months = [
        '',
        'Jan',
        'Feb',
        'Mar',
        'Apr',
        'May',
        'Jun',
        'Jul',
        'Aug',
        'Sep',
        'Oct',
        'Nov',
        'Dec',
      ];
      return '${months[d.month]} ${d.day}';
    } catch (_) {
      return key;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text(widget.riderName ?? 'Rider Detail')),
      body: FutureBuilder<RiderAnalyticsSummary>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: TestKeys.semantics(
                  TestKeys.adminRiderDetailError,
                  EmptyStateCard(
                    key: TestKeys.adminRiderDetailError,
                    icon: Icons.error_outline_rounded,
                    title:
                        "We couldn't load rider data. Go back and open this screen again.",
                    message: describeError(ref, snapshot.error),
                  ),
                ),
              ),
            );
          }

          final data = snapshot.data!;
          return RefreshIndicator(
            onRefresh: () async {
              // Block body, not `=> _future = ...`: an arrow closure
              // returns the assignment's value, and setState rejects a
              // callback that returns a Future.
              setState(() {
                _future = _load();
              });
              await _future;
            },
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                20,
                0,
                20,
                32 + MediaQuery.paddingOf(context).bottom,
              ),
              children: [
                const SizedBox(height: 20),
                _buildHeader(data),
                const SizedBox(height: 20),
                _buildStatsRow(data),
                const SizedBox(height: 10),
                Text(
                  "Share of this rider's finished deliveries in this period that were delivered.",
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Bookings whose latest attempt failed.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Batches assigned are counted by batch date in this period.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 20),
                _buildDailyChart(data),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildHeader(RiderAnalyticsSummary data) {
    final rangeLabel = data.dateRangeFrom != null && data.dateRangeTo != null
        ? '${_formatDate(data.dateRangeFrom!)} - ${_formatDate(data.dateRangeTo!)}'
        : '';

    return SurfaceCard(
      child: Row(
        children: [
          CircleAvatar(
            radius: 26,
            backgroundColor: AppColors.primaryTint,
            foregroundColor: AppColors.primary,
            child: Text(
              nameInitials(data.riderName),
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: AppColors.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  data.riderName,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (rangeLabel.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      const Icon(
                        Icons.calendar_today_rounded,
                        size: 13,
                        color: AppColors.textTertiary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        rangeLabel,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatsRow(RiderAnalyticsSummary data) {
    return GridView.count(
      crossAxisCount: 2,
      crossAxisSpacing: 10,
      mainAxisSpacing: 10,
      childAspectRatio: 1.4,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        StatCard(
          label: 'Completed',
          value: '${data.completedDeliveries}',
          icon: Icons.check_circle_outline_rounded,
          iconTint: AppStatusColors.success,
          iconBg: AppStatusColors.successTint,
        ),
        StatCard(
          label: 'Completion rate',
          value: '${data.completionRate}%',
          icon: Icons.pie_chart_outline_rounded,
          iconTint: AppColors.primary,
          iconBg: AppColors.primaryTint,
        ),
        StatCard(
          label: 'Failed attempts',
          value: '${data.failedAttempts}',
          icon: Icons.cancel_rounded,
          iconTint: AppStatusColors.warning,
          iconBg: AppStatusColors.warningTint,
        ),
        StatCard(
          label: 'Batches assigned',
          value: '${data.batchesAssigned}',
          icon: Icons.grid_view_rounded,
          iconTint: AppColors.textSecondary,
          iconBg: AppColors.surfaceAlt,
        ),
      ],
    );
  }

  Widget _buildDailyChart(RiderAnalyticsSummary data) {
    if (data.deliveriesByDate.isEmpty) return const SizedBox.shrink();

    final maxCount = data.deliveriesByDate
        .map((p) => p.count)
        .fold(0, (a, b) => a > b ? a : b);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Deliveries per day',
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        SurfaceCard(
          child: Column(
            children: [
              for (var i = 0; i < data.deliveriesByDate.length; i++) ...[
                _DailyBar(
                  date: _formatDate(data.deliveriesByDate[i].date),
                  count: data.deliveriesByDate[i].count,
                  maxCount: maxCount == 0 ? 1 : maxCount,
                ),
                if (i < data.deliveriesByDate.length - 1)
                  const Divider(height: 1, color: AppColors.border),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _DailyBar extends StatelessWidget {
  const _DailyBar({
    required this.date,
    required this.count,
    required this.maxCount,
  });

  final String date;
  final int count;
  final int maxCount;

  @override
  Widget build(BuildContext context) {
    final fraction = count / maxCount;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          SizedBox(
            width: 52,
            child: Text(
              date,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Stack(
              children: [
                Container(
                  height: 10,
                  decoration: BoxDecoration(
                    color: AppColors.surfaceAlt,
                    borderRadius: const BorderRadius.all(AppRadii.pill),
                  ),
                ),
                FractionallySizedBox(
                  widthFactor: fraction.clamp(0.0, 1.0),
                  child: Container(
                    height: 10,
                    decoration: BoxDecoration(
                      color: AppColors.accent,
                      borderRadius: const BorderRadius.all(AppRadii.pill),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 28,
            child: Text(
              '$count',
              textAlign: TextAlign.end,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
