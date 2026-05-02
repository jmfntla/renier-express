import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../config/design_tokens.dart';
import '../../config/test_keys.dart';
import '../../providers/session_provider.dart';
import '../../widgets/app_ui.dart';

class AdminProfileScreen extends ConsumerWidget {
  const AdminProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionProvider);
    final name = session?.fullName ?? 'Admin User';
    final email = session?.email ?? 'admin@renierexpress.com';

    return RefreshIndicator(
      onRefresh: () async {},
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          TestKeys.semantics(
            TestKeys.adminProfileHeader,
            const CenteredTitleBar(
              key: TestKeys.adminProfileHeader,
              title: 'Settings',
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SurfaceCard(
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 22,
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        child: Text(_initials(name)),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              email,
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(color: AppColors.textSecondary),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                SizedBox(
                  width: double.infinity,
                  child: TestKeys.semantics(
                    TestKeys.adminProfileAnalytics,
                    OutlinedButton(
                      key: TestKeys.adminProfileAnalytics,
                      onPressed: () => context.go('/admin'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(52),
                        foregroundColor: AppColors.teal,
                        side: const BorderSide(color: AppColors.teal),
                      ),
                      child: const Text('Open Analytics Dashboard'),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _SettingsLabel(label: 'Batch Configuration'),
                const SizedBox(height: 8),
                _SettingsGroup(
                  items: [
                    _SettingsItem(
                      icon: Icons.access_time_rounded,
                      iconTint: AppColors.primary,
                      iconBg: AppColors.primaryTint,
                      label: 'Cutoff Time',
                      subtitle: '8:00 PM',
                      testKey: TestKeys.adminProfileCutoffTime,
                      onTap: () => _showPlaceholder(context, 'Cutoff Time'),
                    ),
                    _SettingsItem(
                      icon: Icons.inventory_2_outlined,
                      iconTint: AppColors.primary,
                      iconBg: AppColors.primaryTint,
                      label: 'Manual Capacity Override',
                      subtitle: '40 deliveries',
                      testKey: TestKeys.adminProfileCapacity,
                      onTap: () =>
                          _showPlaceholder(context, 'Manual Capacity Override'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _SettingsLabel(label: 'Business Configuration'),
                const SizedBox(height: 8),
                _SettingsGroup(
                  items: [
                    _SettingsItem(
                      icon: Icons.paid_outlined,
                      iconTint: AppColors.teal,
                      iconBg: AppColors.tealTint,
                      label: 'Delivery Fee',
                      subtitle: 'PHP 100 per delivery',
                      testKey: TestKeys.adminProfileDeliveryFee,
                      onTap: () => _showPlaceholder(context, 'Delivery Fee'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _SettingsLabel(label: 'Notifications'),
                const SizedBox(height: 8),
                _SettingsGroup(
                  items: [
                    _SettingsItem(
                      icon: Icons.notifications_none_rounded,
                      iconTint: AppColors.primary,
                      iconBg: AppColors.primaryTint,
                      label: 'Push Preferences',
                      testKey: TestKeys.adminProfilePushPreferences,
                      onTap: () =>
                          _showPlaceholder(context, 'Push Preferences'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _SettingsLabel(label: 'Data & Export'),
                const SizedBox(height: 8),
                _SettingsGroup(
                  items: [
                    _SettingsItem(
                      icon: Icons.download_rounded,
                      iconTint: AppColors.teal,
                      iconBg: AppColors.tealTint,
                      label: 'Export All Data',
                      testKey: TestKeys.adminProfileExport,
                      onTap: () => _showPlaceholder(context, 'Export All Data'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _SettingsLabel(label: 'Account'),
                const SizedBox(height: 8),
                _SettingsGroup(
                  items: [
                    _SettingsItem(
                      icon: Icons.mail_outline_rounded,
                      label: 'Change Email',
                      testKey: TestKeys.adminProfileChangeEmail,
                      onTap: () => _showPlaceholder(context, 'Change Email'),
                    ),
                    _SettingsItem(
                      icon: Icons.lock_outline_rounded,
                      label: 'Change Password',
                      testKey: TestKeys.adminProfileChangePassword,
                      onTap: () => _showPlaceholder(context, 'Change Password'),
                    ),
                  ],
                ),
                const SizedBox(height: 28),
                TestKeys.semantics(
                  TestKeys.adminProfileLogout,
                  OutlinedButton(
                    key: TestKeys.adminProfileLogout,
                    onPressed: () => _logout(context, ref),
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
  }

  static Future<void> _logout(BuildContext context, WidgetRef ref) async {
    final confirmed = await showAppConfirmationDialog(
      context: context,
      title: 'Sign out',
      message: 'Do you want to sign out of the admin app?',
      confirmLabel: 'Sign Out',
      destructive: true,
    );
    if (confirmed && context.mounted) {
      ref.read(sessionProvider.notifier).logout();
    }
  }

  static void _showPlaceholder(BuildContext context, String label) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$label is not wired yet in the admin flow.')),
    );
  }

  static String _initials(String fullName) {
    final parts = fullName
        .split(' ')
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) {
      return 'AD';
    }
    if (parts.length == 1) {
      return parts.first.substring(0, 1).toUpperCase();
    }
    return (parts.first.substring(0, 1) + parts.last.substring(0, 1))
        .toUpperCase();
  }
}

class _SettingsLabel extends StatelessWidget {
  const _SettingsLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
        color: AppColors.textTertiary,
        fontWeight: FontWeight.w600,
      ),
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
    required this.label,
    required this.testKey,
    required this.onTap,
    this.subtitle,
    this.iconTint = AppColors.textTertiary,
    this.iconBg = AppColors.surfaceAlt,
  });

  final IconData icon;
  final String label;
  final String? subtitle;
  final Key testKey;
  final VoidCallback onTap;
  final Color iconTint;
  final Color iconBg;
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.label,
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    if (item.subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        item.subtitle!,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ],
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
