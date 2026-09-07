import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/design_tokens.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../utils/error_messages.dart';
import '../../widgets/app_ui.dart';

/// Admin dashboard for the Prophet (demand) and XGBoost (ETA) models:
/// live status + accuracy metrics, a 14-day demand forecast, and a manual
/// retrain trigger. Wires up the previously-orphaned aiStatus()/retrainModels()
/// client methods plus the new forecast() endpoint.
class AdminAiInsightsScreen extends ConsumerStatefulWidget {
  const AdminAiInsightsScreen({super.key});

  @override
  ConsumerState<AdminAiInsightsScreen> createState() =>
      _AdminAiInsightsScreenState();
}

class _AiInsights {
  const _AiInsights({required this.status, required this.forecast});
  final AiStatusSummary status;
  final ForecastSummary forecast;
}

class _AdminAiInsightsScreenState extends ConsumerState<AdminAiInsightsScreen> {
  late Future<_AiInsights> _future;
  bool _isRetraining = false;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_AiInsights> _load({bool forceRefresh = false}) async {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      throw StateError('Your session has expired. Please sign in again.');
    }
    final repo = ref.read(backendRepositoryProvider);
    final results = await Future.wait([
      repo.aiStatus(token, forceRefresh: forceRefresh),
      repo.forecast(token, forceRefresh: forceRefresh),
    ]);
    return _AiInsights(
      status: results[0] as AiStatusSummary,
      forecast: results[1] as ForecastSummary,
    );
  }

  Future<void> _refresh() async {
    // Block body, not `=> _future = ...`: an arrow closure returns
    // the assignment's value, and setState rejects a callback that
    // returns a Future.
    setState(() {
      _future = _load(forceRefresh: true);
    });
    await _future;
  }

  Future<void> _retrain() async {
    if (_isRetraining) return;
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) return;

    setState(() => _isRetraining = true);
    try {
      await ref.read(backendRepositoryProvider).retrainModels(token);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Models retrained on the latest data.')),
      );
      await _refresh();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(describeError(ref, e))),
      );
    } finally {
      if (mounted) setState(() => _isRetraining = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('AI Insights')),
      body: FutureBuilder<_AiInsights>(
        future: _future,
        builder: (context, snapshot) {
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                16,
                12,
                16,
                32 + MediaQuery.paddingOf(context).bottom,
              ),
              children: [
                if (snapshot.connectionState == ConnectionState.waiting)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 64),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (snapshot.hasError)
                  EmptyStateCard(
                    icon: Icons.error_outline_rounded,
                    title: 'Failed to load AI status',
                    message: describeError(ref, snapshot.error),
                  )
                else ...[
                  _buildProphetCard(snapshot.data!.status),
                  const SizedBox(height: 14),
                  _buildXgboostCard(snapshot.data!.status),
                  const SizedBox(height: 14),
                  _ForecastChart(forecast: snapshot.data!.forecast),
                  const SizedBox(height: 20),
                  _buildRetrainButton(),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildProphetCard(AiStatusSummary s) {
    return _ModelCard(
      icon: Icons.trending_up_rounded,
      title: 'Prophet — Demand Forecast',
      enabled: s.prophetEnabled,
      metrics: [
        _MetricTile(
          label: 'Forecast error (MAPE)',
          value: s.prophetMape == null
              ? '—'
              : '${(s.prophetMape! * 100).toStringAsFixed(0)}%',
        ),
        _MetricTile(
          label: 'Days of data',
          value: '${s.prophetDaysCollected}',
        ),
      ],
      progressLabel:
          '${s.prophetDaysCollected} / ${s.prophetThreshold} days to train',
      progress: s.prophetThreshold == 0
          ? 0
          : s.prophetDaysCollected / s.prophetThreshold,
      lastRetrain: s.prophetLastRetrain,
    );
  }

  Widget _buildXgboostCard(AiStatusSummary s) {
    return _ModelCard(
      icon: Icons.schedule_rounded,
      title: 'XGBoost — Delivery ETA',
      enabled: s.xgboostEnabled,
      metrics: [
        _MetricTile(
          label: 'Avg error (MAE)',
          value: s.xgboostMae == null
              ? '—'
              : '${s.xgboostMae!.toStringAsFixed(1)} min',
        ),
        _MetricTile(
          label: 'Within 30 min',
          value: s.xgboostWithin30 == null
              ? '—'
              : '${(s.xgboostWithin30! * 100).toStringAsFixed(0)}%',
        ),
      ],
      progressLabel:
          '${s.xgboostDeliveriesCollected} / ${s.xgboostThreshold} deliveries to train',
      progress: s.xgboostThreshold == 0
          ? 0
          : s.xgboostDeliveriesCollected / s.xgboostThreshold,
      lastRetrain: s.xgboostLastRetrain,
    );
  }

  Widget _buildRetrainButton() {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: _isRetraining ? null : _retrain,
        icon: _isRetraining
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : const Icon(Icons.refresh_rounded),
        label: Text(_isRetraining ? 'Retraining…' : 'Retrain Models'),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.enabled});
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final bg = enabled ? AppColors.tealTint : AppColors.surfaceAlt;
    final fg = enabled ? AppColors.teal : AppColors.textTertiary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        enabled ? 'Active' : 'Collecting data',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: fg,
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }
}

