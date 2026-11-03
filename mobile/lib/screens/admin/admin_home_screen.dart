import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../config/design_tokens.dart';
import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../utils/error_messages.dart';
import '../../utils/philippine_time.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/profile_avatar.dart';
import '../../widgets/live_refresh.dart';
import '../../widgets/simulated_clock_banner.dart';

class AdminHomeScreen extends ConsumerStatefulWidget {
  const AdminHomeScreen({super.key});

  @override
  ConsumerState<AdminHomeScreen> createState() => _AdminHomeScreenState();
}

class _AdminHomeScreenState extends ConsumerState<AdminHomeScreen>
    with LiveRefreshMixin {
  late Future<_AdminDashboardData> _dashboardFuture;

  /// A getter, not a field initialised once. The dashboard's "Today" has to
  /// follow the simulated clock when an admin moves it, and an app left open
  /// across midnight should not keep calling yesterday today either.
  DateTime get _selectedDate => philippineToday();
  bool _isGeneratingInviteCode = false;

  @override
  void initState() {
    super.initState();
    _dashboardFuture = _loadDashboard();
    unawaited(_loadNotifications());
    startLiveRefresh();
  }

  @override
  Future<void> onLiveRefresh() => _silentRefresh();

  Future<_AdminDashboardData> _loadDashboard({
    bool forceRefresh = false,
  }) async {
    final session = ref.read(sessionProvider);
    final token = session?.accessToken;
    if (token == null || token.isEmpty) {
      return _AdminDashboardData.empty();
    }

    final repository = ref.read(backendRepositoryProvider);
    final date = philippineDateKey(_selectedDate);

    final results = await Future.wait([
      repository.pendingMembers(token, forceRefresh: forceRefresh),
      repository.batches(token, date: date, forceRefresh: forceRefresh),
      repository.adminDashboard(token, forceRefresh: forceRefresh),
    ]);

    return _AdminDashboardData(
      pendingMembers: results[0] as List<PendingMember>,
      batches: results[1] as List<BatchSummary>,
      analytics: results[2] as AdminDashboardSummary,
    );
  }

  Future<List<NotificationItem>> _loadNotifications({
    bool forceRefresh = false,
  }) async {
    final token = ref.read(sessionProvider)?.accessToken;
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

  Future<void> _refresh() async {
    final future = _loadDashboard(forceRefresh: true);
    final notificationsFuture = _loadNotifications(forceRefresh: true);
    if (!mounted) {
      return;
    }
    setState(() {
      _dashboardFuture = future;
    });
    await Future.wait([future, notificationsFuture]);
  }

  /// Background refresh: swaps in already-resolved data so the dashboard does
  /// not flash back through its loading state on every poll.
  Future<void> _silentRefresh() async {
    final results = await Future.wait([
      _loadDashboard(forceRefresh: true),
      _loadNotifications(forceRefresh: true),
    ]);
    if (!mounted) {
      return;
    }
    setState(() {
      _dashboardFuture = Future<_AdminDashboardData>.value(
        results[0] as _AdminDashboardData,
      );
    });
  }

  Future<void> _generateInviteCode() async {
    final messenger = ScaffoldMessenger.of(context);
    final session = ref.read(sessionProvider);
    final token = session?.accessToken;
    if (_isGeneratingInviteCode || token == null || token.isEmpty) {
      return;
    }

    setState(() => _isGeneratingInviteCode = true);

    try {
      final result = await ref
          .read(backendRepositoryProvider)
          .generateInviteCode(token);
      final inviteCode =
          result['code'] as String? ?? result['token'] as String? ?? '';
      final expiresInMinutes = result['expiresInMinutes'] as int? ?? 20;

      if (!mounted) return;

      await showDialog(
        context: context,
        builder: (ctx) => _InviteCodeDialog(
          code: inviteCode,
          expiresInMinutes: expiresInMinutes,
          onCopy: () {
            Clipboard.setData(ClipboardData(text: inviteCode));
            messenger.showSnackBar(
              const SnackBar(content: Text('Invite code copied to clipboard')),
            );
          },
        ),
      );
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text(describeError(ref, error))),
      );
    } finally {
      if (mounted) {
        setState(() => _isGeneratingInviteCode = false);
      }
    }
  }

  void _openNotifications() {
    context.go('/admin/notifications');
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(sessionProvider);
    final firstName = (user?.fullName ?? 'Renier').split(' ').first;

    return FutureBuilder<_AdminDashboardData>(
      future: _dashboardFuture,
      builder: (context, snapshot) {
        final dashboard = snapshot.data ?? _AdminDashboardData.empty();
        final unassignedBatchCount = dashboard.batches
            .where((batch) => batch.assignedRiderId == null)
            .length;
        // `availableRiders` counts riders who are on shift, and
        // `inTransitToday` counts today's moving *orders* — not riders. An
        // available rider holding no batch today is the normal morning state,
        // so the sublabel says that instead of leaving "Available" next to a
        // zero that reads as a contradiction.
        final availableRiders = dashboard.analytics.availableRiders;
        final deliveriesInTransit = availableRiders == 0
            ? 0
            : dashboard.analytics.inTransitToday;
        final String riderSubLabel;
        if (availableRiders == 0) {
          riderSubLabel = 'None on shift';
        } else if (deliveriesInTransit == 0) {
          riderSubLabel = 'No deliveries in transit';
        } else {
          riderSubLabel = '$deliveriesInTransit in transit now';
        }

        return Column(
          children: [
            GreetingHeader(
              eyebrow: 'Renier Express',
              name: user?.fullName ?? firstName,
              avatar: HomeProfileAvatar(name: user?.fullName ?? firstName),
              greeting: '${philippineGreeting()}, $firstName',
              subtitle: Text(
                'Today: ${formatPhilippineCalendarDate(_selectedDate, 'EEEE, MMMM d, yyyy')}',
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
                              TestKeys.adminHomeError,
                              EmptyStateCard(
                                key: TestKeys.adminHomeError,
                                icon: LucideIcons.circleAlert,
                                title: 'Failed to load dashboard',
                                message: describeError(ref, snapshot.error),
                              ),
                            )
                          else ...[
                            _DashboardStatRow(
                              left: _DashboardStatCard(
                                key: TestKeys.adminHomeStatDeliveries,
                                icon: LucideIcons.package,
                                iconTint: AppColors.primary,
                                iconBg: AppColors.primaryTint,
                                title: 'Total Deliveries',
                                value:
                                    '${dashboard.analytics.totalDeliveriesToday}',
                                subLabel:
                                    '${dashboard.analytics.completedToday} completed',
                                subLabelColor: AppColors.accent,
                                onTap: () =>
                                    context.go('/admin/orders?tab=orders'),
                              ),
                              right: _DashboardStatCard(
                                key: TestKeys.adminHomeStatBatches,
                                icon: LucideIcons.layoutGrid,
                                iconTint: AppColors.amber,
                                iconBg: AppColors.amberTint,
                                title: 'Active Batches',
                                value: '${dashboard.analytics.activeBatches}',
                                subLabel: '$unassignedBatchCount unassigned',
                                subLabelColor: AppColors.primary,
                                onTap: () =>
                                    context.go('/admin/orders?tab=batches'),
                              ),
                            ),
                            const SizedBox(height: 12),
                            _DashboardStatRow(
                              left: _DashboardStatCard(
                                key: TestKeys.adminHomeStatRiders,
                                icon: Icons.delivery_dining_outlined,
                                iconTint: AppColors.accent,
                                iconBg: AppColors.accentTint,
                                title: 'Available Riders',
                                value: '$availableRiders',
                                subLabel: riderSubLabel,
                                onTap: () =>
                                    context.go('/admin/orders?tab=riders'),
                              ),
                              right: _DashboardStatCard(
                                key: TestKeys.adminHomeStatPending,
                                icon: LucideIcons.chartColumn,
                                iconTint: AppColors.textTertiary,
                                iconBg: AppColors.surfaceAlt,
                                title: 'Pending Bookings',
                                value: '${dashboard.analytics.pendingBookings}',
                                subLabel: 'Not yet batched',
                                onTap: () =>
                                    context.go('/admin/orders?tab=orders'),
                              ),
                            ),
                            const SizedBox(height: 18),
                            Text(
                              'Quick Actions',
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                            const SizedBox(height: 12),
                            SizedBox(
                              width: double.infinity,
                              child: TestKeys.semantics(
                                TestKeys.adminGenerateBatches,
                                ElevatedButton.icon(
                                  key: TestKeys.adminGenerateBatches,
                                  onPressed: () async {
                                    await context.push(
                                      '/admin/batches/generate',
                                    );
                                    if (mounted) {
                                      await _refresh();
                                    }
                                  },
                                  icon: const Icon(LucideIcons.layoutGrid),
                                  label: const Text('Generate Batches Now'),
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            SizedBox(
                              width: double.infinity,
                              child: TestKeys.semantics(
                                TestKeys.adminHomeViewAllOrders,
                                OutlinedButton.icon(
                                  key: TestKeys.adminHomeViewAllOrders,
                                  onPressed: () => context.go('/admin/orders'),
                                  icon: const Icon(LucideIcons.package),
                                  label: const Text('View All Orders'),
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            SizedBox(
                              width: double.infinity,
                              child: TestKeys.semantics(
                                TestKeys.adminHomeAiInsights,
                                OutlinedButton.icon(
                                  key: TestKeys.adminHomeAiInsights,
                                  onPressed: () =>
                                      context.push('/admin/ai-insights'),
                                  icon: const Icon(
                                    LucideIcons.chartNoAxesCombined,
                                  ),
                                  label: const Text('AI Insights & Forecast'),
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            SizedBox(
                              width: double.infinity,
                              child: TestKeys.semantics(
                                TestKeys.adminHomeNewManualDelivery,
                                OutlinedButton.icon(
                                  key: TestKeys.adminHomeNewManualDelivery,
                                  onPressed: () async {
                                    final result = await context.push<bool>(
                                      '/admin/orders/new',
                                    );
                                    if (result == true && mounted) {
                                      await _refresh();
                                    }
                                  },
                                  icon: const Icon(LucideIcons.plus),
                                  label: const Text('New Manual Delivery'),
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            SizedBox(
                              width: double.infinity,
                              child: TestKeys.semantics(
                                TestKeys.adminHomeGenerateInvite,
                                OutlinedButton(
                                  key: TestKeys.adminHomeGenerateInvite,
                                  onPressed: _isGeneratingInviteCode
                                      ? null
                                      : _generateInviteCode,
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (_isGeneratingInviteCode) ...[
                                        const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2.2,
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        const Text('Generating Invite Code...'),
                                      ] else ...[
                                        const Icon(LucideIcons.userPlus),
                                        const SizedBox(width: 8),
                                        const Text('Generate Invite Code'),
                                      ],
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            SizedBox(
                              width: double.infinity,
                              child: TestKeys.semantics(
                                TestKeys.adminHomeInviteCodes,
                                OutlinedButton.icon(
                                  key: TestKeys.adminHomeInviteCodes,
                                  onPressed: () =>
                                      context.push('/admin/invite-codes'),
                                  icon: const Icon(LucideIcons.clipboardList),
                                  label: const Text('View Invite Codes'),
                                ),
                              ),
                            ),
                            if (dashboard.pendingMembers.isNotEmpty) ...[
                              const SizedBox(height: 18),
                              Text(
                                'Pending Verifications',
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                              const SizedBox(height: 12),
                              ...dashboard.pendingMembers
                                  .take(3)
                                  .map(
                                    (member) => Padding(
                                      padding: const EdgeInsets.only(
                                        bottom: 12,
                                      ),
                                      child: TestKeys.semantics(
                                        TestKeys.adminHomePendingMember(
                                          member.id,
                                        ),
                                        GestureDetector(
                                          key: TestKeys.adminHomePendingMember(
                                            member.id,
                                          ),
                                          onTap: () => context.go(
                                            '/admin/orders?tab=members',
                                          ),
                                          child: SurfaceCard(
                                            child: Row(
                                              children: [
                                                CircleAvatar(
                                                  backgroundColor:
                                                      AppColors.primaryTint,
                                                  foregroundColor:
                                                      AppColors.primary,
                                                  child: Text(
                                                    _initials(member.fullName),
                                                  ),
                                                ),
                                                const SizedBox(width: 12),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Text(
                                                        member.fullName,
                                                        style: Theme.of(
                                                          context,
                                                        ).textTheme.titleMedium,
                                                      ),
                                                      Text(
                                                        member.email,
                                                        style: Theme.of(
                                                          context,
                                                        ).textTheme.bodySmall,
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                const Icon(
                                                  LucideIcons.chevronRight,
                                                  color: AppColors.textTertiary,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                            ],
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

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length < 2) {
      return parts.first.substring(0, 1).toUpperCase();
    }
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  void _setUnreadFlag(bool hasUnread) {
    ref.read(unreadNotificationsProvider.notifier).state = hasUnread;
  }
}

/// One row of the dashboard stat grid.
///
/// The cards used to sit in a `GridView.count` with a fixed 1.0 aspect ratio,
/// so a title that wrapped to two lines ("Pending Bookings" at a larger display
/// or text scale) had nowhere to grow: the card's `Spacer` collapsed and the
/// sublabel was cut through its glyphs. Each row now takes the height its
/// tallest card actually needs, so the card grows with the text instead of
/// clipping it. The minimum keeps the squat single-line case looking like the
/// square tiles it replaces.
class _DashboardStatRow extends StatelessWidget {
  const _DashboardStatRow({required this.left, required this.right});

  final Widget left;
  final Widget right;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 160),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: left),
            const SizedBox(width: 12),
            Expanded(child: right),
          ],
        ),
      ),
    );
  }
}

class _DashboardStatCard extends StatelessWidget {
  const _DashboardStatCard({
    super.key,
    required this.icon,
    required this.iconTint,
    required this.iconBg,
    required this.title,
    required this.value,
    required this.subLabel,
    this.subLabelColor = AppColors.textSecondary,
    this.onTap,
  });

  final IconData icon;
  final Color iconTint;
  final Color iconBg;
  final String title;
  final String value;
  final String subLabel;
  final Color subLabelColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final card = GestureDetector(
      onTap: onTap,
      child: SurfaceCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: iconTint, size: 21),
            ),
            const SizedBox(height: 8),
            Text(title, style: Theme.of(context).textTheme.bodyMedium),
            // The row gives every card the height its tallest sibling needs,
            // so this only ever distributes slack. The sublabel is no longer
            // `Flexible`: squeezing it was what clipped "Not yet batched"
            // through the glyphs instead of ellipsising it.
            const Spacer(),
            Text(value, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 2),
            Text(
              subLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: subLabelColor),
            ),
          ],
        ),
      ),
    );

    // The caller names each tile (admin.home.stat.*), so the identifier has to
    // come from the key it passed rather than anything this widget knows.
    final cardKey = key;
    return cardKey is ValueKey<String>
        ? TestKeys.semantics(cardKey, card)
        : card;
  }
}

class _AdminDashboardData {
  const _AdminDashboardData({
    required this.pendingMembers,
    required this.batches,
    required this.analytics,
  });

  factory _AdminDashboardData.empty() {
    return const _AdminDashboardData(
      pendingMembers: [],
      batches: [],
      analytics: AdminDashboardSummary(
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
      ),
    );
  }

  final List<PendingMember> pendingMembers;
  final List<BatchSummary> batches;
  final AdminDashboardSummary analytics;
}

class _InviteCodeDialog extends StatefulWidget {
  const _InviteCodeDialog({
    required this.code,
    required this.expiresInMinutes,
    required this.onCopy,
  });

  final String code;
  final int expiresInMinutes;
  final VoidCallback onCopy;

  @override
  State<_InviteCodeDialog> createState() => _InviteCodeDialogState();
}

class _InviteCodeDialogState extends State<_InviteCodeDialog> {
  late int _remainingSeconds;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _remainingSeconds = widget.expiresInMinutes * 60;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        if (_remainingSeconds > 0) _remainingSeconds--;
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String get _countdownLabel {
    final m = _remainingSeconds ~/ 60;
    final s = _remainingSeconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  bool get _expired => _remainingSeconds == 0;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Invite Code Generated'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Share this one-time code with the new member. It becomes invalid after one successful registration.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.surfaceAlt,
              borderRadius: BorderRadius.circular(8),
            ),
            child: SelectableText(
              widget.code,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                fontFamily: 'monospace',
                letterSpacing: 1.1,
                color: _expired ? AppColors.textTertiary : null,
                decoration: _expired ? TextDecoration.lineThrough : null,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(
                _expired ? LucideIcons.timerOff : LucideIcons.timer,
                size: 14,
                color: _expired ? AppColors.primary : AppColors.amber,
              ),
              const SizedBox(width: 4),
              Text(
                _expired
                    ? 'Code expired — generate a new one'
                    : 'Expires in $_countdownLabel',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: _expired ? AppColors.primary : AppStatusColors.warning,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Codes are case-sensitive and single-use.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
          ),
        ],
      ),
      actions: [
        TestKeys.semantics(
          TestKeys.adminInviteDialogClose,
          TextButton(
            key: TestKeys.adminInviteDialogClose,
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ),
        if (!_expired)
          TestKeys.semantics(
            TestKeys.adminInviteDialogCopy,
            ElevatedButton.icon(
              key: TestKeys.adminInviteDialogCopy,
              onPressed: () {
                widget.onCopy();
                Navigator.of(context).pop();
              },
              icon: const Icon(LucideIcons.copy, size: 18),
              label: const Text('Copy'),
            ),
          ),
      ],
    );
  }
}
