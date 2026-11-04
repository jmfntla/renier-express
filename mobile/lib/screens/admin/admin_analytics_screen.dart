import '../../config/test_keys.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../config/design_tokens.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../utils/error_messages.dart';
import '../../services/file_share.dart';
import '../../utils/philippine_time.dart';
import '../../utils/simulated_clock.dart';
import '../../widgets/app_ui.dart';

class AdminAnalyticsScreen extends ConsumerStatefulWidget {
  const AdminAnalyticsScreen({super.key});

  @override
  ConsumerState<AdminAnalyticsScreen> createState() =>
      _AdminAnalyticsScreenState();
}

class _AdminAnalyticsScreenState extends ConsumerState<AdminAnalyticsScreen> {
  late String _from;
  late String _to;
  late Future<AdminDashboardSummary> _future;
  bool _isExporting = false;

  @override
  void initState() {
    super.initState();
    final today = philippineDateKey(philippineToday());
    _to = today;
    _from = _subtractDays(today, 6);
    _future = _load();
  }

  Future<AdminDashboardSummary> _load() async {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return const AdminDashboardSummary(
        totalDeliveriesToday: 0,
        activeBatches: 0,
        availableRiders: 0,
        pendingBookings: 0,
        totalOrders: 0,
        completedOrders: 0,
        inTransitOrders: 0,
        failedOrders: 0,
        ordersToday: 0,
        completedToday: 0,
        inTransitToday: 0,
        failedToday: 0,
        completionRatePercent: 0,
        trainingDataCount: 0,
      );
    }
    return ref
        .read(backendRepositoryProvider)
        .adminDashboard(token, from: _from, to: _to, forceRefresh: true);
  }

  Future<void> _pickDateRange() async {
    final initial = DateTimeRange(
      start: _parseDate(_from),
      end: _parseDate(_to),
    );
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: SimulatedClock.now().add(const Duration(days: 1)),
      initialDateRange: initial,
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme.copyWith(
            primary: AppColors.primary,
            onPrimary: AppColors.surface,
          ),
        ),
        child: child!,
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _from = philippineDateKey(picked.start);
      _to = philippineDateKey(picked.end);
      _future = _load();
    });
  }

  Future<void> _export() async {
    if (_isExporting) return;
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) return;

    setState(() => _isExporting = true);
    try {
      final csv = await ref
          .read(backendRepositoryProvider)
          .exportOrdersCsv(token, from: _from, to: _to);
      final lines = _csvBookingCount(csv);
      if (!mounted) return;
      setState(() => _isExporting = false);
      await _showExportDialog(csv, lines);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(describeError(ref, e))));
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _showExportDialog(String csv, int rowCount) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => _ExportReadyDialog(
        csv: csv,
        rowCount: rowCount,
        from: _from,
        to: _to,
      ),
    );
  }

  String _subtractDays(String dateKey, int days) {
    final parts = dateKey.split('-');
    final d = DateTime.utc(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    ).subtract(Duration(days: days));
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  DateTime _parseDate(String key) {
    final parts = key.split('-');
    return DateTime(
      int.parse(parts[0]),
      int.parse(parts[1]),
      int.parse(parts[2]),
    );
  }

  String _formatDate(String key) {
    try {
      final d = _parseDate(key);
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
      appBar: AppBar(
        title: const Text('Reports'),
        actions: [
          TestKeys.semantics(
            TestKeys.adminAnalyticsExport,
            IconButton(
              key: TestKeys.adminAnalyticsExport,
              icon: _isExporting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.download_rounded),
              tooltip: 'Export CSV',
              onPressed: _isExporting ? null : _export,
            ),
          ),
        ],
      ),
      body: FutureBuilder<AdminDashboardSummary>(
        future: _future,
        builder: (context, snapshot) {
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
                const SizedBox(height: 12),
                TestKeys.semantics(
                  TestKeys.adminAnalyticsDateRange,
                  _DateRangeChip(
                    key: TestKeys.adminAnalyticsDateRange,
                    from: _from,
                    to: _to,
                    formatDate: _formatDate,
                    onTap: _pickDateRange,
                  ),
                ),
                const SizedBox(height: 16),
                if (snapshot.connectionState == ConnectionState.waiting)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 48),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (snapshot.hasError)
                  TestKeys.semantics(
                    TestKeys.adminAnalyticsError,
                    EmptyStateCard(
                      key: TestKeys.adminAnalyticsError,
                      icon: Icons.error_outline_rounded,
                      title: 'Report unavailable',
                      message:
                          "We couldn't load the report. Pull down to try again.",
                    ),
                  )
                else ...[
                  _buildSummaryGrid(snapshot.data!),
                  const SizedBox(height: 20),
                  _buildWeeklyVolume(snapshot.data!),
                  const SizedBox(height: 20),
                  _buildLeaderboard(snapshot.data!),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildSummaryGrid(AdminDashboardSummary data) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Summary',
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        GridView.count(
          crossAxisCount: 2,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          childAspectRatio: 1.4,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            _StatCard(
              label: 'Bookings',
              value: '${data.totalOrders}',
              icon: Icons.inventory_2_outlined,
              iconTint: AppColors.primary,
              iconBg: AppColors.primaryTint,
            ),
            _StatCard(
              label: 'Delivered',
              value: '${data.completedOrders}',
              icon: Icons.check_circle_outline_rounded,
              iconTint: AppStatusColors.success,
              iconBg: AppStatusColors.successTint,
            ),
            _StatCard(
              label: 'Failed attempts',
              value: '${data.failedOrders}',
              icon: Icons.cancel_rounded,
              iconTint: AppStatusColors.warning,
              iconBg: AppStatusColors.warningTint,
            ),
            _StatCard(
              label: 'Completion rate',
              value: '${data.completionRatePercent}%',
              icon: Icons.pie_chart_outline_rounded,
              iconTint: AppColors.primary,
              iconBg: AppColors.primaryTint,
            ),
          ],
        ),
        Text(
          'Counts bookings by delivery date in the selected range.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
        ),
        Text(
          'Completion rate: delivered bookings out of all bookings in the range, including cancelled and unfinished ones.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
        ),
        Text(
          'Failed attempts: bookings whose latest delivery attempt failed.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
        ),
        if (data.totalOrders == 0)
          Text(
            'No bookings in this range.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
          ),
      ],
    );
  }

  Widget _buildWeeklyVolume(AdminDashboardSummary data) {
    if (data.weeklyVolume.isEmpty) return const SizedBox.shrink();

    final maxCount = data.weeklyVolume
        .map((p) => p.orderCount)
        .fold(0, (a, b) => a > b ? a : b);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Bookings per day',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            Text(
              'Last 7 days of the range.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SurfaceCard(
          child: Column(
            children: [
              for (final point in data.weeklyVolume) ...[
                _VolumeBar(
                  date: _formatDate(point.date),
                  count: point.orderCount,
                  maxCount: maxCount == 0 ? 1 : maxCount,
                ),
                if (point != data.weeklyVolume.last)
                  const Divider(height: 1, color: AppColors.border),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLeaderboard(AdminDashboardSummary data) {
    if (data.riderLeaderboard.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Deliveries by rider',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          TestKeys.semantics(
            TestKeys.adminAnalyticsLeaderboardEmpty,
            const EmptyStateCard(
              key: TestKeys.adminAnalyticsLeaderboardEmpty,
              icon: Icons.emoji_events_rounded,
              title: 'No completed deliveries',
              message:
                  'No riders have completed deliveries in this date range.',
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Deliveries by rider',
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        SurfaceCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < data.riderLeaderboard.length; i++) ...[
                _LeaderboardRow(
                  rank: i + 1,
                  entry: data.riderLeaderboard[i],
                  from: _from,
                  to: _to,
                ),
                if (i < data.riderLeaderboard.length - 1)
                  const Divider(height: 1, color: AppColors.border),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _DateRangeChip extends StatelessWidget {
  const _DateRangeChip({
    super.key,
    required this.from,
    required this.to,
    required this.formatDate,
    required this.onTap,
  });

  final String from;
  final String to;
  final String Function(String) formatDate;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: const BorderRadius.all(AppRadii.pill),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.calendar_today_rounded,
              size: 16,
              color: AppColors.primary,
            ),
            const SizedBox(width: 8),
            Text(
              '${formatDate(from)} – ${formatDate(to)}',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppColors.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 6),
            const Icon(
              Icons.expand_more_rounded,
              size: 18,
              color: AppColors.primary,
            ),
          ],
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.iconTint,
    required this.iconBg,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color iconTint;
  final Color iconBg;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          IconTile(icon: icon, color: iconTint, background: iconBg, size: 36),
          const SizedBox(height: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          Expanded(
            child: Align(
              alignment: Alignment.bottomLeft,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _VolumeBar extends StatelessWidget {
  const _VolumeBar({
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
                      color: AppColors.primary,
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

class _LeaderboardRow extends StatelessWidget {
  const _LeaderboardRow({
    required this.rank,
    required this.entry,
    required this.from,
    required this.to,
  });

  final int rank;
  final RiderLeaderboardEntry entry;
  final String from;
  final String to;

  @override
  Widget build(BuildContext context) {
    final medalColors = [
      AppColors.amber,
      AppColors.textSecondary,
      AppColors.accent,
    ];
    final rankColor = rank <= 3
        ? medalColors[rank - 1]
        : AppColors.textTertiary;

    return TestKeys.semantics(
      TestKeys.adminAnalyticsRiderRow(entry.riderProfileId),
      InkWell(
        key: TestKeys.adminAnalyticsRiderRow(entry.riderProfileId),
        onTap: () => context.push(
          '/admin/analytics/riders/${entry.riderProfileId}',
          extra: {'from': from, 'to': to, 'name': entry.riderName},
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: [
              SizedBox(
                width: 28,
                child: Text(
                  '#$rank',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: rankColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              CircleAvatar(
                radius: 16,
                backgroundColor: AppColors.primaryTint,
                foregroundColor: AppColors.primary,
                child: Text(
                  _initials(entry.riderName),
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  entry.riderName,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ),
              Text(
                '${entry.completedDeliveries} deliveries',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(width: 4),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.textTertiary,
                size: 18,
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length < 2) return parts.first.substring(0, 1).toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }
}

int _csvBookingCount(String csv) {
  if (csv.isEmpty) return 0;
  var quoted = false;
  var separators = 0;
  for (var i = 0; i < csv.length; i++) {
    if (csv[i] == '"') {
      if (quoted && i + 1 < csv.length && csv[i + 1] == '"') {
        i++;
      } else {
        quoted = !quoted;
      }
    } else if (csv[i] == '\n' && !quoted) {
      separators++;
    }
  }
  return separators - (csv.endsWith('\n') ? 1 : 0);
}

class _ExportReadyDialog extends ConsumerWidget {
  const _ExportReadyDialog({
    required this.csv,
    required this.rowCount,
    required this.from,
    required this.to,
  });
  final String csv;
  final int rowCount;
  final String from;
  final String to;

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: csv));
    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    Navigator.of(context).pop();
    messenger?.showSnackBar(
      const SnackBar(
        content: Text('Data copied. Paste it into a spreadsheet.'),
      ),
    );
  }

  Future<void> _share(BuildContext context, WidgetRef ref) async {
    try {
      final outcome = await ref
          .read(fileSharerProvider)
          .shareText(
            fileName: 'renier-bookings-$from-to-$to.csv',
            contents: csv,
            mimeType: 'text/csv',
          );
      if (!context.mounted) return;
      if (outcome == FileShareOutcome.shared) {
        ScaffoldMessenger.maybeOf(
          context,
        )?.showSnackBar(const SnackBar(content: Text('File shared.')));
      }
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(
          content: Text(
            "We couldn't open the share options. Try Copy data instead.",
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AlertDialog(
      title: const Text('Export ready'),
      content: Text(
        '${rowCount == 0 ? 'No bookings' : '$rowCount bookings'}, delivery dates ${_formatExportDate(from)} to ${_formatExportDate(to)}.${rowCount == 0 ? '' : ' CSV is a spreadsheet file that opens in Excel or Google Sheets.'}',
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
      ),
      // Stacked on a phone: keep Share file on top, Close at the bottom.
      actionsOverflowDirection: VerticalDirection.up,
      actions: [
        TestKeys.semantics(
          TestKeys.adminAnalyticsExportClose,
          TextButton(
            key: TestKeys.adminAnalyticsExportClose,
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ),
        if (rowCount > 0) ...[
          TestKeys.semantics(
            TestKeys.adminAnalyticsExportCopy,
            TextButton.icon(
              key: TestKeys.adminAnalyticsExportCopy,
              onPressed: () => _copy(context),
              icon: const Icon(Icons.copy_rounded, size: 18),
              label: const Text('Copy data'),
            ),
          ),
          FilledButton(
            onPressed: () => _share(context, ref),
            child: const Text('Share file'),
          ),
        ],
      ],
    );
  }
}

String _formatExportDate(String key) =>
    formatPhilippineCalendarDate(DateTime.parse(key), 'MMM d');
