import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../config/design_tokens.dart';
import '../../models/app_models.dart';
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
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 15),
      (_) => _refresh(),
    );
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<_AdminDashboardData> _loadDashboard() async {
    final session = ref.read(sessionProvider);
    final token = session?.accessToken;
    if (token == null || token.isEmpty) {
      return _AdminDashboardData.empty();
    }

    final repository = ref.read(backendRepositoryProvider);
    final date = DateFormat('yyyy-MM-dd').format(_selectedDate);

    final results = await Future.wait([
      repository.pendingMembers(token),
      repository.batches(token, date: date),
      repository.adminDashboard(token),
      repository.aiStatus(token),
    ]);

    return _AdminDashboardData(
      pendingMembers: results[0] as List<PendingMember>,
      batches: results[1] as List<BatchSummary>,
      analytics: results[2] as AdminDashboardSummary,
      aiStatus: results[3] as AiStatusSummary,
    );
  }

  Future<void> _refresh() async {
    final future = _loadDashboard();
    if (!mounted) {
      return;
    }
    setState(() => _dashboardFuture = future);
    await future;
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

  void _openNotifications() {
    context.push('/admin/notifications');
  }

  Future<void> _logout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Sign out'),
        content: const Text('Do you want to sign out of the admin app?'),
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
          if (index == 2) {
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
                          childAspectRatio: 1.1,
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          children: [
                            _DashboardStatCard(
                              icon: Icons.inventory_2_outlined,
                              iconTint: AppColors.primary,
                              iconBg: AppColors.primaryTint,
                              title: 'Deliveries Today',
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
                              subLabel: '$unassignedCount pending approvals',
                              subLabelColor: AppColors.primary,
                            ),
                            _DashboardStatCard(
                              icon: Icons.local_shipping_outlined,
                              iconTint: AppColors.teal,
                              iconBg: AppColors.tealTint,
                              title: 'Available Riders',
                              value: '${dashboard.analytics.availableRiders}',
                              subLabel:
                                  '${dashboard.analytics.inTransitOrders} in transit',
                            ),
                            _DashboardStatCard(
                              icon: Icons.analytics_outlined,
                              iconTint: AppColors.textTertiary,
                              iconBg: AppColors.surfaceAlt,
                              title: 'Pending Bookings',
                              value: '${dashboard.analytics.pendingBookings}',
                              subLabel:
                                  '${dashboard.analytics.completionRatePercent}% completion',
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        Text(
                          'Quick Actions',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 12),
                        ElevatedButton.icon(
                          onPressed: _isGenerating ? null : _generateBatches,
                          icon: const Icon(Icons.grid_view_rounded),
                          label: Text(
                            _isGenerating
                                ? 'Generating...'
                                : 'Generate Batches Now',
                          ),
                        ),
                        const SizedBox(height: 18),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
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
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    'Demand Forecast',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleMedium,
                                  ),
                                  const Spacer(),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.surfaceAlt,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      'Phase ${dashboard.aiStatus.phase}',
                                      style: Theme.of(
                                        context,
                                      ).textTheme.bodySmall,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              SizedBox(
                                height: 140,
                                child: CustomPaint(
                                  painter: _ForecastPainter(),
                                  child: const SizedBox.expand(),
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'Training data: ${dashboard.aiStatus.trainingDataCount}/${dashboard.aiStatus.prophetThreshold}',
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Forecast status: ${formatStatusLabel(dashboard.aiStatus.forecastStatus)}',
                              ),
                            ],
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
                                        TextButton(
                                          onPressed: () =>
                                              _approveMember(member),
                                          child: const Text('Approve'),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: iconBg, shape: BoxShape.circle),
            child: Icon(icon, color: iconTint),
          ),
          const SizedBox(height: 10),
          Text(title, style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 6),
          Text(value, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 4),
          Text(
            subLabel,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: subLabelColor),
          ),
        ],
      ),
    );
  }
}

class _ForecastPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = AppColors.border
      ..strokeWidth = 1;

    for (var i = 0; i < 4; i++) {
      final y = size.height * i / 3;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final linePaint = Paint()
      ..color = AppColors.primary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;

    final dashedPaint = Paint()
      ..color = AppColors.primary.withValues(alpha: 0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    final path = Path()
      ..moveTo(size.width * 0.05, size.height * 0.85)
      ..lineTo(size.width * 0.18, size.height * 0.58)
      ..lineTo(size.width * 0.31, size.height * 0.67)
      ..lineTo(size.width * 0.44, size.height * 0.42)
      ..lineTo(size.width * 0.57, size.height * 0.51)
      ..lineTo(size.width * 0.70, size.height * 0.30)
      ..lineTo(size.width * 0.82, size.height * 0.43);
    canvas.drawPath(path, linePaint);

    final dashed = Path()
      ..moveTo(size.width * 0.82, size.height * 0.43)
      ..lineTo(size.width * 0.92, size.height * 0.26)
      ..lineTo(size.width, size.height * 0.34);
    canvas.drawPath(dashed, dashedPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _AdminDashboardData {
  const _AdminDashboardData({
    required this.pendingMembers,
    required this.batches,
    required this.analytics,
    required this.aiStatus,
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
      aiStatus: AiStatusSummary(
        phase: 1,
        trainingDataCount: 0,
        prophetThreshold: 0,
        xgboostThreshold: 0,
        progressPercentage: 0,
        forecastStatus: 'collecting_data',
      ),
    );
  }

  final List<PendingMember> pendingMembers;
  final List<BatchSummary> batches;
  final AdminDashboardSummary analytics;
  final AiStatusSummary aiStatus;
}