class _MetricTile {
  const _MetricTile({required this.label, required this.value});
  final String label;
  final String value;
}

class _ModelCard extends StatelessWidget {
  const _ModelCard({
    required this.icon,
    required this.title,
    required this.enabled,
    required this.metrics,
    required this.progressLabel,
    required this.progress,
    required this.lastRetrain,
  });

  final IconData icon;
  final String title;
  final bool enabled;
  final List<_MetricTile> metrics;
  final String progressLabel;
  final double progress;
  final String? lastRetrain;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: const BoxDecoration(
                  color: AppColors.primaryTint,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: AppColors.primary, size: 18),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
              _StatusPill(enabled: enabled),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              for (var i = 0; i < metrics.length; i++) ...[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        metrics[i].value,
                        style: Theme.of(context)
                            .textTheme
                            .headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        metrics[i].label,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: AppColors.textSecondary,
                            ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: LinearProgressIndicator(
              value: progress.clamp(0.0, 1.0),
              minHeight: 8,
              backgroundColor: AppColors.surfaceAlt,
              valueColor: AlwaysStoppedAnimation(
                enabled ? AppColors.teal : AppColors.primary,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            progressLabel,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.textSecondary,
                ),
          ),
          if (lastRetrain != null) ...[
            const SizedBox(height: 6),
            Text(
              'Last retrained: ${_formatStamp(lastRetrain!)}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textTertiary,
                  ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ForecastChart extends StatelessWidget {
  const _ForecastChart({required this.forecast});
  final ForecastSummary forecast;

  @override
  Widget build(BuildContext context) {
    if (!forecast.available || forecast.days.isEmpty) {
      return const EmptyStateCard(
        icon: Icons.query_stats_rounded,
        title: 'Forecast not ready',
        message:
            'Train the Prophet model to see a 14-day demand forecast here.',
      );
    }

    final maxUpper = forecast.days
        .map((d) => d.upper)
        .fold<double>(1, (a, b) => a > b ? a : b);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              '14-Day Demand Forecast',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            if (forecast.stale) ...[
              const SizedBox(width: 8),
              Text(
                '(cached)',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.textTertiary,
                    ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Expected deliveries per day (bar), with upper capacity band.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.textSecondary,
              ),
        ),
        const SizedBox(height: 10),
        SurfaceCard(
          child: Column(
            children: [
              for (final day in forecast.days) ...[
                _ForecastBar(day: day, maxValue: maxUpper),
                if (day != forecast.days.last)
                  const Divider(height: 1, color: AppColors.border),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _ForecastBar extends StatelessWidget {
  const _ForecastBar({required this.day, required this.maxValue});
  final ForecastDay day;
  final double maxValue;

  @override
  Widget build(BuildContext context) {
    final safeMax = maxValue <= 0 ? 1.0 : maxValue;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      child: Row(
        children: [
          SizedBox(
            width: 52,
            child: Text(
              _formatDay(day.date),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Stack(
              children: [
                // Upper capacity band (faint).
                FractionallySizedBox(
                  widthFactor: (day.upper / safeMax).clamp(0.0, 1.0),
                  child: Container(
                    height: 12,
                    decoration: BoxDecoration(
                      color: AppColors.primaryTint,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                ),
                // Expected demand (yhat).
                FractionallySizedBox(
                  widthFactor: (day.predictedBookings / safeMax).clamp(0.0, 1.0),
                  child: Container(
                    height: 12,
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 34,
            child: Text(
              day.predictedBookings.toStringAsFixed(0),
              textAlign: TextAlign.end,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

const _months = [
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

String _formatDay(String key) {
  try {
    final p = key.split('-');
    return '${_months[int.parse(p[1])]} ${int.parse(p[2])}';
  } catch (_) {
    return key;
  }
}

String _formatStamp(String stamp) {
  // Accepts an ISO timestamp or a plain date; show a friendly date.
  final datePart = stamp.length >= 10 ? stamp.substring(0, 10) : stamp;
  return _formatDay(datePart);
}
