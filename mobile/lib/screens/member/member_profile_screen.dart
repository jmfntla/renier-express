import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../config/design_tokens.dart';
import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../utils/philippine_time.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/app_version_label.dart';
import '../../widgets/developer_mode_tile.dart';
import '../../widgets/download_my_data.dart';
import '../../widgets/email_verification_banner.dart';
import '../../widgets/profile_avatar.dart';

class MemberProfileScreen extends ConsumerStatefulWidget {
  const MemberProfileScreen({super.key});

  @override
  ConsumerState<MemberProfileScreen> createState() =>
      _MemberProfileScreenState();
}

class _MemberProfileScreenState extends ConsumerState<MemberProfileScreen>
    with DownloadMyDataMixin<MemberProfileScreen> {
  late Future<List<BookingSummary>> _bookingsFuture;

  @override
  void initState() {
    super.initState();
    _bookingsFuture = _loadBookings();
  }

  Future<List<BookingSummary>> _loadBookings({bool forceRefresh = false}) {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return Future.value(const []);
    }
    return ref
        .read(backendRepositoryProvider)
        .memberBookings(token, forceRefresh: forceRefresh)
        .then((page) => page.items);
  }

  Future<void> _refresh() async {
    final future = _loadBookings(forceRefresh: true);
    if (!mounted) {
      return;
    }
    setState(() {
      _bookingsFuture = future;
    });
    await future;
  }

  Future<void> _logout() async {
    final confirmed = await showAppConfirmationDialog(
      context: context,
      title: 'Sign Out',
      message: 'Do you want to sign out of the member app?',
      confirmLabel: 'Sign Out',
      destructive: true,
    );
    if (confirmed && mounted) {
      ref.read(sessionProvider.notifier).logout();
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final fullName = session?.fullName ?? 'Member';
    final email = session?.email ?? '';
    final contactNumber = session?.contactNumber ?? '';
    final registrationStatus =
        session?.registrationStatus ?? RegistrationStatus.pending;
    final isApproved = registrationStatus == RegistrationStatus.approved;
    // Mirrors the router's pending allow-list (app.dart, the
    // RegistrationStatus.pending branch of the redirect): a pending account
    // may only reach /member and /member/profile, so /member/saved-addresses
    // would bounce it back to the Registration Submitted screen with no
    // message. Offer the link only once the router will let the tap through.
    final canOpenSavedAddresses =
        registrationStatus != RegistrationStatus.pending;
    final memberSince = _memberSinceLabel(session?.createdAt);

    return FutureBuilder<List<BookingSummary>>(
      future: _bookingsFuture,
      builder: (context, snapshot) {
        final bookings = snapshot.data ?? const <BookingSummary>[];
        final totalBookings = bookings.length;
        final completedBookings = bookings
            .where((item) => item.status == 'delivered')
            .length;
        final activeBookings = bookings
            .where((item) => !_isClosed(item.status))
            .length;

        return Column(
          children: [
            TestKeys.semantics(
              TestKeys.memberProfileHeader,
              const CenteredTitleBar(
                key: TestKeys.memberProfileHeader,
                title: 'Profile',
              ),
            ),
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
                          const SizedBox(height: 8),
                          Center(
                            child: Column(
                              children: [
                                EditableProfileAvatar(fullName: fullName),
                                const SizedBox(height: 14),
                                Text(
                                  fullName,
                                  style: Theme.of(context).textTheme.titleLarge
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      email,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(
                                            color: AppColors.textSecondary,
                                          ),
                                    ),
                                    if (isApproved) ...[
                                      const SizedBox(width: 6),
                                      const Icon(
                                        Icons.verified_rounded,
                                        size: 16,
                                        color: AppStatusColors.success,
                                      ),
                                    ],
                                  ],
                                ),
                                if (contactNumber.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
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
                                              color: AppColors.textSecondary,
                                            ),
                                      ),
                                    ],
                                  ),
                                ],
                                const SizedBox(height: 4),
                                Text(
                                  memberSince,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: AppColors.textSecondary,
                                      ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 20),
                          SurfaceCard(
                            tint: isApproved
                                ? AppStatusColors.successTint
                                : AppStatusColors.warningTint,
                            borderColor: isApproved
                                ? AppStatusColors.successTint
                                : AppStatusColors.warningTint,
                            child: Row(
                              children: [
                                IconTile(
                                  icon: isApproved
                                      ? Icons.check_circle_outline_rounded
                                      : Icons.schedule_rounded,
                                  size: 36,
                                  background: AppColors.surface,
                                  color: isApproved
                                      ? AppStatusColors.success
                                      : AppStatusColors.warning,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        isApproved
                                            ? 'Verified DCPH Member'
                                            : 'Account Pending Verification',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleSmall
                                            ?.copyWith(
                                              color: isApproved
                                                  ? AppStatusColors.success
                                                  : AppStatusColors.warning,
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        isApproved
                                            ? 'Your account is active'
                                            : 'Booking access unlocks after admin approval.',
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color: isApproved
                                                  ? AppStatusColors.success
                                                  : AppStatusColors.warning,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 18),
                          SurfaceCard(
                            padding: EdgeInsets.zero,
                            child: Row(
                              children: [
                                Expanded(
                                  child: _ProfileStat(
                                    icon: Icons.inventory_2_outlined,
                                    iconColor: AppColors.primary,
                                    value: totalBookings.toString(),
                                    label: 'Total Bookings',
                                  ),
                                ),
                                const _VerticalDivider(),
                                Expanded(
                                  child: _ProfileStat(
                                    icon: Icons.check_rounded,
                                    iconColor: AppStatusColors.success,
                                    value: completedBookings.toString(),
                                    label: 'Completed',
                                  ),
                                ),
                                const _VerticalDivider(),
                                Expanded(
                                  child: _ProfileStat(
                                    icon: Icons.hourglass_top_rounded,
                                    iconColor: AppStatusColors.inProgress,
                                    value: activeBookings.toString(),
                                    label: 'Active',
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 22),
                          const EmailVerificationBanner(
                            margin: EdgeInsets.only(bottom: 22),
                          ),
                          Text(
                            'Account Settings',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(
                                  color: AppColors.textPrimary,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          const SizedBox(height: 10),
                          _SettingsGroup(
                            items: [
                              _SettingsItem(
                                icon: Icons.person_outline_rounded,
                                label: 'Edit Profile',
                                testKey: TestKeys.memberProfileEditProfile,
                                onTap: () =>
                                    context.push('/account/edit-profile'),
                              ),
                              if (canOpenSavedAddresses)
                                _SettingsItem(
                                  icon: Icons.location_on_rounded,
                                  label: 'Saved Addresses',
                                  testKey: TestKeys.memberProfileSavedAddresses,
                                  onTap: () =>
                                      context.push('/member/saved-addresses'),
                                ),
                              _SettingsItem(
                                icon: Icons.mail_outline_rounded,
                                label: 'Change Email',
                                testKey: TestKeys.memberProfileChangeEmail,
                                onTap: () =>
                                    context.push('/account/change-email'),
                              ),
                              _SettingsItem(
                                icon: Icons.lock_outline_rounded,
                                label: 'Change Password',
                                testKey: TestKeys.memberProfileChangePassword,
                                onTap: () =>
                                    context.push('/account/change-password'),
                              ),
                              _SettingsItem(
                                icon: Icons.notifications_none_rounded,
                                label: 'Notification Preferences',
                                testKey:
                                    TestKeys.memberProfilePushNotifications,
                                onTap: () =>
                                    context.push('/notification-preferences'),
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
                                testKey: TestKeys.memberProfileDeleteAccount,
                                onTap: () =>
                                    context.push('/account/delete-account'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 18),
                          Text(
                            'Support & Info',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(
                                  color: AppColors.textPrimary,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          const SizedBox(height: 10),
                          _SettingsGroup(
                            items: [
                              _SettingsItem(
                                icon: Icons.help_outline_rounded,
                                label: 'Help & FAQs',
                                testKey: TestKeys.memberProfileHelpFaqs,
                                onTap: () => context.push('/help-faqs'),
                              ),
                              _SettingsItem(
                                icon: Icons.content_paste_search_rounded,
                                label: 'Delivery Guidelines',
                                testKey:
                                    TestKeys.memberProfileDeliveryGuidelines,
                                onTap: () =>
                                    context.push('/delivery-guidelines'),
                              ),
                              _SettingsItem(
                                icon: Icons.forum_rounded,
                                label: 'Contact Support',
                                testKey: TestKeys.memberProfileContactSupport,
                                onTap: () => context.push('/contact-support'),
                              ),
                              _SettingsItem(
                                icon: Icons.description_rounded,
                                label: 'Terms of Service',
                                testKey: TestKeys.memberProfileTermsOfService,
                                onTap: () => context.push('/terms-of-service'),
                              ),
                              _SettingsItem(
                                icon: Icons.shield_rounded,
                                label: 'Privacy Policy',
                                testKey: TestKeys.memberProfilePrivacyPolicy,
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
                            TestKeys.memberProfileLogout,
                            OutlinedButton(
                              key: TestKeys.memberProfileLogout,
                              onPressed: _logout,
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size.fromHeight(52),
                                foregroundColor: AppColors.primary,
                                side: const BorderSide(
                                  color: AppColors.primary,
                                ),
                                shape: const RoundedRectangleBorder(
                                  borderRadius: BorderRadius.all(AppRadii.sm),
                                ),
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
      },
    );
  }

  bool _isClosed(String status) =>
      const {'delivered', 'cancelled', 'returned_to_sender'}.contains(status);

  String _memberSinceLabel(String? raw) {
    if (parsePhilippineDisplayDateTime(raw) == null) {
      return 'Active member account';
    }
    return 'Member since ${formatPhilippineRaw(raw, 'MMMM yyyy')}';
  }
}

class _ProfileStat extends StatelessWidget {
  const _ProfileStat({
    required this.icon,
    required this.iconColor,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final Color iconColor;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      child: Column(
        children: [
          Icon(icon, color: iconColor, size: 18),
          const SizedBox(height: 8),
          Text(
            value,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: iconColor,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _VerticalDivider extends StatelessWidget {
  const _VerticalDivider();

  @override
  Widget build(BuildContext context) {
    return Container(width: 1, height: 72, color: AppColors.border);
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
    this.destructive = false,
    this.isLoading = false,
    required this.icon,
    required this.label,
    required this.testKey,
    required this.onTap,
  });

  final bool destructive;
  final bool isLoading;
  final IconData icon;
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
        onTap: item.isLoading ? null : item.onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
                child: Text(
                  item.label,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: item.destructive
                        ? AppStatusColors.error
                        : AppColors.textPrimary,
                  ),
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
