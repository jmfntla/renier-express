import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/test_keys.dart';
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

enum _AiInsightsAction { retrainModels }

class _AdminAiInsightsScreenState extends ConsumerState<AdminAiInsightsScreen> {
  late Future<_AiInsights> _future;
  // Replace the menu while a retrain is running so it cannot be submitted twice.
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
        const SnackBar(
          content: Text('Predictions updated with the latest bookings.'),
        ),
      );
      await _refresh();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            describeError(
              ref,
              e,
              fallback: "We couldn't update predictions. Try again later.",
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _isRetraining = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Predictions'),
        actions: [
          if (_isRetraining)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Center(
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else
            PopupMenuButton<_AiInsightsAction>(
              tooltip: 'More options',
              onSelected: (_) => _retrain(),
              itemBuilder: (context) => const [
                PopupMenuItem(
                  value: _AiInsightsAction.retrainModels,
                  child: Text('Update predictions'),
                ),
              ],
            ),
        ],
      ),
      body: FutureBuilder<_AiInsights>(
        future: _future,
        builder: (context, snapshot) {
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              // Pull-to-refresh is the only retry on the error card, which is
              // too short to scroll on its own.
              physics: const AlwaysScrollableScrollPhysics(),
              padding: EdgeInsets.fromLTRB(
                20,
                12,
                20,
                32 + MediaQuery.paddingOf(context).bottom,
              ),
              children: [
                Text(
                  'Predictions learn from past bookings. Update them after a busy period.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 10),
                if (_isRetraining)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 14),
                    child: Row(
                      children: [
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Updating predictions. This can take a few minutes.',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: AppColors.textSecondary),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (snapshot.connectionState == ConnectionState.waiting)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 64),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (snapshot.hasError)
                  TestKeys.semantics(
                    TestKeys.adminAiInsightsError,
                    EmptyStateCard(
                      key: TestKeys.adminAiInsightsError,
                      icon: Icons.error_outline_rounded,
                      title: "We couldn't load predictions. Pull down to try again.",
                      message: describeError(ref, snapshot.error),
                    ),
                  )
                else ...[
                  _buildProphetCard(snapshot.data!.status),
                  const SizedBox(height: 14),
                  _buildXgboostCard(snapshot.data!.status),
                  const SizedBox(height: 14),
                  _ForecastChart(forecast: snapshot.data!.forecast),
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
      title: 'Booking predictions',
      phase: s.prophetPhase,
      metrics: [
        _MetricTile(
          label: 'Typical miss',
          explanation:
              'Average difference between predicted and actual bookings per day.',
          value: s.prophetMae == null
              ? '—'
              : '${s.prophetMae!.toStringAsFixed(1)} bookings/day',
        ),
        _MetricTile(
          label: 'Typical miss (%)',
          explanation:
              "The same difference as a share of that day's bookings, on days that had bookings.",
          value: s.prophetMape == null
              ? '—'
              : '${(s.prophetMape! * 100).toStringAsFixed(0)}%',
        ),
      ],
    );
  }

  Widget _buildXgboostCard(AiStatusSummary s) {
    return _ModelCard(
      icon: Icons.schedule_rounded,
      title: 'Estimated delivery time',
      phase: s.xgboostPhase,
      metrics: [
        _MetricTile(
          label: 'Typical miss',
          explanation:
              'Average difference between estimated and actual delivery time.',
          value: s.xgboostMae == null
              ? '—'
              : '${s.xgboostMae!.toStringAsFixed(1)} min',
        ),
        _MetricTile(
          label: 'Within 30 minutes',
          explanation: 'Share of estimates that were 30 minutes or less off.',
          value: s.xgboostWithin30 == null
              ? '—'
              : '${(s.xgboostWithin30! * 100).toStringAsFixed(0)}%',
        ),
      ],
    );
  }
}

/// Models ship trained, so there is no "collecting data" state to show: a
/// model is serving, being trained right now, switched off, or absent with
/// nothing building it. The last of those used to render as "Training…",
/// which promised the admin a result that was never coming.
class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.phase});
  final String phase;

  @override
  Widget build(BuildContext context) {
    final active = phase == 'active';
    final bg = active
        ? AppStatusColors.successTint
        : AppStatusColors.neutralTint;
    final fg = active ? AppStatusColors.success : AppStatusColors.neutral;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.all(AppRadii.pill),
      ),
      child: Text(
        switch (phase) {
          'active' => 'Ready',
          'disabled' => 'Turned off',
          'unavailable' => 'Not available',
          _ => 'Updating...',
        },
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: fg,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _MetricTile {
  const _MetricTile({
    required this.label,
    required this.value,
    required this.explanation,
  });
  final String label;
  final String value;
  final String explanation;
}

class _ModelCard extends StatelessWidget {
  const _ModelCard({
    required this.icon,
    required this.title,
    required this.phase,
    required this.metrics,
  });

  final IconData icon;
  final String title;
  final String phase;
  final List<_MetricTile> metrics;

  // Retained accuracy data must not imply an inactive prediction is live.
  bool get _hasActivePredictions => phase == 'active';

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconTile(icon: icon, size: 36),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              _StatusPill(phase: phase),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              for (var i = 0; i < metrics.length; i++) ...[
                if (i > 0) const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _hasActivePredictions ? metrics[i].value : '—',
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        metrics[i].label,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                      Text(
                        metrics[i].explanation,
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
          if (!_hasActivePredictions ||
              metrics.any((metric) => metric.value == '\u2014'))
            Text(
              'Not available yet - update predictions to calculate it.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
            ),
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
      return TestKeys.semantics(
        TestKeys.adminAiForecastEmpty,
        const EmptyStateCard(
          key: TestKeys.adminAiForecastEmpty,
          icon: Icons.query_stats_rounded,
          title: 'Predictions not ready yet',
          message: 'Pull down to refresh.',
        ),
      );
    }

    final maxUpper = forecast.days
        .map((d) => d.upper)
        .fold<double>(1, (a, b) => a > b ? a : b);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Predicted bookings, next 14 days',
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        Text(
          'Bar: predicted bookings',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
        ),
        Text(
          'Pale bar: upper end of the predicted range',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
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
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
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
                      borderRadius: const BorderRadius.all(AppRadii.pill),
                    ),
                  ),
                ),
                // Expected demand (yhat).
                FractionallySizedBox(
                  widthFactor: (day.predictedBookings / safeMax).clamp(
                    0.0,
                    1.0,
                  ),
                  child: Container(
                    height: 12,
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
            width: 34,
            child: Text(
              day.predictedBookings.toStringAsFixed(0),
              textAlign: TextAlign.end,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w700),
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
