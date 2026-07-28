import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../config/design_tokens.dart';
import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../providers/realtime_providers.dart';
import '../../providers/session_provider.dart';
import '../../utils/error_messages.dart';
import '../../utils/philippine_time.dart';
import '../../widgets/app_ui.dart';

class MemberHomeScreen extends ConsumerStatefulWidget {
  const MemberHomeScreen({super.key});

  @override
  ConsumerState<MemberHomeScreen> createState() => _MemberHomeScreenState();
}

class _MemberHomeScreenState extends ConsumerState<MemberHomeScreen> {
  late Future<List<BookingSummary>> _bookingsFuture;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _bookingsFuture = _loadBookings();
    unawaited(_loadNotifications());
    unawaited(_preloadMemberPages());
    _refreshTimer = Timer.periodic(
      const Duration(minutes: 2),
      (_) => _refresh(silent: true, forceRefresh: true),
    );
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<List<BookingSummary>> _loadBookings({bool forceRefresh = false}) {
    final session = ref.read(sessionProvider);
    final token = session?.accessToken;
    if (token == null || token.isEmpty) {
      return Future.value(const []);
    }

    return ref
        .read(backendRepositoryProvider)
        .memberBookings(token, forceRefresh: forceRefresh);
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
    ref.listen<AsyncValue<void>>(ordersChangesProvider, (_, next) {
      if (mounted) {
        unawaited(_refresh(silent: true, forceRefresh: true));
      }
    });
    ref.listen<AsyncValue<void>>(orderStatusHistoryChangesProvider, (_, next) {
      if (mounted) {
        unawaited(_refresh(silent: true, forceRefresh: true));
      }
    });
    ref.listen<AsyncValue<void>>(notificationsChangesProvider, (_, next) {
      if (mounted) {
        unawaited(_refresh(silent: true, forceRefresh: true));
      }
    });

    final user = ref.watch(sessionProvider);
    final firstName = (user?.fullName ?? 'Juan').split(' ').first;

    return FutureBuilder<List<BookingSummary>>(
      future: _bookingsFuture,
      builder: (context, snapshot) {
        final bookings = snapshot.data ?? const <BookingSummary>[];
        final allActiveBookings = bookings
            .where((booking) => !_isDoneState(booking.status))
            .toList();
        final activeBookings = allActiveBookings.take(3).toList();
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
                            'Good afternoon, $firstName',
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
                                            'Book a Delivery',
                                            style: TextStyle(
                                              color: Colors.white,
                                              fontSize: 20,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          SizedBox(height: 4),
                                          Text(
                                            'Send your collectibles anywhere in Metro Manila and beyond',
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
                          _SectionTitle(
                            title:
                                'Ongoing Orders (${allActiveBookings.length})',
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
                            EmptyStateCard(
                              icon: Icons.error_outline_rounded,
                              title: 'Failed to load bookings',
                              message: describeError(ref, snapshot.error),
                            )
                          else if (activeBookings.isEmpty)
                            TestKeys.semantics(
                              TestKeys.memberHomeEmptyActive,
                              const EmptyStateCard(
                                key: TestKeys.memberHomeEmptyActive,
                                icon: Icons.inventory_2_outlined,
                                title: 'No active orders',
                                message:
                                    'Track cards will appear here once bookings are moving.',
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

  bool _isDoneState(String status) {
    final normalized = status.toLowerCase();
    return normalized.contains('deliver') ||
        normalized.contains('cancel') ||
        normalized.contains('fail');
  }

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
    this.onTrack,
    this.onTap,
  });

  final BookingSummary booking;
  final bool showTrack;
  final VoidCallback? onTrack;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final delivered = booking.status.toLowerCase().contains('deliver');
    final chipBg = delivered ? AppColors.tealTint : AppColors.amberTint;
    final chipFg = delivered ? AppColors.teal : AppColors.amber;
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
                  ],
                ),
              ),
              if (showTrack)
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
                    child: const Text('Track'),
                  ),
                )
              else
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
