import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../config/design_tokens.dart';
import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../utils/coverage_zone.dart';
import '../../utils/error_messages.dart';
import '../../utils/philippine_time.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/email_verification_banner.dart';
import '../../widgets/app_version_label.dart';
import '../../widgets/developer_mode_tile.dart';
import '../../widgets/download_my_data.dart';
import '../../widgets/profile_avatar.dart';

class RiderProfileScreen extends ConsumerStatefulWidget {
  const RiderProfileScreen({super.key});

  @override
  ConsumerState<RiderProfileScreen> createState() => _RiderProfileScreenState();
}

class _RiderProfileScreenState extends ConsumerState<RiderProfileScreen>
    with DownloadMyDataMixin<RiderProfileScreen> {
  int _commissionPerDeliveryPhp = 50;
  late Future<RiderDeliveryHistory> _historyFuture;
  late Future<RiderProfileSummary> _profileFuture;
  bool _zonesExpanded = false;
  bool? _isAvailable; // null until first profile load
  bool _availabilityUpdating = false;

  @override
  void initState() {
    super.initState();
    _historyFuture = _loadHistory();
    _profileFuture = _loadProfile();
    _profileFuture.then((profile) {
      if (mounted && _isAvailable == null) {
        setState(() => _isAvailable = profile.isAvailable);
      }
    }, onError: (_) {});
    _loadCommission();
  }

  Future<void> _loadCommission() async {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return;
    }
    try {
      final settings = await ref
          .read(backendRepositoryProvider)
          .businessSettings(token);
      if (mounted) {
        setState(
          () => _commissionPerDeliveryPhp = settings.riderCommissionPhp.round(),
        );
      }
    } catch (_) {
      // Fall back to the default commission if settings cannot be loaded.
    }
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

  Future<RiderProfileSummary> _loadProfile({bool forceRefresh = false}) {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return Future.value(
        const RiderProfileSummary(
          id: '',
          profileId: '',
          coverageZone: [],
          isAvailable: true,
        ),
      );
    }
    return ref
        .read(backendRepositoryProvider)
        .riderProfile(token, forceRefresh: forceRefresh);
  }

  Future<void> _refresh() async {
    final historyFuture = _loadHistory(forceRefresh: true);
    final profileFuture = _loadProfile(forceRefresh: true);
    if (!mounted) {
      return;
    }
    setState(() {
      _historyFuture = historyFuture;
      _profileFuture = profileFuture;
    });
    profileFuture.then((profile) {
      if (mounted) setState(() => _isAvailable = profile.isAvailable);
    }, onError: (_) {});
    await Future.wait([historyFuture, profileFuture]);
  }

  // The FutureBuilders already render a failed reload as the error card, so the
  // retry button only has to start one. Awaiting it here would rethrow that
  // same failure out of the button as an uncaught async error.
  void _retry() {
    _refresh().ignore();
  }

  Future<void> _setAvailability(bool value) async {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) return;

    final previous = _isAvailable;
    setState(() {
      _isAvailable = value;
      _availabilityUpdating = true;
    });

    try {
      await ref
          .read(backendRepositoryProvider)
          .setRiderAvailability(token, value);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isAvailable = previous;
        _availabilityUpdating = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(describeError(ref, e)),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (mounted) setState(() => _availabilityUpdating = false);
  }

  Future<void> _logout() async {
    final confirmed = await showAppConfirmationDialog(
      context: context,
      title: 'Sign Out',
      message: 'Do you want to sign out of the rider app?',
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
    final fullName = session?.fullName ?? 'Rider User';
    final email = session?.email ?? 'rider@renierexpress.com';
    final contactNumber = session?.contactNumber ?? '+63 912 111 2222';
    final riderSince = _memberSinceLabel(session?.createdAt);

    return FutureBuilder<RiderProfileSummary>(
      future: _profileFuture,
      builder: (context, profileSnapshot) {
        final riderProfile =
            profileSnapshot.data ??
            const RiderProfileSummary(
              id: '',
              profileId: '',
              coverageZone: [],
              isAvailable: true,
            );
        return FutureBuilder<RiderDeliveryHistory>(
          future: _historyFuture,
          builder: (context, historySnapshot) {
            final history =
                historySnapshot.data ??
                const RiderDeliveryHistory(
                  total: 0,
                  completed: 0,
                  failed: 0,
                  deliveries: [],
                );
            // The payload carries raw zone ids (`makati`, `north_metro`), so
            // map them through the shared label table rather than painting the
            // identifier into the chip.
            final coverageZones = riderProfile.coverageZone.isEmpty
                ? const ['No coverage assigned']
                : riderProfile.coverageZone.map(coverageZoneLabel).toList();

            final isLoading =
                profileSnapshot.connectionState == ConnectionState.waiting ||
                historySnapshot.connectionState == ConnectionState.waiting;
            final errorMessage = profileSnapshot.hasError
                ? '${profileSnapshot.error}'
                : historySnapshot.hasError
                ? '${historySnapshot.error}'
                : null;

            return Column(
              children: [
                TestKeys.semantics(
                  TestKeys.riderProfileHeader,
                  const CenteredTitleBar(
                    key: TestKeys.riderProfileHeader,
                    title: 'My Profile',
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
                          child: isLoading
                              ? const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 48),
                                  child: Center(
                                    child: CircularProgressIndicator(),
                                  ),
                                )
                              : errorMessage != null
                              ? _buildLoadError(errorMessage)
                              : Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    // ── Profile header card ──────────────────────────────
                                    // Identity on top, contact details full width underneath:
                                    // squeezing the email into the column beside the avatar
                                    // wrapped it mid-address on a 1080px-wide phone.
                                    SurfaceCard(
                                      padding: const EdgeInsets.fromLTRB(
                                        16,
                                        16,
                                        8,
                                        18,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              EditableProfileAvatar(
                                                fullName: fullName,
                                                radius: 32,
                                              ),
                                              const SizedBox(width: 14),
                                              Expanded(
                                                child: Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                        top: 4,
                                                      ),
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Text(
                                                        fullName,
                                                        style: Theme.of(context)
                                                            .textTheme
                                                            .titleLarge
                                                            ?.copyWith(
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w700,
                                                            ),
                                                      ),
                                                      const SizedBox(height: 4),
                                                      Text(
                                                        riderSince,
                                                        style: Theme.of(context)
                                                            .textTheme
                                                            .bodySmall
                                                            ?.copyWith(
                                                              color: AppColors
                                                                  .textTertiary,
                                                            ),
                                                      ),
                                                      const SizedBox(
                                                        height: 10,
                                                      ),
                                                      _RatingPill(
                                                        profile: riderProfile,
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                              // The pen sits with the name it edits instead of
                                              // floating loose in the card's top-left corner.
                                              TestKeys.semantics(
                                                TestKeys.riderProfileEdit,
                                                IconButton(
                                                  key:
                                                      TestKeys.riderProfileEdit,
                                                  onPressed: () => context.push(
                                                    '/account/edit-profile',
                                                  ),
                                                  tooltip: 'Edit profile',
                                                  visualDensity:
                                                      VisualDensity.compact,
                                                  icon: const Icon(
                                                    Icons.edit_rounded,
                                                    size: 20,
                                                    color:
                                                        AppColors.textSecondary,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 16),
                                          const Padding(
                                            padding: EdgeInsets.only(right: 8),
                                            child: Divider(
                                              height: 1,
                                              color: AppColors.border,
                                            ),
                                          ),
                                          const SizedBox(height: 14),
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              right: 8,
                                            ),
                                            child: Column(
                                              children: [
                                                _InfoLine(
                                                  icon: Icons.call_rounded,
                                                  text: contactNumber,
                                                ),
                                                const SizedBox(height: 12),
                                                _InfoLine(
                                                  icon: Icons
                                                      .mail_outline_outlined,
                                                  text: email,
                                                ),
                                                if (riderProfile.vehiclePlate !=
                                                        null &&
                                                    riderProfile
                                                        .vehiclePlate!
                                                        .isNotEmpty) ...[
                                                  const SizedBox(height: 12),
                                                  _InfoLine(
                                                    icon: Icons
                                                        .directions_car_outlined,
                                                    text: riderProfile
                                                        .vehiclePlate!,
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    // ── Availability toggle ───────────────────────────────
                                    _buildAvailabilityCard(),
                                    const SizedBox(height: 14),
                                    // ── Coverage zones card (collapsible) ────────────────
                                    SurfaceCard(
                                      child: Column(
                                        // Stretch so the card spans the same
                                        // width as the cards above rather than
                                        // shrinking to fit its chips.
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          Text(
                                            'Coverage Zones',
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleSmall
                                                ?.copyWith(
                                                  color:
                                                      AppColors.textSecondary,
                                                ),
                                          ),
                                          const SizedBox(height: 10),
                                          Wrap(
                                            spacing: 8,
                                            runSpacing: 8,
                                            children: [
                                              ...(_zonesExpanded
                                                      ? coverageZones
                                                      : coverageZones.take(3))
                                                  .map(
                                                    (zone) => Container(
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal: 8,
                                                            vertical: 4,
                                                          ),
                                                      decoration: BoxDecoration(
                                                        color: AppColors
                                                            .primaryTint,
                                                        borderRadius:
                                                            const BorderRadius.all(
                                                              AppRadii.pill,
                                                            ),
                                                      ),
                                                      child: Text(
                                                        zone,
                                                        style: Theme.of(context)
                                                            .textTheme
                                                            .bodySmall
                                                            ?.copyWith(
                                                              color: AppColors
                                                                  .primary,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w600,
                                                            ),
                                                      ),
                                                    ),
                                                  ),
                                              if (!_zonesExpanded &&
                                                  coverageZones.length > 3)
                                                TestKeys.semantics(
                                                  TestKeys
                                                      .riderProfileZonesExpand,
                                                  GestureDetector(
                                                    key: TestKeys
                                                        .riderProfileZonesExpand,
                                                    onTap: () => setState(
                                                      () =>
                                                          _zonesExpanded = true,
                                                    ),
                                                    child: Container(
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal: 8,
                                                            vertical: 4,
                                                          ),
                                                      decoration: BoxDecoration(
                                                        color: AppColors
                                                            .surfaceAlt,
                                                        borderRadius:
                                                            const BorderRadius.all(
                                                              AppRadii.pill,
                                                            ),
                                                        border: Border.all(
                                                          color: AppColors
                                                              .borderStrong,
                                                        ),
                                                      ),
                                                      child: Text(
                                                        '+${coverageZones.length - 3} more',
                                                        style: Theme.of(context)
                                                            .textTheme
                                                            .bodySmall
                                                            ?.copyWith(
                                                              color: AppColors
                                                                  .primary,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w600,
                                                            ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              if (_zonesExpanded &&
                                                  coverageZones.length > 3)
                                                TestKeys.semantics(
                                                  TestKeys
                                                      .riderProfileZonesCollapse,
                                                  GestureDetector(
                                                    key: TestKeys
                                                        .riderProfileZonesCollapse,
                                                    onTap: () => setState(
                                                      () => _zonesExpanded =
                                                          false,
                                                    ),
                                                    child: Container(
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal: 8,
                                                            vertical: 4,
                                                          ),
                                                      decoration: BoxDecoration(
                                                        color: AppColors
                                                            .surfaceAlt,
                                                        borderRadius:
                                                            const BorderRadius.all(
                                                              AppRadii.pill,
                                                            ),
                                                        border: Border.all(
                                                          color: AppColors
                                                              .borderStrong,
                                                        ),
                                                      ),
                                                      child: Text(
                                                        'Show less',
                                                        style: Theme.of(context)
                                                            .textTheme
                                                            .bodySmall
                                                            ?.copyWith(
                                                              color: AppColors
                                                                  .primary,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w600,
                                                            ),
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 18),
                                    // ── Earnings overview (calendar redesign) ────────────
                                    _EarningsOverview(
                                      deliveries: history.deliveries,
                                      commissionPerDelivery:
                                          _commissionPerDeliveryPhp,
                                    ),
                                    const SizedBox(height: 18),
                                    const EmailVerificationBanner(
                                      margin: EdgeInsets.only(bottom: 18),
                                    ),
                                    // ── Settings ─────────────────────────────────────────
                                    _SettingsGroup(
                                      items: [
                                        _SettingsItem(
                                          icon: Icons.mail_outline_rounded,
                                          iconTint: AppColors.textPrimary,
                                          iconBg: AppColors.surfaceAlt,
                                          label: 'Change Email',
                                          testKey:
                                              TestKeys.riderProfileChangeEmail,
                                          onTap: () => context.push(
                                            '/account/change-email',
                                          ),
                                        ),
                                        _SettingsItem(
                                          icon: Icons.lock_outline_rounded,
                                          iconTint: AppColors.primary,
                                          iconBg: AppColors.primaryTint,
                                          label: 'Change Password',
                                          testKey: TestKeys
                                              .riderProfileChangePassword,
                                          onTap: () => context.push(
                                            '/account/change-password',
                                          ),
                                        ),
                                        _SettingsItem(
                                          icon:
                                              Icons.notifications_none_rounded,
                                          iconTint: AppColors.primary,
                                          iconBg: AppColors.primaryTint,
                                          label: 'Notification Preferences',
                                          testKey: TestKeys
                                              .riderProfilePushNotifications,
                                          onTap: () => context.push(
                                            '/notification-preferences',
                                          ),
                                        ),
                                        _SettingsItem(
                                          icon: Icons.download_outlined,
                                          iconTint: AppColors.primary,
                                          iconBg: AppColors.primaryTint,
                                          label: 'Download my data',
                                          testKey: TestKeys.downloadMyData,
                                          isLoading: downloadingMyData,
                                          onTap: downloadMyData,
                                        ),
                                        _SettingsItem(
                                          icon: Icons.delete_outline_rounded,
                                          iconTint: AppStatusColors.error,
                                          iconBg: AppStatusColors.errorTint,
                                          destructive: true,
                                          label: 'Delete account',
                                          testKey: TestKeys
                                              .riderProfileDeleteAccount,
                                          onTap: () => context.push(
                                            '/account/delete-account',
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 18),
                                    // app.dart declares the four shared support
                                    // routes reachable from every role's
                                    // profile; the rider linked only
                                    // /contact-support, leaving Privacy Policy
                                    // with no entry point. Same group, order
                                    // and labels as the member profile. The
                                    // "Help & Support" row moved in here as
                                    // "Contact Support" — its key and route are
                                    // unchanged.
                                    Text(
                                      'Support & Info',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: AppColors.textSecondary,
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                    const SizedBox(height: 10),
                                    _SettingsGroup(
                                      items: [
                                        _SettingsItem(
                                          icon: Icons.help_outline_rounded,
                                          iconTint: AppColors.textPrimary,
                                          iconBg: AppColors.surfaceAlt,
                                          label: 'Help & FAQs',
                                          testKey:
                                              TestKeys.riderProfileHelpFaqs,
                                          onTap: () =>
                                              context.push('/help-faqs'),
                                        ),
                                        _SettingsItem(
                                          icon: Icons
                                              .content_paste_search_outlined,
                                          iconTint: AppColors.textPrimary,
                                          iconBg: AppColors.surfaceAlt,
                                          label: 'Delivery Guidelines',
                                          testKey: TestKeys
                                              .riderProfileDeliveryGuidelines,
                                          onTap: () => context.push(
                                            '/delivery-guidelines',
                                          ),
                                        ),
                                        _SettingsItem(
                                          icon: Icons.forum_rounded,
                                          iconTint: AppColors.textPrimary,
                                          iconBg: AppColors.surfaceAlt,
                                          label: 'Contact Support',
                                          testKey: TestKeys.riderProfileHelp,
                                          onTap: () =>
                                              context.push('/contact-support'),
                                        ),
                                        _SettingsItem(
                                          icon: Icons.description_rounded,
                                          iconTint: AppColors.textPrimary,
                                          iconBg: AppColors.surfaceAlt,
                                          label: 'Terms of Service',
                                          testKey: TestKeys
                                              .riderProfileTermsOfService,
                                          onTap: () =>
                                              context.push('/terms-of-service'),
                                        ),
                                        _SettingsItem(
                                          icon: Icons.shield_rounded,
                                          iconTint: AppColors.textPrimary,
                                          iconBg: AppColors.surfaceAlt,
                                          label: 'Privacy Policy',
                                          testKey: TestKeys
                                              .riderProfilePrivacyPolicy,
                                          onTap: () =>
                                              context.push('/privacy-policy'),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 18),
                                    const DeveloperModeTile(),
                                    const SizedBox(height: 18),
                                    const AppVersionLabel(),
                                    const SizedBox(height: 18),
                                    _buildSignOutButton(),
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
      },
    );
  }

  // A failed load must never strand a rider signed in: on a shared phone or a
  // dead connection, Sign Out is the one action that has to stay reachable. The
  // rest of the settings list is left out because those actions need the
  // profile to have loaded.
  Widget _buildLoadError(String errorMessage) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TestKeys.semantics(
          TestKeys.riderProfileError,
          EmptyStateCard(
            key: TestKeys.riderProfileError,
            icon: Icons.error_outline_rounded,
            title: 'Unable to load rider profile',
            message: errorMessage,
            action: Center(
              child: TestKeys.semantics(
                TestKeys.riderProfileRetry,
                FilledButton.icon(
                  key: TestKeys.riderProfileRetry,
                  onPressed: _retry,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Try again'),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),
        _buildSignOutButton(),
      ],
    );
  }

  // Shared by the loaded page and the load-error state. Only one of the two
  // renders at a time, so the key stays unique in the tree.
  Widget _buildSignOutButton() {
    return TestKeys.semantics(
      TestKeys.riderProfileLogout,
      OutlinedButton(
        key: TestKeys.riderProfileLogout,
        onPressed: _logout,
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(54),
          foregroundColor: AppColors.primary,
          side: const BorderSide(color: AppColors.primary),
        ),
        child: const Text('Sign Out'),
      ),
    );
  }

  Widget _buildAvailabilityCard() {
    final isOnline = _isAvailable ?? false;
    final statusColor = isOnline
        ? AppStatusColors.success
        : AppColors.textTertiary;
    final statusLabel = isOnline ? 'Online' : 'Offline';

    return SurfaceCard(
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: statusColor,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Availability',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  statusLabel,
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: statusColor,
                  ),
                ),
              ],
            ),
          ),
          if (_availabilityUpdating)
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            TestKeys.semantics(
              TestKeys.riderProfileAvailabilityToggle,
              Switch(
                key: TestKeys.riderProfileAvailabilityToggle,
                value: isOnline,
                onChanged: _isAvailable == null ? null : _setAvailability,
                activeThumbColor: AppColors.primary,
                activeTrackColor: AppColors.primaryTint,
              ),
            ),
        ],
      ),
    );
  }

  String _memberSinceLabel(String? raw) {
    if (parsePhilippineDisplayDateTime(raw) == null) {
      return 'Rider since active';
    }
    return 'Rider since ${formatPhilippineRaw(raw, 'MMM d, yyyy')}';
  }
}

// ── Earnings Overview widget ─────────────────────────────────────────────────

class _EarningsOverview extends StatefulWidget {
  const _EarningsOverview({
    required this.deliveries,
    required this.commissionPerDelivery,
  });

  final List<RiderDeliveryItem> deliveries;
  final int commissionPerDelivery;

  @override
  State<_EarningsOverview> createState() => _EarningsOverviewState();
}

class _EarningsOverviewState extends State<_EarningsOverview> {
  String _range = 'monthly';
  late DateTime _viewDate;

  static const _tabs = [
    ('daily', 'Day'),
    ('weekly', 'Week'),
    ('monthly', 'Month'),
    ('yearly', 'Year'),
    ('all', 'All'),
  ];

  @override
  void initState() {
    super.initState();
    _viewDate = philippineNow();
  }

  List<RiderDeliveryItem> get _filtered {
    return widget.deliveries.where((item) {
      if (item.stopType != 'delivery' || item.status != 'delivered') {
        return false;
      }
      final dt = parsePhilippineDisplayDateTime(item.completedAt);
      if (dt == null) return false;
      return _isInRange(dt);
    }).toList();
  }

  bool _isInRange(DateTime dt) {
    switch (_range) {
      case 'daily':
        return DateUtils.isSameDay(dt, _viewDate);
      case 'weekly':
        final mon = _viewDate.subtract(Duration(days: _viewDate.weekday - 1));
        final monDate = DateTime(mon.year, mon.month, mon.day);
        return !dt.isBefore(monDate) &&
            dt.isBefore(monDate.add(const Duration(days: 7)));
      case 'monthly':
        return dt.year == _viewDate.year && dt.month == _viewDate.month;
      case 'yearly':
        return dt.year == _viewDate.year;
      default:
        return true;
    }
  }

  String get _rangeLabel {
    switch (_range) {
      case 'daily':
        return DateFormat('MMM d, yyyy').format(_viewDate);
      case 'weekly':
        final mon = _viewDate.subtract(Duration(days: _viewDate.weekday - 1));
        final sun = mon.add(const Duration(days: 6));
        return '${DateFormat('MMM d').format(mon)} – ${DateFormat('MMM d').format(sun)}';
      case 'monthly':
        return DateFormat('MMMM yyyy').format(_viewDate);
      case 'yearly':
        return '${_viewDate.year}';
      default:
        return '';
    }
  }

  bool get _canGoNext {
    if (_range == 'all') return false;
    final now = philippineNow();
    switch (_range) {
      case 'daily':
        return !DateUtils.isSameDay(_viewDate, now);
      case 'weekly':
        final mon = _viewDate.subtract(Duration(days: _viewDate.weekday - 1));
        final nowMon = now.subtract(Duration(days: now.weekday - 1));
        return DateTime(
          mon.year,
          mon.month,
          mon.day,
        ).isBefore(DateTime(nowMon.year, nowMon.month, nowMon.day));
      case 'monthly':
        return !(_viewDate.year == now.year && _viewDate.month == now.month);
      case 'yearly':
        return _viewDate.year < now.year;
      default:
        return false;
    }
  }

  void _prev() {
    setState(() {
      switch (_range) {
        case 'daily':
          _viewDate = _viewDate.subtract(const Duration(days: 1));
        case 'weekly':
          _viewDate = _viewDate.subtract(const Duration(days: 7));
        case 'monthly':
          _viewDate = DateTime(_viewDate.year, _viewDate.month - 1);
        case 'yearly':
          _viewDate = DateTime(_viewDate.year - 1);
        default:
          break;
      }
    });
  }

  void _next() {
    if (!_canGoNext) return;
    setState(() {
      switch (_range) {
        case 'daily':
          _viewDate = _viewDate.add(const Duration(days: 1));
        case 'weekly':
          _viewDate = _viewDate.add(const Duration(days: 7));
        case 'monthly':
          _viewDate = DateTime(_viewDate.year, _viewDate.month + 1);
        case 'yearly':
          _viewDate = DateTime(_viewDate.year + 1);
        default:
          break;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filtered;
    final count = filtered.length;
    final earnings = count * widget.commissionPerDelivery;
    final currency = NumberFormat.currency(
      locale: 'en_PH',
      symbol: 'PHP ',
      decimalDigits: 0,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Earnings Overview',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 10),
        // Range tab selector.
        //
        // A horizontal SingleChildScrollView used to hold these: the five
        // chips are wider than the content column, so "All" sat off the right
        // edge with nothing to say it was there. A Wrap keeps every chip on
        // screen and reachable without a scroll the rider has no reason to
        // guess at — the same reasoning as the filter row in
        // rider_delivery_history_screen.
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final tab in _tabs)
              TestKeys.semantics(
                TestKeys.riderProfileRangeTab(tab.$1),
                GestureDetector(
                  key: TestKeys.riderProfileRangeTab(tab.$1),
                  onTap: () => setState(() {
                    _range = tab.$1;
                    _viewDate = philippineNow();
                  }),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: _range == tab.$1
                          ? AppColors.primary
                          : AppColors.surfaceAlt,
                      borderRadius: const BorderRadius.all(AppRadii.pill),
                      border: Border.all(
                        color: _range == tab.$1
                            ? AppColors.primary
                            : AppColors.border,
                      ),
                    ),
                    child: Text(
                      tab.$2,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        fontWeight: _range == tab.$1
                            ? FontWeight.w600
                            : FontWeight.normal,
                        color: _range == tab.$1
                            ? AppColors.surface
                            : AppColors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        SurfaceCard(
          child: Column(
            children: [
              // Navigator header (not shown for "all")
              if (_range != 'all') ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TestKeys.semantics(
                      TestKeys.riderProfileCalendarPrev,
                      IconButton(
                        key: TestKeys.riderProfileCalendarPrev,
                        onPressed: _prev,
                        icon: const Icon(Icons.chevron_left_rounded),
                        iconSize: 22,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        color: AppColors.textSecondary,
                      ),
                    ),
                    Text(
                      _rangeLabel,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    TestKeys.semantics(
                      TestKeys.riderProfileCalendarNext,
                      IconButton(
                        key: TestKeys.riderProfileCalendarNext,
                        onPressed: _canGoNext ? _next : null,
                        icon: const Icon(Icons.chevron_right_rounded),
                        iconSize: 22,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        color: _canGoNext
                            ? AppColors.textSecondary
                            : AppColors.border,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
              ],
              // Visual display by range
              if (_range == 'monthly') ...[
                _buildMonthCalendar(),
                const SizedBox(height: 16),
              ] else if (_range == 'weekly') ...[
                _buildWeekBars(),
                const SizedBox(height: 16),
              ] else if (_range == 'yearly') ...[
                _buildYearBars(),
                const SizedBox(height: 16),
              ],
              // Stats row
              Row(
                children: [
                  Expanded(
                    child: Column(
                      children: [
                        Text(
                          '$count',
                          style: Theme.of(context).textTheme.headlineSmall
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _deliveriesLabel,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: AppColors.textSecondary),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                  Container(width: 1, height: 42, color: AppColors.border),
                  Expanded(
                    child: Column(
                      children: [
                        Text(
                          currency.format(earnings),
                          style: Theme.of(context).textTheme.headlineSmall
                              ?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: AppColors.accent,
                              ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _earningsLabel,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: AppColors.textSecondary),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  String get _deliveriesLabel => switch (_range) {
    'daily' => 'Delivered',
    'weekly' => 'This week',
    'monthly' => 'This month',
    'yearly' => 'This year',
    _ => 'Delivered all time',
  };

  String get _earningsLabel => switch (_range) {
    'daily' => 'Earned',
    'weekly' => 'This week',
    'monthly' => 'This month',
    'yearly' => 'This year',
    _ => 'Earned all time',
  };

  // ── Month calendar grid ────────────────────────────────────────────────────

  Widget _buildMonthCalendar() {
    final firstDay = DateTime(_viewDate.year, _viewDate.month, 1);
    final daysInMonth = DateTime(_viewDate.year, _viewDate.month + 1, 0).day;
    // firstDay.weekday: 1=Mon … 7=Sun → startOffset: 0=Mon … 6=Sun
    final startOffset = (firstDay.weekday - 1) % 7;
    final today = philippineNow();

    final deliveryDays = <int>{};
    for (final item in widget.deliveries) {
      if (item.stopType != 'delivery' || item.status != 'delivered') continue;
      final dt = parsePhilippineDisplayDateTime(item.completedAt);
      if (dt != null &&
          dt.year == _viewDate.year &&
          dt.month == _viewDate.month) {
        deliveryDays.add(dt.day);
      }
    }

    final totalCells = ((startOffset + daysInMonth) / 7).ceil() * 7;

    return Column(
      children: [
        Row(
          children: ['M', 'T', 'W', 'T', 'F', 'S', 'S']
              .map(
                (label) => Expanded(
                  child: Center(
                    child: Text(
                      label,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: AppColors.textTertiary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 4),
        for (int row = 0; row < totalCells ~/ 7; row++)
          Row(
            children: List.generate(7, (col) {
              final day = row * 7 + col - startOffset + 1;
              if (day < 1 || day > daysInMonth) {
                return const Expanded(child: SizedBox(height: 34));
              }
              final hasDeliveries = deliveryDays.contains(day);
              final isToday =
                  today.year == _viewDate.year &&
                  today.month == _viewDate.month &&
                  today.day == day;
              return Expanded(
                child: Center(
                  child: Container(
                    width: 30,
                    height: 30,
                    margin: const EdgeInsets.symmetric(vertical: 2),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: hasDeliveries
                          ? AppColors.accent
                          : isToday
                          ? AppColors.primaryTint
                          : null,
                    ),
                    child: Center(
                      child: Text(
                        '$day',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: hasDeliveries
                              ? AppColors.surface
                              : isToday
                              ? AppColors.primary
                              : AppColors.textPrimary,
                          fontWeight: hasDeliveries || isToday
                              ? FontWeight.w700
                              : FontWeight.normal,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
      ],
    );
  }

  // ── Week bar chart ─────────────────────────────────────────────────────────

  Widget _buildWeekBars() {
    final monday = _viewDate.subtract(Duration(days: _viewDate.weekday - 1));
    final days = List.generate(7, (i) => monday.add(Duration(days: i)));
    final today = philippineNow();

    final counts = days.map((day) {
      return widget.deliveries.where((item) {
        if (item.stopType != 'delivery' || item.status != 'delivered') {
          return false;
        }
        final dt = parsePhilippineDisplayDateTime(item.completedAt);
        return dt != null && DateUtils.isSameDay(dt, day);
      }).length;
    }).toList();

    final maxCount = counts.fold(0, (a, b) => a > b ? a : b);
    const barMaxHeight = 44.0;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: List.generate(7, (i) {
        final day = days[i];
        final count = counts[i];
        final isToday = DateUtils.isSameDay(day, today);
        final barHeight = maxCount > 0
            ? (count / maxCount * barMaxHeight).clamp(2.0, barMaxHeight)
            : 2.0;

        return Expanded(
          child: Column(
            children: [
              Text(
                count > 0 ? '$count' : '',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.accent,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 2),
              Container(
                height: barMaxHeight,
                alignment: Alignment.bottomCenter,
                child: Container(
                  width: 22,
                  height: count > 0 ? barHeight : 2,
                  decoration: BoxDecoration(
                    color: count > 0 ? AppColors.accent : AppColors.border,
                    borderRadius: const BorderRadius.all(AppRadii.pill),
                  ),
                ),
              ),
              const SizedBox(height: 5),
              Text(
                ['M', 'T', 'W', 'T', 'F', 'S', 'S'][i],
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: isToday ? AppColors.primary : AppColors.textSecondary,
                  fontWeight: isToday ? FontWeight.bold : FontWeight.normal,
                ),
              ),
              Text(
                DateFormat('d').format(day),
                style: Theme.of(
                  context,
                ).textTheme.labelSmall?.copyWith(color: AppColors.textTertiary),
              ),
            ],
          ),
        );
      }),
    );
  }

  // ── Year bar chart ─────────────────────────────────────────────────────────

  Widget _buildYearBars() {
    final today = philippineNow();
    final monthCounts = List.generate(12, (m) {
      return widget.deliveries.where((item) {
        if (item.stopType != 'delivery' || item.status != 'delivered') {
          return false;
        }
        final dt = parsePhilippineDisplayDateTime(item.completedAt);
        return dt != null && dt.year == _viewDate.year && dt.month == m + 1;
      }).length;
    });

    final maxCount = monthCounts.fold(0, (a, b) => a > b ? a : b);
    const barMaxHeight = 44.0;
    const monthLabels = [
      'J',
      'F',
      'M',
      'A',
      'M',
      'J',
      'J',
      'A',
      'S',
      'O',
      'N',
      'D',
    ];

    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: List.generate(12, (i) {
        final count = monthCounts[i];
        final isCurrentMonth =
            today.year == _viewDate.year && today.month == i + 1;
        final barHeight = maxCount > 0
            ? (count / maxCount * barMaxHeight).clamp(2.0, barMaxHeight)
            : 2.0;

        return Expanded(
          child: Column(
            children: [
              Text(
                count > 0 ? '$count' : '',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.accent,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 2),
              Container(
                height: barMaxHeight,
                alignment: Alignment.bottomCenter,
                child: Container(
                  width: 16,
                  height: count > 0 ? barHeight : 2,
                  decoration: BoxDecoration(
                    color: count > 0
                        ? (isCurrentMonth
                              ? AppColors.accent
                              : AppColors.accent.withValues(alpha: 0.45))
                        : AppColors.border,
                    borderRadius: const BorderRadius.all(AppRadii.pill),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                monthLabels[i],
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: isCurrentMonth
                      ? AppColors.primary
                      : AppColors.textTertiary,
                  fontWeight: isCurrentMonth
                      ? FontWeight.bold
                      : FontWeight.normal,
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}

// ── Shared sub-widgets ────────────────────────────────────────────────────────

/// Rating shown as a tinted pill so an unrated rider reads as a neutral state
/// rather than as another grey contact line.
class _RatingPill extends StatelessWidget {
  const _RatingPill({required this.profile});

  final RiderProfileSummary profile;

  @override
  Widget build(BuildContext context) {
    final unrated = profile.ratingCount == 0;
    final color = unrated ? AppColors.textTertiary : AppColors.amber;
    final label = unrated
        ? 'No ratings yet'
        : '${profile.ratingAverage.toStringAsFixed(1)} · '
              '${profile.ratingCount} '
              '${profile.ratingCount == 1 ? 'rating' : 'ratings'}';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: unrated ? AppColors.surfaceAlt : AppColors.amberTint,
        borderRadius: const BorderRadius.all(AppRadii.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            unrated ? Icons.star_outline_rounded : Icons.star_rounded,
            size: 15,
            color: color,
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: unrated ? AppColors.textSecondary : AppColors.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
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
    required this.iconTint,
    required this.iconBg,
    required this.label,
    required this.testKey,
    required this.onTap,
  });

  final bool destructive;
  final bool isLoading;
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
        onTap: item.isLoading ? null : item.onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
          child: Row(
            children: [
              IconTile(
                icon: item.icon,
                color: item.iconTint,
                background: item.iconBg,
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
