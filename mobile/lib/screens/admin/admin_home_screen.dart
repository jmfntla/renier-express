import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../config/design_tokens.dart';
import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../providers/realtime_providers.dart';
import '../../providers/session_provider.dart';
import '../../widgets/app_ui.dart';

class AdminHomeScreen extends ConsumerStatefulWidget {
  const AdminHomeScreen({super.key});

  @override
  ConsumerState<AdminHomeScreen> createState() => _AdminHomeScreenState();
}

class _AdminHomeScreenState extends ConsumerState<AdminHomeScreen> {
  late Future<_AdminDashboardData> _dashboardFuture;
  final DateTime _selectedDate = DateTime.now().add(const Duration(days: 1));
  Timer? _refreshTimer;
  bool _isGenerating = false;

  @override
  void initState() {
    super.initState();
    _dashboardFuture = _loadDashboard();
    unawaited(_preloadAdminPages());
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 60),
      (_) => _refresh(),
    );
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<_AdminDashboardData> _loadDashboard({
    bool forceRefresh = false,
  }) async {
    final session = ref.read(sessionProvider);
    final token = session?.accessToken;
    if (token == null || token.isEmpty) {
      return _AdminDashboardData.empty();
    }

    final repository = ref.read(backendRepositoryProvider);
    final date = DateFormat('yyyy-MM-dd').format(_selectedDate);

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

  Future<void> _refresh() async {
    final future = _loadDashboard(forceRefresh: true);
    if (!mounted) {
      return;
    }
    setState(() {
      _dashboardFuture = future;
    });
    await future;
  }

  Future<void> _preloadAdminPages() async {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return;
    }
    await ref.read(backendRepositoryProvider).preloadAdminPrimaryData(token);
  }

  Future<void> _generateBatches() async {
    final messenger = ScaffoldMessenger.of(context);
    final session = ref.read(sessionProvider);
    final token = session?.accessToken;
    if (token == null || token.isEmpty) {
      return;
    }

    setState(() => _isGenerating = true);
    try {
      await ref
          .read(backendRepositoryProvider)
          .generateBatches(token, date: _selectedDate);
      messenger.showSnackBar(
        const SnackBar(content: Text('Batch generation finished.')),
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
        setState(() => _isGenerating = false);
      }
    }
  }

  Future<void> _approveMember(PendingMember member) async {
    final messenger = ScaffoldMessenger.of(context);
    final session = ref.read(sessionProvider);
    final token = session?.accessToken;
    if (token == null || token.isEmpty) {
      return;
    }

    await ref.read(backendRepositoryProvider).approveMember(token, member.id);
    messenger.showSnackBar(
      SnackBar(content: Text('${member.fullName} approved')),
    );
    await _refresh();
  }

  Future<void> _generateInviteLink() async {
    final messenger = ScaffoldMessenger.of(context);
    final session = ref.read(sessionProvider);
    final token = session?.accessToken;
    if (token == null || token.isEmpty) {
      return;
    }

    try {
      final result = await ref
          .read(backendRepositoryProvider)
          .generateInviteLink(token);
      final inviteToken = result['token'] as String? ?? '';
      final link = 'renierexpress://register?token=$inviteToken';

      if (!mounted) return;

      await showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Invite Link Generated'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Share this link with the member. It expires in 72 hours.',
                style: Theme.of(ctx).textTheme.bodyMedium,
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.surfaceAlt,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: SelectableText(
                  link,
                  style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                    fontFamily: 'monospace',
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Close'),
            ),
            ElevatedButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: link));
                messenger.showSnackBar(
                  const SnackBar(content: Text('Link copied to clipboard')),
                );
                Navigator.of(ctx).pop();
              },
              icon: const Icon(Icons.copy_rounded, size: 18),
              label: const Text('Copy'),
            ),
          ],
        ),
      );
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
        ),
      );
    }
  }

  void _openNotifications() {
    context.push('/admin/notifications');
  }

  Future<void> _logout() async {
    final confirmed = await showAppConfirmationDialog(
      context: context,
      title: 'Sign out',
      message: 'Do you want to sign out of the admin app?',
      confirmLabel: 'Sign Out',
      destructive: true,
    );

    if (confirmed && mounted) {
      ref.read(sessionProvider.notifier).logout();
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<void>>(ordersChangesProvider, (_, next) {
      if (mounted) {
        unawaited(_refresh());
      }
    });
    ref.listen<AsyncValue<void>>(orderStatusHistoryChangesProvider, (_, next) {
      if (mounted) {
        unawaited(_refresh());
      }
    });
    ref.listen<AsyncValue<void>>(batchesChangesProvider, (_, next) {
      if (mounted) {
        unawaited(_refresh());
      }
    });
    ref.listen<AsyncValue<void>>(notificationsChangesProvider, (_, next) {
      if (mounted) {
        unawaited(_refresh());
      }
    });

    final user = ref.watch(sessionProvider);
    final firstName = (user?.fullName ?? 'Renier').split(' ').first;

    return AppShell(
      bottomNavigationBar: AppNavBar(
        currentIndex: 0,
        items: const [
          AppNavItem(icon: Icons.home_outlined, label: 'Home'),
          AppNavItem(icon: Icons.grid_view_rounded, label: 'Manage'),
          AppNavItem(icon: Icons.notifications_none_rounded, label: 'Alerts'),
          AppNavItem(icon: Icons.tune_rounded, label: 'Settings'),
        ],
        onTap: (index) {
          if (index == 1) {
            context.push('/admin/orders');
          } else if (index == 2) {
            _openNotifications();
          } else if (index == 3) {
            _logout();
          }
        },
      ),
      child: FutureBuilder<_AdminDashboardData>(
        future: _dashboardFuture,
        builder: (context, snapshot) {
          final dashboard = snapshot.data ?? _AdminDashboardData.empty();
          final unassignedCount = dashboard.pendingMembers.length;

          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                DashboardBrandBar(
                  trailing: NotificationBellButton(
                    onPressed: _openNotifications,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Good afternoon, $firstName',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Today: ${DateFormat('EEEE, MMMM d, yyyy').format(_selectedDate)}',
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
                          title: 'Failed to load dashboard',
                          message: '${snapshot.error}',
                        )
                      else ...[
                        GridView.count(
                          crossAxisCount: 2,
                          crossAxisSpacing: 12,
                          mainAxisSpacing: 12,
                          childAspectRatio: 1.0,
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          children: [
                            _DashboardStatCard(
                              icon: Icons.inventory_2_outlined,
                              iconTint: AppColors.primary,
                              iconBg: AppColors.primaryTint,
                              title: 'Total Deliveries',
                              value:
                                  '${dashboard.analytics.totalDeliveriesToday}',
                              subLabel:
                                  '${dashboard.analytics.completedOrders} completed',
                              subLabelColor: AppColors.teal,
                            ),
                            _DashboardStatCard(
                              icon: Icons.grid_view_rounded,
                              iconTint: AppColors.amber,
                              iconBg: AppColors.amberTint,
                              title: 'Active Batches',
                              value: '${dashboard.analytics.activeBatches}',
                              subLabel: '$unassignedCount unassigned',
                              subLabelColor: AppColors.primary,
                            ),
                            _DashboardStatCard(
                              icon: Icons.local_shipping_outlined,
                              iconTint: AppColors.teal,
                              iconBg: AppColors.tealTint,
                              title: 'Available Riders',
                              value: '${dashboard.analytics.availableRiders}',
                              subLabel:
                                  '${dashboard.analytics.inTransitOrders} on route',
                            ),
                            _DashboardStatCard(
                              icon: Icons.analytics_outlined,
                              iconTint: AppColors.textTertiary,
                              iconBg: AppColors.surfaceAlt,
                              title: 'Pending Bookings',
                              value: '${dashboard.analytics.pendingBookings}',
                              subLabel: 'Not yet batched',
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        Text(
                          'Quick Actions',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: TestKeys.semantics(
                            TestKeys.adminGenerateBatches,
                            ElevatedButton.icon(
                              key: TestKeys.adminGenerateBatches,
                              onPressed: _isGenerating
                                  ? null
                                  : _generateBatches,
                              icon: const Icon(Icons.grid_view_rounded),
                              label: Text(
                                _isGenerating
                                    ? 'Generating...'
                                    : 'Generate Batches Now',
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: () => context.push('/admin/orders'),
                            icon: const Icon(Icons.inventory_2_outlined),
                            label: const Text('View All Orders'),
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: _generateInviteLink,
                            icon: const Icon(Icons.person_add_alt_1_rounded),
                            label: const Text('Generate Invite Link'),
                          ),
                        ),
                        if (dashboard.pendingMembers.isNotEmpty) ...[
                          const SizedBox(height: 18),
                          Text(
                            'Pending Verifications',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 12),
                          ...dashboard.pendingMembers
                              .take(3)
                              .map(
                                (member) => Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: SurfaceCard(
                                    child: Row(
                                      children: [
                                        CircleAvatar(
                                          backgroundColor:
                                              AppColors.primaryTint,
                                          foregroundColor: AppColors.primary,
                                          child: Text(
                                            _initials(member.fullName),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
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
                                        TestKeys.semantics(
                                          TestKeys.adminPendingApprove(
                                            member.id,
                                          ),
                                          TextButton(
                                            key: TestKeys.adminPendingApprove(
                                              member.id,
                                            ),
                                            onPressed: () =>
                                                _approveMember(member),
                                            child: const Text('Approve'),
                                          ),
                                        ),
                                      ],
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
          );
        },
      ),
    );
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length < 2) {
      return parts.first.substring(0, 1).toUpperCase();
    }
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }
}

class _DashboardStatCard extends StatelessWidget {
  const _DashboardStatCard({
    required this.icon,
    required this.iconTint,
    required this.iconBg,
    required this.title,
    required this.value,
    required this.subLabel,
    this.subLabelColor = AppColors.textSecondary,
  });

  final IconData icon;
  final Color iconTint;
  final Color iconBg;
  final String title;
  final String value;
  final String subLabel;
  final Color subLabelColor;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: iconBg, shape: BoxShape.circle),
            child: Icon(icon, color: iconTint, size: 21),
          ),
          const SizedBox(height: 8),
          Text(title, style: Theme.of(context).textTheme.bodyMedium),
          const Spacer(),
          Text(value, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 2),
          Flexible(
            child: Text(
              subLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: subLabelColor),
            ),
          ),
        ],
      ),
    );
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
