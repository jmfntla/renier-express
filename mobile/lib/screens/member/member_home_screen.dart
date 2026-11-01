import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../config/design_tokens.dart';
import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../utils/date_display.dart';
import '../../utils/error_messages.dart';
import '../../utils/philippine_time.dart';
import '../../utils/simulated_clock.dart';
import '../../utils/status_palette.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/live_refresh.dart';
import '../../widgets/simulated_clock_banner.dart';

class MemberHomeScreen extends ConsumerStatefulWidget {
  const MemberHomeScreen({super.key});

  @override
  ConsumerState<MemberHomeScreen> createState() => _MemberHomeScreenState();
}

class _MemberHomeScreenState extends ConsumerState<MemberHomeScreen>
    with LiveRefreshMixin {
  late Future<List<BookingSummary>> _bookingsFuture;
  @override
  void initState() {
    super.initState();
    _bookingsFuture = _loadBookings();
    unawaited(_loadNotifications());
    unawaited(_preloadMemberPages());
    startLiveRefresh();
  }

  @override
  Future<void> onLiveRefresh() => _refresh(silent: true, forceRefresh: true);

  Future<List<BookingSummary>> _loadBookings({bool forceRefresh = false}) {
    final session = ref.read(sessionProvider);
    final token = session?.accessToken;
    if (token == null || token.isEmpty) {
      return Future.value(const []);
    }

    return ref
        .read(backendRepositoryProvider)
        .memberBookings(token, forceRefresh: forceRefresh)
        .then((page) => page.items);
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

  Future<void> _refresh({bool silent = false, bool forceRefresh = true}) async {
    final future = _loadBookings(forceRefresh: forceRefresh);
    final notificationsFuture = _loadNotifications(forceRefresh: forceRefresh);
    if (mounted) {
      setState(() {
        _bookingsFuture = future;
      });
    }
    await Future.wait([future, notificationsFuture]);
  }

  Future<void> _preloadMemberPages() async {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return;
    }
    await ref.read(backendRepositoryProvider).preloadMemberPrimaryData(token);
  }

  Future<void> _openNewBooking() async {
    await context.push<bool>('/member/bookings/new');
    if (mounted) {
      await _refresh();
    }
  }

  void _openNotifications() {
    context.go('/member/notifications');
  }

  void _openBookingDetail(String bookingId) {
    context.push('/member/bookings/$bookingId');
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(sessionProvider);
    final firstName = (user?.fullName ?? 'Juan').split(' ').first;

    return FutureBuilder<List<BookingSummary>>(
      future: _bookingsFuture,
      builder: (context, snapshot) {
        final bookings = snapshot.data ?? const <BookingSummary>[];
        final allActiveBookings = bookings
            .where((booking) => !_isDoneState(booking.status))
            .toList();
        final now = SimulatedClock.now();
        final waitingBookings = allActiveBookings
            .where((booking) => _isWaitingForRider(booking, now))
            .toList();
        final attentionBookings = [
          for (final status in const ['failed_attempt', 'out_for_delivery'])
            ...allActiveBookings.where((booking) => booking.status == status),
          ...waitingBookings,
          ...allActiveBookings.where(
            (booking) => booking.status == 'out_for_pickup',
          ),
        ];
        final ongoingBookings = allActiveBookings
            .where(
              (booking) =>
                  !_needsAttention(booking.status) &&
                  !_isWaitingForRider(booking, now),
            )
            .toList();
        final activeBookings = ongoingBookings.take(3).toList();
        final recentBookings = bookings
            .where((booking) => _isDoneState(booking.status))
            .take(3)
            .toList();

        return Column(
          children: [
            DashboardBrandBar(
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
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${philippineGreeting()}, $firstName',
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'What would you like to send today?',
                            style: Theme.of(context).textTheme.bodyLarge
                                ?.copyWith(color: AppColors.textSecondary),
                          ),
                          const SizedBox(height: 20),
                          TestKeys.semantics(
                            TestKeys.memberHomeBookDelivery,
                            InkWell(
                              key: TestKeys.memberHomeBookDelivery,
                              onTap: _openNewBooking,
                              borderRadius: BorderRadius.circular(18),
                              child: Container(
                                padding: const EdgeInsets.all(24),
                                decoration: BoxDecoration(
                                  color: AppColors.primary,
                                  borderRadius: BorderRadius.circular(18),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 58,
                                      height: 58,
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(
                                          alpha: 0.16,
                                        ),
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: const Icon(
                                        Icons.inventory_2_outlined,
                                        color: Colors.white,
                                        size: 28,
                                      ),
                                    ),
                                    const SizedBox(width: 16),
                                    const Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Book a delivery',
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 20,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          SizedBox(height: 4),
                                          Text(
                                            'Send your collectibles across Metro Manila and nearby provinces',
                                            style: TextStyle(
                                              color: Color(0xFFFBEDEE),
                                              height: 1.35,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 22),
                          if (attentionBookings.isNotEmpty) ...[
                            const _SectionTitle(title: 'Needs your attention'),
                            const SizedBox(height: 12),
                            ...attentionBookings.map(
                              (booking) => Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: _MemberOrderCard(
                                  booking: booking,
                                  showTrack: true,
                                  actionLabel:
                                      booking.status == 'failed_attempt'
                                      ? 'Reschedule'
                                      : booking.status == 'out_for_delivery'
                                      ? 'Track'
                                      : null,
                                  message: _attentionMessage(booking),
                                  onTrack: () => _openBookingDetail(booking.id),
                                  onTap: () => _openBookingDetail(booking.id),
                                ),
                              ),
                            ),
                            const SizedBox(height: 18),
                          ],
                          _SectionTitle(
                            title: 'Ongoing Orders (${ongoingBookings.length})',
                            titleKey: TestKeys.memberHomeActiveSection,
                            actionLabel: 'View All',
                            actionKey: TestKeys.memberHomeViewAllActive,
                            onActionTap: () => context.go('/member/orders'),
                          ),
                          const SizedBox(height: 12),
                          if (snapshot.connectionState ==
                              ConnectionState.waiting)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 24),
                              child: Center(child: CircularProgressIndicator()),
                            )
                          else if (snapshot.hasError)
                            TestKeys.semantics(
                              TestKeys.memberHomeError,
                              EmptyStateCard(
                                key: TestKeys.memberHomeError,
                                icon: Icons.error_outline_rounded,
                                title: 'Failed to load bookings',
                                message: describeError(ref, snapshot.error),
                              ),
                            )
                          else if (activeBookings.isEmpty)
                            TestKeys.semantics(
                              TestKeys.memberHomeEmptyActive,
                              const EmptyStateCard(
                                key: TestKeys.memberHomeEmptyActive,
                                icon: Icons.inventory_2_outlined,
                                title: 'No ongoing orders',
                                message:
                                    'Your other active bookings will appear here.',
                              ),
                            )
                          else
                            ...activeBookings.map(
                              (booking) => Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: _MemberOrderCard(
                                  booking: booking,
                                  showTrack: true,
                                  onTrack: () => _openBookingDetail(booking.id),
                                  onTap: () => _openBookingDetail(booking.id),
                                ),
                              ),
                            ),
                          const SizedBox(height: 18),
                          _SectionTitle(
                            title: 'Recent Orders',
                            titleKey: TestKeys.memberHomeRecentSection,
                            actionLabel: 'View All',
                            actionKey: TestKeys.memberHomeViewAllRecent,
                            onActionTap: () => context.go('/member/orders'),
                          ),
                          const SizedBox(height: 12),
                          if (recentBookings.isEmpty)
                            TestKeys.semantics(
                              TestKeys.memberHomeEmptyRecent,
                              const EmptyStateCard(
                                key: TestKeys.memberHomeEmptyRecent,
                                icon: Icons.history_rounded,
                                title: 'No recent orders',
                                message:
                                    'Delivered bookings will show up here.',
                              ),
                            )
                          else
                            ...recentBookings.map(
                              (booking) => Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: _MemberOrderCard(
                                  booking: booking,
                                  onTap: () => _openBookingDetail(booking.id),
                                ),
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

  bool _isDoneState(String status) =>
      const {'delivered', 'cancelled', 'returned_to_sender'}.contains(status);

  bool _isWaitingForRider(BookingSummary booking, DateTime now) {
    final deadline = DateTime.tryParse(booking.intradayExpiresAt ?? '');
    return booking.status == 'order_placed' &&
        deadline != null &&
        deadline.isAfter(now);
  }

  String? _attentionMessage(BookingSummary booking) {
    if (booking.status == 'out_for_pickup') {
      return 'Have the parcel ready';
    }
    if (booking.status == 'out_for_delivery') {
      final computedAt = DateTime.tryParse(booking.etaComputedAt ?? '');
      final minutes = booking.estimatedDeliveryMinutes;
      if (computedAt != null &&
          minutes != null &&
          minutes.isFinite &&
          minutes >= 0) {
        final arrival = computedAt.add(
          Duration(
            milliseconds: (minutes * Duration.millisecondsPerMinute).round(),
          ),
        );
        return 'Estimated arrival ${formatTime(arrival)}';
      }
    }
    if (booking.status == 'order_placed') {
      final deadline = DateTime.tryParse(booking.intradayExpiresAt ?? '');
      if (deadline != null) {
        return 'Waiting for a rider to accept. '
            'Response due by ${formatTime(deadline)}.';
      }
    }
    return null;
  }

  bool _needsAttention(String status) => const {
    'failed_attempt',
    'out_for_delivery',
    'out_for_pickup',
  }.contains(status);

  void _setUnreadFlag(bool hasUnread) {
    ref.read(unreadNotificationsProvider.notifier).state = hasUnread;
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({
    required this.title,
    this.titleKey,
    this.actionLabel,
    this.actionKey,
    this.onActionTap,
  });

  final String title;
  final Key? titleKey;
  final String? actionLabel;
  final Key? actionKey;
  final VoidCallback? onActionTap;

  @override
  Widget build(BuildContext context) {
    final resolvedTitleKey = titleKey ?? ValueKey('member.section.$title');

    return TestKeys.semantics(
      resolvedTitleKey,
      Row(
        children: [
          Expanded(
            child: Text(
              title,
              key: resolvedTitleKey,
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          if (actionLabel != null && onActionTap != null)
            TestKeys.semantics(
              actionKey ?? ValueKey('member.section.action.$title'),
              TextButton(
                key: actionKey,
                onPressed: onActionTap,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  padding: EdgeInsets.zero,
                ),
                child: Text(actionLabel!),
              ),
            ),
        ],
      ),
    );
  }
}

class _MemberOrderCard extends StatelessWidget {
  const _MemberOrderCard({
    required this.booking,
    this.showTrack = false,
    this.actionLabel = 'Track',
    this.message,
    this.onTrack,
    this.onTap,
  });

  final BookingSummary booking;
  final bool showTrack;
  final String? actionLabel;
  final String? message;
  final VoidCallback? onTrack;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    // Was a substring test for 'deliver', which matched 'out_for_delivery'
    // and painted an order still on the road as already delivered.
    final status = statusStyleFor(booking.status);
    final chipBg = status.background;
    final chipFg = status.foreground;
    final date = DateTime.tryParse(booking.deliveryDate);
    final dateLabel = date == null
        ? booking.deliveryDate
        : formatPhilippineRaw(booking.deliveryDate, 'MMM d');

    return TestKeys.semantics(
      TestKeys.memberHomeOrderItem(booking.id),
      InkWell(
        key: TestKeys.memberHomeOrderItem(booking.id),
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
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
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      booking.referenceCode,
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(letterSpacing: 0.4),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      booking.recipientName,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    if (!showTrack)
                      Text(
                        dateLabel,
                        style: Theme.of(context).textTheme.bodySmall,
                      )
                    else
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: chipBg,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          formatStatusLabel(booking.status),
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: chipFg,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ),
                    if (message != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        message!,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
              if (showTrack && actionLabel != null)
                TestKeys.semantics(
                  TestKeys.memberHomeTrackOrder(booking.id),
                  TextButton(
                    key: TestKeys.memberHomeTrackOrder(booking.id),
                    onPressed: onTrack,
                    style: TextButton.styleFrom(
                      backgroundColor: AppColors.tealTint,
                      foregroundColor: AppColors.teal,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 8,
                      ),
                    ),
                    child: Text(actionLabel!),
                  ),
                )
              else if (!showTrack)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: chipBg,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    formatStatusLabel(booking.status),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: chipFg,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
