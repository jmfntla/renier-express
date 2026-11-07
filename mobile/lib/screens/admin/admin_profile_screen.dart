import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../config/design_tokens.dart';
import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../utils/error_messages.dart';
import '../../utils/philippine_time.dart';
import '../../services/file_share.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/email_verification_banner.dart';
import '../../widgets/app_version_label.dart';
import '../../widgets/developer_mode_tile.dart';
import '../../widgets/download_my_data.dart';
import '../../widgets/profile_avatar.dart';

class AdminProfileScreen extends ConsumerStatefulWidget {
  const AdminProfileScreen({super.key});

  @override
  ConsumerState<AdminProfileScreen> createState() => _AdminProfileScreenState();
}

class _AdminProfileScreenState extends ConsumerState<AdminProfileScreen>
    with DownloadMyDataMixin<AdminProfileScreen> {
  int? _currentCapacity;
  bool _loadingCapacity = false;
  bool _exportingCsv = false;
  BusinessSettings? _settings;
  bool? _retentionEnabled;
  bool _retentionUnavailable = false;

  @override
  void initState() {
    super.initState();
    _loadSettings();
    _loadRetention();
  }

  Future<void> _loadRetention() async {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null) return;
    try {
      final retention = await ref.read(backendRepositoryProvider).adminRetention(token);
      if (mounted) {
        setState(() {
          _retentionEnabled = retention.enabled;
          _retentionUnavailable = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _retentionUnavailable = true);
    }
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
          SnackBar(content: Text('Daily booking limit set to $confirmed.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'We couldn\'t save the daily booking limit. Try again.',
            ),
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
      // No range: the button exports every booking.
      // It used to ask for the last 30 days of preferred delivery dates, which
      // for a service people book ahead meant the file was usually empty.
      final csv = await ref
          .read(backendRepositoryProvider)
          .exportOrdersCsv(token);
      final lines = _csvBookingCount(csv);
      if (!mounted) return;
      // The export is done; don't leave "Exporting..." behind the dialog.
      setState(() => _exportingCsv = false);
      await showDialog<void>(
        context: context,
        builder: (ctx) => _ExportReadyDialog(
          csv: csv,
          rowCount: lines,
          fileName:
              'renier-bookings-all-${philippineDateKey(philippineToday())}.csv',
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
        ? 'Loading...'
        : _currentCapacity != null
        ? '$_currentCapacity bookings per delivery date'
        : '150 bookings per delivery date';
    final cutoffSubtitle = _settings == null
        ? (_loadingCapacity ? 'Loading...' : '8:00 PM (Philippine time)')
        : '${_formatCutoff(_settings!.cutoffTime)} (Philippine time)';
    final deliveryFeeSubtitle = _settings == null
        ? (_loadingCapacity ? 'Loading...' : 'PHP 100 per delivery')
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
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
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
                                          Icons.phone_rounded,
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
                            child: const Text('Open reports'),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      _SettingsLabel(label: 'Batch settings'),
                      const SizedBox(height: 8),
                      _SettingsGroup(
                        items: [
                          _SettingsItem(
                            icon: Icons.auto_delete_outlined,
                            label: 'Data retention',
                            subtitle: _retentionUnavailable
                                ? 'Unavailable'
                                : _retentionEnabled == null
                                    ? 'Loading...'
                                    : (_retentionEnabled! ? 'On' : 'Off'),
                            testKey: TestKeys.adminProfileRetention,
                            onTap: () async {
                              await context.push('/admin/data-retention');
                              if (mounted) await _loadRetention();
                            },
                          ),
                          _SettingsItem(
                            icon: Icons.access_time_rounded,
                            label: 'Booking cutoff time',
                            subtitle: cutoffSubtitle,
                            testKey: TestKeys.adminProfileCutoffTime,
                            onTap: _editCutoffTime,
                          ),
                          _SettingsItem(
                            icon: Icons.inventory_2_outlined,
                            label: 'Daily booking limit',
                            subtitle: capacitySubtitle,
                            testKey: TestKeys.adminProfileCapacity,
                            onTap: _showCapacityDialog,
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      _SettingsLabel(label: 'Business settings'),
                      const SizedBox(height: 8),
                      _SettingsGroup(
                        items: [
                          _SettingsItem(
                            icon: Icons.paid_rounded,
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
                            label: 'Notification settings',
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
                            label: 'Export bookings',
                            subtitle: _exportingCsv
                                ? 'Exporting...'
                                : 'Every booking as a spreadsheet (CSV) file',
                            testKey: TestKeys.adminProfileExport,
                            onTap: _exportingCsv ? () {} : _exportCsv,
                          ),
                          _SettingsItem(
                            icon: Icons.person_remove_outlined,
                            label: 'Deletion requests',
                            testKey: TestKeys.adminProfileDeletionRequests,
                            onTap: () =>
                                context.push('/admin/deletion-requests'),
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
                          _SettingsItem(
                            icon: Icons.download_outlined,
                            label: 'Download my data',
                            testKey: TestKeys.downloadMyData,
                            isLoading: downloadingMyData,
                            onTap: downloadMyData,
                          ),
                          _SettingsItem(
                            icon: Icons.delete_outline_rounded,
                            destructive: true,
                            label: 'Delete account',
                            testKey: TestKeys.adminProfileDeleteAccount,
                            onTap: () =>
                                context.push('/account/delete-account'),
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
                            icon: Icons.content_paste_search_rounded,
                            label: 'Delivery Guidelines',
                            testKey: TestKeys.adminProfileDeliveryGuidelines,
                            onTap: () => context.push('/delivery-guidelines'),
                          ),
                          _SettingsItem(
                            icon: Icons.forum_rounded,
                            label: 'Contact Support',
                            testKey: TestKeys.adminProfileContactSupport,
                            onTap: () => context.push('/contact-support'),
                          ),
                          _SettingsItem(
                            icon: Icons.description_rounded,
                            label: 'Terms of Service',
                            testKey: TestKeys.adminProfileTermsOfService,
                            onTap: () => context.push('/terms-of-service'),
                          ),
                          _SettingsItem(
                            icon: Icons.shield_rounded,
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
                            minimumSize: const Size.fromHeight(52),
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
    final parts = (_settings?.cutoffTime ?? '20:00').split(':');
    var selected = TimeOfDay(
      hour: int.parse(parts[0]),
      minute: int.parse(parts[1]),
    );
    final formKey = GlobalKey<FormState>();
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Booking cutoff time'),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "Bookings made at or after this time can't be picked up tomorrow; the earliest pickup becomes the day after. Same-day requests close at this time.",
                  style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 16),
                TestKeys.semantics(
                  TestKeys.adminProfileCutoffField,
                  ListTile(
                    key: TestKeys.adminProfileCutoffField,
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      '${_formatCutoff('${selected.hour.toString().padLeft(2, '0')}:${selected.minute.toString().padLeft(2, '0')}')} (Philippine time)',
                    ),
                    trailing: const Icon(Icons.access_time_rounded),
                    onTap: () async {
                      final picked = await showTimePicker(
                        context: ctx,
                        initialTime: selected,
                      );
                      if (picked != null && ctx.mounted) {
                        setDialogState(() => selected = picked);
                      }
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
                    Navigator.of(ctx).pop(
                      '${selected.hour.toString().padLeft(2, '0')}:${selected.minute.toString().padLeft(2, '0')}',
                    );
                  }
                },
                child: const Text('Save'),
              ),
            ),
          ],
        ),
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
                'Flat fee. Cash on delivery (COD) items are paid by the recipient. Applies to bookings made after you save. Existing bookings keep their fee.',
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
                  decoration: InputDecoration(
                    labelStyle: fieldLabelStyle(ctx),
                    labelText: 'Delivery fee',
                    prefixText: 'PHP ',
                  ),
                  validator: (v) {
                    final n = int.tryParse(v ?? '');
                    if (n == null || n < 0) {
                      return 'Enter an amount in pesos, like 100.';
                    }
                    if (n > 100000) {
                      return 'Enter a delivery fee of at most 100000 pesos.';
                    }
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
      title: const Text('Daily booking limit'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              "The most bookings the whole operation accepts for one delivery date. Cancelled bookings don't count. When a date is full, new bookings for that date are refused. When booking predictions are on, the limit in use can be lower.",
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),
            TestKeys.semantics(
              TestKeys.adminProfileCapacityField,
              TextFormField(
                key: TestKeys.adminProfileCapacityField,
                controller: widget.controller,
                autofocus: true,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: InputDecoration(
                  labelStyle: fieldLabelStyle(context),
                  labelText: 'Bookings per delivery date',
                  suffixText: 'bookings',
                ),
                validator: (v) {
                  final n = int.tryParse(v ?? '');
                  if (n == null || n < 1) return 'Enter at least 1 booking.';
                  if (n > 9999) {
                    return 'Enter at most 9999 bookings per delivery date.';
                  }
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
      style: Theme.of(context).textTheme.titleMedium?.copyWith(
        color: AppColors.textPrimary,
        fontWeight: FontWeight.w700,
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
    this.destructive = false,
    this.isLoading = false,
    required this.icon,
    required this.label,
    required this.testKey,
    required this.onTap,
    this.subtitle,
  });

  final bool destructive;
  final bool isLoading;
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
        onTap: item.isLoading ? null : item.onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
          child: Row(
            children: [
              IconTile(
                icon: item.icon,
                color: item.destructive
                    ? AppStatusColors.error
                    : AppColors.textPrimary,
                background: item.destructive
                    ? AppStatusColors.errorTint
                    : AppColors.surfaceAlt,
                size: 36,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.label,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: item.destructive
                            ? AppStatusColors.error
                            : AppColors.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (item.subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        item.subtitle!,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (item.isLoading)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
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

int _csvBookingCount(String csv) {
  if (csv.isEmpty) return 0;
  var quoted = false;
  var separators = 0;
  for (var i = 0; i < csv.length; i++) {
    if (csv[i] == '"') {
      if (quoted && i + 1 < csv.length && csv[i + 1] == '"') {
        i++;
      } else {
        quoted = !quoted;
      }
    } else if (csv[i] == '\n' && !quoted) {
      separators++;
    }
  }
  return separators - (csv.endsWith('\n') ? 1 : 0);
}

class _ExportReadyDialog extends ConsumerWidget {
  const _ExportReadyDialog({
    required this.csv,
    required this.rowCount,
    required this.fileName,
  });
  final String csv;
  final int rowCount;
  final String fileName;

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: csv));
    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    Navigator.of(context).pop();
    messenger?.showSnackBar(
      const SnackBar(
        content: Text('Data copied. Paste it into a spreadsheet.'),
      ),
    );
  }

  Future<void> _share(BuildContext context, WidgetRef ref) async {
    try {
      final outcome = await ref
          .read(fileSharerProvider)
          .shareText(fileName: fileName, contents: csv, mimeType: 'text/csv');
      if (!context.mounted) return;
      if (outcome == FileShareOutcome.shared) {
        ScaffoldMessenger.maybeOf(
          context,
        )?.showSnackBar(const SnackBar(content: Text('File shared.')));
      }
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(
          content: Text(
            "We couldn't open the share options. Try Copy data instead.",
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AlertDialog(
      title: const Text('Export ready'),
      content: Text(
        '${rowCount == 0 ? 'No bookings' : '$rowCount bookings'}, every date and status, including cancelled.${rowCount == 0 ? '' : ' CSV is a spreadsheet file that opens in Excel or Google Sheets.'}',
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
      ),
      // Stacked on a phone: keep Share file on top, Close at the bottom.
      actionsOverflowDirection: VerticalDirection.up,
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
        if (rowCount > 0) ...[
          TextButton(
            onPressed: () => _copy(context),
            child: const Text('Copy data'),
          ),
          FilledButton(
            onPressed: () => _share(context, ref),
            child: const Text('Share file'),
          ),
        ],
      ],
    );
  }
}
