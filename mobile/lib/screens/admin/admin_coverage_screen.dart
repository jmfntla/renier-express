import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../config/design_tokens.dart';
import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../utils/error_messages.dart';
import '../../utils/status_palette.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/live_refresh.dart';

/// Checks that every area members can book has a rider.
///
/// Read-only on purpose: areas are changed on a rider, where the save is
/// checked. A rider who is offline still counts, because riders come and go
/// through the day, so an area with nobody online is a warning and not a gap.
class AdminCoverageScreen extends ConsumerStatefulWidget {
  const AdminCoverageScreen({super.key});

  @override
  ConsumerState<AdminCoverageScreen> createState() =>
      _AdminCoverageScreenState();
}

class _AdminCoverageScreenState extends ConsumerState<AdminCoverageScreen>
    with LiveRefreshMixin {
  late Future<CoverageReport> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
    startLiveRefresh();
  }

  Future<CoverageReport> _load() {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return Future.error('You need to sign in again.');
    }
    return ref
        .read(backendRepositoryProvider)
        .adminCoverage(token, forceRefresh: true);
  }

  Future<void> _refresh() async {
    final next = _load();
    setState(() => _future = next);
    await next.then((_) {}, onError: (_) {});
  }

  @override
  Future<void> onLiveRefresh() async {
    final report = await _load();
    if (mounted) setState(() => _future = Future.value(report));
  }

  @override
  Widget build(BuildContext context) {
    return AppShell(
      child: Column(
        children: [
          CenteredTitleBar(
            title: 'Coverage check',
            leading: TestKeys.semantics(
              TestKeys.adminCoverageBack,
              IconButton(
                key: TestKeys.adminCoverageBack,
                tooltip: 'Back',
                onPressed: () => context.pop(),
                icon: const Icon(Icons.arrow_back_rounded),
              ),
            ),
          ),
          Expanded(
            child: FutureBuilder<CoverageReport>(
              future: _future,
              builder: (context, snapshot) {
                final report = snapshot.data;
                if (report != null) {
                  return RefreshIndicator(
                    onRefresh: _refresh,
                    child: _CoverageBody(report: report),
                  );
                }
                if (snapshot.hasError) {
                  return Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        EmptyStateCard(
                          icon: Icons.cloud_off_rounded,
                          title: 'Could not check coverage',
                          message: describeError(
                            ref,
                            snapshot.error,
                            fallback:
                                'Check your connection and try again. Do not '
                                'assume every area has a rider.',
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        TestKeys.semantics(
                          TestKeys.adminCoverageRetry,
                          FilledButton(
                            key: TestKeys.adminCoverageRetry,
                            onPressed: _refresh,
                            child: const Text('Try again'),
                          ),
                        ),
                      ],
                    ),
                  );
                }
                return const Center(child: CircularProgressIndicator());
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _CoverageBody extends StatelessWidget {
  const _CoverageBody({required this.report});

  final CoverageReport report;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final gaps = report.uncoveredAreas;
    final summaryStyle = statusStyleFor(
      gaps.isEmpty ? 'delivered' : 'failed_attempt',
    );
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, AppSpacing.md, 20, AppSpacing.lg),
      children: [
        TestKeys.semantics(
          TestKeys.adminCoverageSummary,
          SurfaceCard(
            key: TestKeys.adminCoverageSummary,
            tint: summaryStyle.background,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  gaps.isEmpty
                      ? Icons.verified_outlined
                      : Icons.warning_amber_rounded,
                  color: summaryStyle.foreground,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        gaps.isEmpty
                            ? 'Every area has a rider'
                            : gaps.length == 1
                            ? '1 area has no rider'
                            : '${gaps.length} areas have no rider',
                        style: textTheme.titleMedium?.copyWith(
                          color: summaryStyle.foreground,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        gaps.isEmpty
                            ? 'All ${report.areas.length} areas members can '
                                  'book are covered.'
                            : 'Members can still book there. To fix this, '
                                  'open a rider from the Riders tab and tick '
                                  'the area.',
                        style: textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        for (final area in report.areas) ...[
          _AreaCard(area: area),
          const SizedBox(height: AppSpacing.sm),
        ],
        if (report.ridersNeedingReview.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.xs),
          Text('Riders to review', style: textTheme.titleSmall),
          const SizedBox(height: 2),
          Text(
            'These entries do not match an area, so they do not count as '
            'coverage.',
            style: textTheme.bodySmall?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          for (final rider in report.ridersNeedingReview)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.xs),
              child: SurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(rider.fullName, style: textTheme.titleSmall),
                    Text(
                      rider.unrecognizedZones.join(', '),
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }
}

class _AreaCard extends StatelessWidget {
  const _AreaCard({required this.area});

  final AreaCoverage area;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final style = statusStyleFor(
      area.isUncovered
          ? 'failed_attempt'
          : area.status == 'covered'
          ? 'delivered'
          : 'pending',
    );
    final label = area.isUncovered
        ? 'No rider'
        : area.status == 'covered'
        ? '${area.onlineRiderCount} of ${area.activeRiderCount} online'
        : 'No rider online';
    final riders = area.riders.where((rider) => rider.isActive).toList();
    return TestKeys.semantics(
      TestKeys.adminCoverageArea(area.name),
      SurfaceCard(
        key: TestKeys.adminCoverageArea(area.name),
        child: Row(
          children: [
            Icon(style.icon, size: 20, color: style.foreground),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(area.name, style: textTheme.titleSmall),
                  Text(
                    label,
                    style: textTheme.bodySmall?.copyWith(
                      color: style.foreground,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (riders.isNotEmpty)
                    Text(
                      riders.map((rider) => rider.fullName).join(', '),
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
