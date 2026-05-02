import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../config/design_tokens.dart';
import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../widgets/app_ui.dart';

class RiderProfileScreen extends ConsumerStatefulWidget {
  const RiderProfileScreen({super.key});

  @override
  ConsumerState<RiderProfileScreen> createState() => _RiderProfileScreenState();
}

class _RiderProfileScreenState extends ConsumerState<RiderProfileScreen> {
  late Future<RiderDeliveryHistory> _historyFuture;

  @override
  void initState() {
    super.initState();
    _historyFuture = _loadHistory();
  }

  Future<RiderDeliveryHistory> _loadHistory({bool forceRefresh = false}) {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return Future.value(
        const RiderDeliveryHistory(
          total: 0,
          completed: 0,
          failed: 0,
          deliveries: [],
        ),
      );
    }
    return ref
        .read(backendRepositoryProvider)
        .riderDeliveries(token, forceRefresh: forceRefresh);
  }

  Future<void> _refresh() async {
    final future = _loadHistory(forceRefresh: true);
    if (!mounted) {
      return;
    }
    setState(() {
      _historyFuture = future;
    });
    await future;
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

  void _showPlaceholder(String label) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$label is not wired yet in the rider flow.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final fullName = session?.fullName ?? 'Rider User';
    final email = session?.email ?? 'rider@renierexpress.com';
    final contactNumber = session?.contactNumber ?? '+63 912 111 2222';
    final riderSince = _memberSinceLabel(session?.createdAt);

    return FutureBuilder<RiderDeliveryHistory>(
      future: _historyFuture,
      builder: (context, snapshot) {
        final history =
            snapshot.data ??
            const RiderDeliveryHistory(
              total: 0,
              completed: 0,
              failed: 0,
              deliveries: [],
            );
        final coverageZones = _coverageZones(history.deliveries);
        final deliveriesThisMonth = _deliveriesThisMonth(history.deliveries);

        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              TestKeys.semantics(
                TestKeys.riderProfileHeader,
                const CenteredTitleBar(
                  key: TestKeys.riderProfileHeader,
                  title: 'My Profile',
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SurfaceCard(
                      child: Stack(
                        children: [
                          Positioned(
                            left: 0,
                            top: 0,
                            child: TestKeys.semantics(
                              TestKeys.riderProfileEdit,
                              InkWell(
                                key: TestKeys.riderProfileEdit,
                                onTap: () => _showPlaceholder('Edit Profile'),
                                borderRadius: BorderRadius.circular(999),
                                child: const Padding(
                                  padding: EdgeInsets.all(4),
                                  child: Icon(
                                    Icons.edit_outlined,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Row(
                            children: [
                              const SizedBox(width: 22),
                              CircleAvatar(
                                radius: 40,
                                backgroundColor: AppColors.primary,
                                foregroundColor: Colors.white,
                                child: Text(
                                  _initials(fullName),
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineMedium
                                      ?.copyWith(fontWeight: FontWeight.w800),
                                ),
                              ),
                              const SizedBox(width: 18),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      fullName,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleLarge
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                    const SizedBox(height: 10),
                                    _InfoLine(
                                      icon: Icons.call_outlined,
                                      text: contactNumber,
                                    ),
                                    const SizedBox(height: 6),
                                    _InfoLine(
                                      icon: Icons.mail_outline_rounded,
                                      text: email,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    SurfaceCard(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Coverage Zones',
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(
                                        color: AppColors.textSecondary,
                                      ),
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: coverageZones
                                      .map(
                                        (zone) => Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 6,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppColors.primaryTint,
                                            borderRadius: BorderRadius.circular(
                                              999,
                                            ),
                                          ),
                                          child: Text(
                                            zone,
                                            style: Theme.of(context)
                                                .textTheme
                                                .bodyMedium
                                                ?.copyWith(
                                                  color: AppColors.primary,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                        ),
                                      )
                                      .toList(),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(
                            riderSince,
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(color: AppColors.textSecondary),
                            textAlign: TextAlign.right,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    SurfaceCard(
                      padding: const EdgeInsets.symmetric(vertical: 18),
                      child: Row(
                        children: [
                          Expanded(
                            child: _StatBlock(
                              value: '${history.total}',
                              label: 'Total Deliveries',
                            ),
                          ),
                          Container(
                            width: 1,
                            height: 42,
                            color: AppColors.border,
                          ),
                          Expanded(
                            child: _StatBlock(
                              value: '$deliveriesThisMonth',
                              label: 'This Month',
                              color: AppColors.teal,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    _SettingsGroup(
                      items: [
                        _SettingsItem(
                          icon: Icons.mail_outline_rounded,
                          iconTint: AppColors.textTertiary,
                          iconBg: AppColors.surfaceAlt,
                          label: 'Change Email',
                          testKey: TestKeys.riderProfileChangeEmail,
                          onTap: () => _showPlaceholder('Change Email'),
                        ),
                        _SettingsItem(
                          icon: Icons.lock_outline_rounded,
                          iconTint: AppColors.primary,
                          iconBg: AppColors.primaryTint,
                          label: 'Change Password',
                          testKey: TestKeys.riderProfileChangePassword,
                          onTap: () => _showPlaceholder('Change Password'),
                        ),
                        _SettingsItem(
                          icon: Icons.notifications_none_rounded,
                          iconTint: AppColors.amber,
                          iconBg: AppColors.amberTint,
                          label: 'Push Notifications',
                          testKey: TestKeys.riderProfilePushNotifications,
                          onTap: () => context.go('/rider/notifications'),
                        ),
                        _SettingsItem(
                          icon: Icons.help_outline_rounded,
                          iconTint: Colors.blue,
                          iconBg: const Color(0xFFE8F0FF),
                          label: 'Help & Support',
                          testKey: TestKeys.riderProfileHelp,
                          onTap: () => _showPlaceholder('Help & Support'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 26),
                    TestKeys.semantics(
                      TestKeys.riderProfileLogout,
                      OutlinedButton(
                        key: TestKeys.riderProfileLogout,
                        onPressed: _logout,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(54),
                          foregroundColor: AppColors.primary,
                          side: const BorderSide(color: AppColors.primary),
                        ),
                        child: const Text('Logout'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  String _memberSinceLabel(String? raw) {
    final parsed = DateTime.tryParse(raw ?? '');
    if (parsed == null) {
      return 'Rider since active';
    }
    return 'Rider since ${DateFormat('MMM d, yyyy').format(parsed.toLocal())}';
  }

  int _deliveriesThisMonth(List<RiderDeliveryItem> items) {
    final now = DateTime.now();
    return items.where((item) {
      final completed = DateTime.tryParse(item.completedAt ?? '');
      return completed != null &&
          completed.year == now.year &&
          completed.month == now.month;
    }).length;
  }

  List<String> _coverageZones(List<RiderDeliveryItem> items) {
    final zones = <String>[];
    for (final item in items) {
      final candidates = [
        _cityFromAddress(item.pickupAddress),
        _cityFromAddress(item.dropoffAddress),
      ];
      for (final candidate in candidates) {
        if (candidate.isNotEmpty && !zones.contains(candidate)) {
          zones.add(candidate);
        }
        if (zones.length == 3) {
          return zones;
        }
      }
    }
    return zones.isEmpty ? const ['Metro Manila'] : zones;
  }

  String _cityFromAddress(String value) {
    final parts = value
        .split(',')
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.length >= 2) {
      return parts[parts.length - 2];
    }
    return parts.isEmpty ? '' : parts.first;
  }

  String _initials(String fullName) {
    final parts = fullName
        .split(' ')
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) {
      return 'RD';
    }
    if (parts.length == 1) {
      return parts.first.substring(0, 1).toUpperCase();
    }
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1))
        .toUpperCase();
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: AppColors.textTertiary),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: Theme.of(
              context,
            ).textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary),
          ),
        ),
      ],
    );
  }
}

class _StatBlock extends StatelessWidget {
  const _StatBlock({
    required this.value,
    required this.label,
    this.color = AppColors.textPrimary,
  });

  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            color: color,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
        ),
      ],
    );
  }
}

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.items});

  final List<_SettingsItem> items;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var index = 0; index < items.length; index++) ...[
            _SettingsRow(item: items[index]),
            if (index != items.length - 1)
              const Divider(height: 1, color: AppColors.border),
          ],
        ],
      ),
    );
  }
}

class _SettingsItem {
  const _SettingsItem({
    required this.icon,
    required this.iconTint,
    required this.iconBg,
    required this.label,
    required this.testKey,
    required this.onTap,
  });

  final IconData icon;
  final Color iconTint;
  final Color iconBg;
  final String label;
  final Key testKey;
  final VoidCallback onTap;
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({required this.item});

  final _SettingsItem item;

  @override
  Widget build(BuildContext context) {
    return TestKeys.semantics(
      item.testKey,
      InkWell(
        key: item.testKey,
        onTap: item.onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: item.iconBg,
                  shape: BoxShape.circle,
                ),
                child: Icon(item.icon, size: 18, color: item.iconTint),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  item.label,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.textTertiary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
