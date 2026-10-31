import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../config/design_tokens.dart';
import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../utils/error_messages.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/email_verification_banner.dart';
import '../../widgets/app_version_label.dart';
import '../../widgets/developer_mode_tile.dart';
import '../../widgets/profile_avatar.dart';

class AdminProfileScreen extends ConsumerStatefulWidget {
  const AdminProfileScreen({super.key});

  @override
  ConsumerState<AdminProfileScreen> createState() => _AdminProfileScreenState();
}

class _AdminProfileScreenState extends ConsumerState<AdminProfileScreen> {
  int? _currentCapacity;
  bool _loadingCapacity = false;
  bool _exportingCsv = false;
  BusinessSettings? _settings;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null) return;
    setState(() => _loadingCapacity = true);
    try {
      final settings = await ref
          .read(backendRepositoryProvider)
          .businessSettings(token, forceRefresh: true);
      if (mounted) {
        setState(() {
          _settings = settings;
          _currentCapacity = settings.dailyCapacity;
        });
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingCapacity = false);
    }
  }

  Future<void> _showCapacityDialog() async {
    final controller = TextEditingController(
      text: _currentCapacity?.toString() ?? '150',
    );

    final confirmed = await showDialog<int>(
      context: context,
      builder: (ctx) => _CapacityDialog(controller: controller),
    );

    if (confirmed == null || !mounted) return;

    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null) return;

    try {
      await ref
          .read(backendRepositoryProvider)
          .updateDailyCapacity(token, confirmed);
      if (mounted) {
        setState(() => _currentCapacity = confirmed);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Daily capacity updated to $confirmed stops/day'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to update capacity. Try again.'),
          ),
        );
      }
    }
  }

  Future<void> _exportCsv() async {
    if (_exportingCsv) return;
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null) return;

    setState(() => _exportingCsv = true);
    try {
      // No range: the button says "Export All Data", so it exports all of it.
      // It used to ask for the last 30 days of preferred delivery dates, which
      // for a service people book ahead meant the file was usually empty.
      final csv = await ref
          .read(backendRepositoryProvider)
          .exportOrdersCsv(token);
      final lines = csv.split('\n').length - 1;
      if (!mounted) return;
      Clipboard.setData(ClipboardData(text: csv));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$lines orders exported — CSV copied to clipboard'),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(describeError(ref, e))));
      }
    } finally {
      if (mounted) setState(() => _exportingCsv = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final name = session?.fullName ?? 'Admin User';
    final email = session?.email ?? 'admin@renierexpress.com';
    final contactNumber = session?.contactNumber ?? '';

    final capacitySubtitle = _loadingCapacity
        ? 'Loading…'
        : _currentCapacity != null
        ? '$_currentCapacity stops / day'
        : '150 stops / day';
    final cutoffSubtitle = _settings == null
        ? (_loadingCapacity ? 'Loading…' : '8:00 PM')
        : _formatCutoff(_settings!.cutoffTime);
    final deliveryFeeSubtitle = _settings == null
        ? (_loadingCapacity ? 'Loading…' : 'PHP 100 per delivery')
        : 'PHP ${_settings!.deliveryFeePhp.toStringAsFixed(0)} per delivery';

    return Column(
      children: [
        TestKeys.semantics(
          TestKeys.adminProfileHeader,
          const CenteredTitleBar(
            key: TestKeys.adminProfileHeader,
            title: 'Settings',
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _loadSettings,
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SurfaceCard(
                        child: Row(
                          children: [
                            EditableProfileAvatar(fullName: name, radius: 22),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    email,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(
                                          color: AppColors.textSecondary,
                                        ),
                                  ),
                                  if (contactNumber.isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.phone_outlined,
                                          size: 13,
                                          color: AppColors.textTertiary,
                                        ),
                                        const SizedBox(width: 4),
                                        Text(
                                          contactNumber,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodySmall
                                              ?.copyWith(
                                                color: AppColors.textTertiary,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      // The one primary action on this screen, so it is the one
                      // filled button: brand red, matching every other primary in
                      // the app. It used to be a teal outline, which read as a
                      // second Sign Out (the only other full-width button here) in
                      // a colour the rest of the app never uses for a button.
                      SizedBox(
                        width: double.infinity,
                        child: TestKeys.semantics(
                          TestKeys.adminProfileAnalytics,
                          FilledButton(
                            key: TestKeys.adminProfileAnalytics,
                            onPressed: () => context.push('/admin/analytics'),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size.fromHeight(52),
                              shape: const RoundedRectangleBorder(
                                borderRadius: BorderRadius.all(AppRadii.sm),
                              ),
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
                            label: 'Cutoff Time',
                            subtitle: cutoffSubtitle,
                            testKey: TestKeys.adminProfileCutoffTime,
                            onTap: _editCutoffTime,
                          ),
                          _SettingsItem(
                            icon: Icons.inventory_2_outlined,
                            label: 'Daily Capacity',
                            subtitle: capacitySubtitle,
                            testKey: TestKeys.adminProfileCapacity,
                            onTap: _showCapacityDialog,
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
                            label: 'Delivery Fee',
                            subtitle: deliveryFeeSubtitle,
                            testKey: TestKeys.adminProfileDeliveryFee,
                            onTap: _editDeliveryFee,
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
                            label: 'Push Preferences',
                            testKey: TestKeys.adminProfilePushPreferences,
                            onTap: () =>
                                context.push('/notification-preferences'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      _SettingsLabel(label: 'Data & Export'),
                      const SizedBox(height: 8),
                      _SettingsGroup(
                        items: [
                          _SettingsItem(
                            icon: _exportingCsv
                                ? Icons.hourglass_top_rounded
                                : Icons.download_rounded,
                            label: 'Export All Data',
                            subtitle: _exportingCsv
                                ? 'Exporting…'
                                : 'All orders as CSV',
                            testKey: TestKeys.adminProfileExport,
                            onTap: _exportingCsv ? () {} : _exportCsv,
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      const EmailVerificationBanner(
                        margin: EdgeInsets.only(bottom: 14),
                      ),
                      _SettingsLabel(label: 'Account'),
                      const SizedBox(height: 8),
                      _SettingsGroup(
                        items: [
                          _SettingsItem(
                            icon: Icons.person_outline_rounded,
                            label: 'Edit Profile',
                            testKey: TestKeys.adminProfileEditProfile,
                            onTap: () => context.push('/account/edit-profile'),
                          ),
                          _SettingsItem(
                            icon: Icons.mail_outline_rounded,
                            label: 'Change Email',
                            testKey: TestKeys.adminProfileChangeEmail,
                            onTap: () => context.push('/account/change-email'),
                          ),
                          _SettingsItem(
                            icon: Icons.lock_outline_rounded,
                            label: 'Change Password',
                            testKey: TestKeys.adminProfileChangePassword,
                            onTap: () =>
                                context.push('/account/change-password'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      // The shared support routes are declared reachable from every
                      // role's profile in app.dart; the admin profile linked none of
                      // them, which left Privacy Policy with no entry point at all.
                      // Same group, same order and same labels as the member profile.
                      _SettingsLabel(label: 'Support & Info'),
                      const SizedBox(height: 8),
                      _SettingsGroup(
                        items: [
                          _SettingsItem(
                            icon: Icons.help_outline_rounded,
                            label: 'Help & FAQs',
                            testKey: TestKeys.adminProfileHelpFaqs,
                            onTap: () => context.push('/help-faqs'),
                          ),
                          _SettingsItem(
                            icon: Icons.content_paste_search_outlined,
                            label: 'Delivery Guidelines',
                            testKey: TestKeys.adminProfileDeliveryGuidelines,
                            onTap: () => context.push('/delivery-guidelines'),
                          ),
                          _SettingsItem(
                            icon: Icons.forum_outlined,
                            label: 'Contact Support',
                            testKey: TestKeys.adminProfileContactSupport,
                            onTap: () => context.push('/contact-support'),
                          ),
                          _SettingsItem(
                            icon: Icons.description_outlined,
                            label: 'Terms of Service',
                            testKey: TestKeys.adminProfileTermsOfService,
                            onTap: () => context.push('/terms-of-service'),
                          ),
                          _SettingsItem(
                            icon: Icons.shield_outlined,
                            label: 'Privacy Policy',
                            testKey: TestKeys.adminProfilePrivacyPolicy,
                            onTap: () => context.push('/privacy-policy'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      const DeveloperModeTile(),
                      const SizedBox(height: 18),
                      const AppVersionLabel(),
                      const SizedBox(height: 18),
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
                          child: const Text('Sign Out'),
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
  }

  static Future<void> _logout(BuildContext context, WidgetRef ref) async {
    final confirmed = await showAppConfirmationDialog(
      context: context,
      title: 'Sign Out',
      message: 'Do you want to sign out of the admin app?',
      confirmLabel: 'Sign Out',
      destructive: true,
    );
    if (confirmed && context.mounted) {
      ref.read(sessionProvider.notifier).logout();
    }
  }

  Future<void> _editCutoffTime() async {
    final controller = TextEditingController(
      text: _settings?.cutoffTime ?? '20:00',
    );
    final formKey = GlobalKey<FormState>();
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Booking Cutoff Time'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Bookings placed after the cutoff are deferred to the next available delivery day. Enter a 24-hour time (HH:mm), Philippine time.',
                style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              TestKeys.semantics(
                TestKeys.adminProfileCutoffField,
                TextFormField(
                  key: TestKeys.adminProfileCutoffField,
                  controller: controller,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Cutoff time',
                    hintText: '20:00',
                  ),
                  validator: (v) {
                    final value = (v ?? '').trim();
                    final match = RegExp(
                      r'^([01]\d|2[0-3]):[0-5]\d$',
                    ).hasMatch(value);
                    return match ? null : 'Use 24-hour HH:mm (e.g. 20:00)';
                  },
                ),
              ),
            ],
          ),
        ),
        actions: [
          TestKeys.semantics(
            TestKeys.adminProfileCutoffCancel,
            TextButton(
              key: TestKeys.adminProfileCutoffCancel,
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
          ),
          TestKeys.semantics(
            TestKeys.adminProfileCutoffSave,
            FilledButton(
              key: TestKeys.adminProfileCutoffSave,
              onPressed: () {
                if (formKey.currentState!.validate()) {
                  Navigator.of(ctx).pop(controller.text.trim());
                }
              },
              child: const Text('Save'),
            ),
          ),
        ],
      ),
    );

    if (saved == null || !mounted) return;
    await _saveSettings(cutoffTime: saved, successLabel: 'Cutoff time updated');
  }

  Future<void> _editDeliveryFee() async {
    final controller = TextEditingController(
      text: _settings?.deliveryFeePhp.toStringAsFixed(0) ?? '100',
    );
    final formKey = GlobalKey<FormState>();
    final saved = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delivery Fee'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Flat fee; COD paid by recipient',
                style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              TestKeys.semantics(
                TestKeys.adminProfileFeeField,
                TextFormField(
                  key: TestKeys.adminProfileFeeField,
                  controller: controller,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'Delivery fee',
                    prefixText: 'PHP ',
                  ),
                  validator: (v) {
                    final n = int.tryParse(v ?? '');
                    if (n == null || n < 0) return 'Enter a valid amount';
                    if (n > 100000) return 'Value too large';
                    return null;
                  },
                ),
              ),
            ],
          ),
        ),
        actions: [
          TestKeys.semantics(
            TestKeys.adminProfileFeeCancel,
            TextButton(
              key: TestKeys.adminProfileFeeCancel,
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
          ),
          TestKeys.semantics(
            TestKeys.adminProfileFeeSave,
            FilledButton(
              key: TestKeys.adminProfileFeeSave,
              onPressed: () {
                if (formKey.currentState!.validate()) {
                  Navigator.of(ctx).pop(int.parse(controller.text));
                }
              },
              child: const Text('Save'),
            ),
          ),
        ],
      ),
    );

    if (saved == null || !mounted) return;
    await _saveSettings(
      deliveryFeePhp: saved,
      successLabel: 'Delivery fee updated to PHP $saved',
    );
  }

  Future<void> _saveSettings({
    int? deliveryFeePhp,
    String? cutoffTime,
    required String successLabel,
  }) async {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null) return;
    try {
      final updated = await ref
          .read(backendRepositoryProvider)
          .updateBusinessSettings(
            token,
            deliveryFeePhp: deliveryFeePhp,
            cutoffTime: cutoffTime,
          );
      if (!mounted) return;
      setState(() {
        _settings = updated;
        _currentCapacity = updated.dailyCapacity;
      });
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(successLabel)));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(describeError(ref, e))));
      }
    }
  }

  static String _formatCutoff(String raw) {
    final parts = raw.split(':');
    if (parts.length != 2) return raw;
    final hour = int.tryParse(parts[0]);
    final minute = parts[1];
    if (hour == null) return raw;
    final period = hour >= 12 ? 'PM' : 'AM';
    final hour12 = hour % 12 == 0 ? 12 : hour % 12;
    return '$hour12:$minute $period';
  }
}

class _CapacityDialog extends StatefulWidget {
  const _CapacityDialog({required this.controller});

  final TextEditingController controller;

  @override
  State<_CapacityDialog> createState() => _CapacityDialogState();
}

class _CapacityDialogState extends State<_CapacityDialog> {
  final _formKey = GlobalKey<FormState>();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Daily Capacity'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 16),
            TestKeys.semantics(
              TestKeys.adminProfileCapacityField,
              TextFormField(
                key: TestKeys.adminProfileCapacityField,
                controller: widget.controller,
                autofocus: true,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Max stops / day',
                  suffixText: 'stops',
                ),
                validator: (v) {
                  final n = int.tryParse(v ?? '');
                  if (n == null || n < 1) return 'Enter a number ≥ 1';
                  if (n > 9999) return 'Value too large';
                  return null;
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TestKeys.semantics(
          TestKeys.adminProfileCapacityCancel,
          TextButton(
            key: TestKeys.adminProfileCapacityCancel,
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
        ),
        TestKeys.semantics(
          TestKeys.adminProfileCapacitySave,
          FilledButton(
            key: TestKeys.adminProfileCapacitySave,
            onPressed: () {
              if (_formKey.currentState!.validate()) {
                Navigator.of(context).pop(int.parse(widget.controller.text));
              }
            },
            child: const Text('Save'),
          ),
        ),
      ],
    );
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

/// The icon accent rule for this screen: there isn't one, deliberately.
///
/// Every row here is the same thing — a tap that opens a settings surface —
/// so nothing distinguishes one from another and the accent is uniform
/// neutral. The rows used to mix `primary`, `teal` and the neutral default
/// with no rule behind the split, which read as a status the row did not have.
/// Colour on this screen is reserved for state, not for decoration.
class _SettingsItem {
  const _SettingsItem({
    required this.icon,
    required this.label,
    required this.testKey,
    required this.onTap,
    this.subtitle,
  });

  final IconData icon;
  final String label;
  final String? subtitle;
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
                decoration: const BoxDecoration(
                  color: AppColors.surfaceAlt,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  item.icon,
                  size: 18,
                  color: AppColors.textSecondary,
                ),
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
