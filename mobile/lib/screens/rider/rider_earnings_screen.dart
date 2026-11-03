import '../../config/test_keys.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../config/design_tokens.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../utils/error_messages.dart';
import '../../utils/philippine_time.dart';
import '../../widgets/app_ui.dart';

class RiderEarningsScreen extends ConsumerStatefulWidget {
  const RiderEarningsScreen({super.key});

  @override
  ConsumerState<RiderEarningsScreen> createState() =>
      _RiderEarningsScreenState();
}

class _RiderEarningsScreenState extends ConsumerState<RiderEarningsScreen> {
  late Future<RiderEarningsSummary> _earningsFuture;

  @override
  void initState() {
    super.initState();
    _earningsFuture = _load();
  }

  Future<RiderEarningsSummary> _load({bool forceRefresh = false}) {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return Future.error('You need to sign in again.');
    }
    return ref
        .read(backendRepositoryProvider)
        .riderEarnings(token, forceRefresh: forceRefresh);
  }

  Future<void> _refresh() async {
    final future = _load(forceRefresh: true);
    setState(() {
      _earningsFuture = future;
    });
    await future;
  }

  @override
  Widget build(BuildContext context) {
    final currency = NumberFormat.currency(
      locale: 'en_PH',
      symbol: 'PHP ',
      decimalDigits: 0,
    );

    return AppShell(
      child: FutureBuilder<RiderEarningsSummary>(
        future: _earningsFuture,
        builder: (context, snapshot) {
          final summary = snapshot.data;
          return Column(
            children: [
              CenteredTitleBar(
                title: 'Earnings',
                leading: TestKeys.semantics(
                  TestKeys.riderEarningsBack,
                  IconButton(
                    key: TestKeys.riderEarningsBack,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(
                      LucideIcons.chevronLeft,
                      size: 18,
                    ),
                  ),
                ),
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _refresh,
                  child: ListView(
                    padding: EdgeInsets.zero,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                        child:
                            snapshot.connectionState == ConnectionState.waiting
                            ? const Padding(
                                padding: EdgeInsets.symmetric(vertical: 48),
                                child: Center(
                                  child: CircularProgressIndicator(),
                                ),
                              )
                            : snapshot.hasError
                            ? TestKeys.semantics(
                                TestKeys.riderEarningsError,
                                EmptyStateCard(
                                  key: TestKeys.riderEarningsError,
                                  icon: LucideIcons.circleAlert,
                                  title: 'Unable to load earnings',
                                  message: describeError(ref, snapshot.error),
                                ),
                              )
                            : summary == null
                            ? TestKeys.semantics(
                                TestKeys.riderEarningsEmpty,
                                const EmptyStateCard(
                                  key: TestKeys.riderEarningsEmpty,
                                  icon: LucideIcons.banknote,
                                  title: 'No earnings yet',
                                  message:
                                      'Completed delivery earnings will appear here.',
                                ),
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(18),
                                    decoration: BoxDecoration(
                                      color: AppColors.ink,
                                      borderRadius: const BorderRadius.all(
                                        AppRadii.md,
                                      ),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Today',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(
                                                color: AppColors.surface
                                                    .withValues(alpha: 0.7),
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          currency.format(
                                            summary.todayEarningsPhp,
                                          ),
                                          style: Theme.of(context)
                                              .textTheme
                                              .headlineMedium
                                              ?.copyWith(
                                                color: AppColors.surface,
                                                fontWeight: FontWeight.w800,
                                              ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          '${summary.todayCompleted} completed deliveries',
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyMedium
                                              ?.copyWith(
                                                color: AppColors.surface,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  SurfaceCard(
                                    child: Row(
                                      children: [
                                        const Icon(
                                          LucideIcons.badgeCheck,
                                          color: AppStatusColors.success,
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Text(
                                            '${summary.totalCompleted} all-time completed deliveries',
                                            style: Theme.of(
                                              context,
                                            ).textTheme.titleMedium,
                                          ),
                                        ),
                                        Text(
                                          currency.format(
                                            summary.totalEarningsPhp,
                                          ),
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium
                                              ?.copyWith(
                                                color: AppColors.primary,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 18),
                                  Text(
                                    'Last 7 Days',
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                  const SizedBox(height: 10),
                                  ...summary.history.map(
                                    (day) => Padding(
                                      padding: const EdgeInsets.only(
                                        bottom: 10,
                                      ),
                                      child: SurfaceCard(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 12,
                                        ),
                                        child: Row(
                                          children: [
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    _formatDate(day.date),
                                                    style: Theme.of(
                                                      context,
                                                    ).textTheme.titleMedium,
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    '${day.completed} deliveries',
                                                    style: Theme.of(context)
                                                        .textTheme
                                                        .bodySmall
                                                        ?.copyWith(
                                                          color: AppColors
                                                              .textSecondary,
                                                        ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            Text(
                                              currency.format(day.earningsPhp),
                                              style: Theme.of(context)
                                                  .textTheme
                                                  .titleMedium
                                                  ?.copyWith(
                                                    color: day.earningsPhp > 0
                                                        ? AppColors.accent
                                                        : AppColors
                                                              .textSecondary,
                                                  ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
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
      ),
    );
  }

  String _formatDate(String value) {
    return formatPhilippineRaw(value, 'EEE, MMM d');
  }
}
