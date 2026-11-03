import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../config/design_tokens.dart';
import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../services/notification_routes.dart';
import '../../utils/date_display.dart';
import '../../utils/error_messages.dart';
import '../../utils/simulated_clock.dart';
import '../../widgets/app_ui.dart';

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({
    required this.title,
    super.key,
    this.embeddedInShell = false,
    this.markAllReadLabel = 'Mark all read',
  });

  final String title;
  final bool embeddedInShell;
  final String markAllReadLabel;

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  static const _pageSize = 20;

  final List<NotificationItem> _items = <NotificationItem>[];
  Map<String, BookingSummary> _bookingsById = {};

  bool _initialLoading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  int _nextOffset = 0;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  String? get _token {
    final token = ref.read(sessionProvider)?.accessToken;
    return (token == null || token.isEmpty) ? null : token;
  }

  Future<void> _loadInitial() async {
    final token = _token;
    if (token == null) {
      setState(() {
        _items.clear();
        _bookingsById.clear();
        _initialLoading = false;
        _hasMore = false;
        _nextOffset = 0;
      });
      _setUnreadFlag(false);
      return;
    }
    setState(() {
      _initialLoading = true;
      _error = null;
    });
    try {
      final bookingsFuture = ref.read(sessionProvider)?.role == UserRole.member
          ? _loadBookings(token)
          : Future.value(<String, BookingSummary>{});
      final page = await ref
          .read(backendRepositoryProvider)
          .notifications(
            token,
            limit: _pageSize,
            offset: 0,
            forceRefresh: true,
          );
      final bookings = await bookingsFuture;
      if (!mounted) {
        return;
      }
      setState(() {
        _bookingsById = bookings;
        _items
          ..clear()
          ..addAll(page);
        _hasMore = page.length == _pageSize;
        _nextOffset = page.length;
        _initialLoading = false;
      });
      _setUnreadFlag(_items.any((item) => !item.isRead));
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = error;
        _initialLoading = false;
      });
    }
  }

  Future<Map<String, BookingSummary>> _loadBookings(String token) async {
    try {
      // Reuse the same cached list as member home, never fetch per card.
      final page = await ref
          .read(backendRepositoryProvider)
          .memberBookings(token);
      return {for (final booking in page.items) booking.id: booking};
    } catch (_) {
      // Booking details are optional; notifications still work without them.
      return {};
    }
  }

  Future<void> _refresh() => _loadInitial();

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore) {
      return;
    }
    final token = _token;
    if (token == null) {
      return;
    }
    setState(() => _loadingMore = true);
    try {
      final page = await ref
          .read(backendRepositoryProvider)
          .notifications(token, limit: _pageSize, offset: _nextOffset);
      if (!mounted) {
        return;
      }
      setState(() {
        _items.addAll(page);
        _hasMore = page.length == _pageSize;
        _nextOffset += page.length;
        _loadingMore = false;
      });
      _setUnreadFlag(_items.any((item) => !item.isRead));
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() => _loadingMore = false);
      _showError(error);
    }
  }

  Future<void> _markRead(NotificationItem item) async {
    if (item.isRead) {
      return;
    }
    final token = _token;
    if (token == null) {
      return;
    }
    final index = _items.indexWhere((i) => i.id == item.id);
    if (index != -1) {
      setState(() => _items[index] = _items[index].copyWith(isRead: true));
      _setUnreadFlag(_items.any((item) => !item.isRead));
    }
    try {
      await ref
          .read(backendRepositoryProvider)
          .markNotificationRead(token, item.id);
    } catch (error) {
      if (!mounted) {
        return;
      }
      _showError(error);
      await _refresh();
    }
  }

  Future<void> _markAllRead() async {
    final token = _token;
    if (token == null) {
      return;
    }
    setState(() {
      for (var i = 0; i < _items.length; i++) {
        if (!_items[i].isRead) {
          _items[i] = _items[i].copyWith(isRead: true);
        }
      }
    });
    _setUnreadFlag(false);
    try {
      await ref.read(backendRepositoryProvider).markAllNotificationsRead(token);
    } catch (error) {
      if (!mounted) {
        return;
      }
      _showError(error);
      await _refresh();
    }
  }

  Future<void> _dismiss(NotificationItem item) async {
    final token = _token;
    setState(() => _items.removeWhere((i) => i.id == item.id));
    _setUnreadFlag(_items.any((i) => !i.isRead));
    if (token == null) {
      return;
    }
    try {
      await ref
          .read(backendRepositoryProvider)
          .deleteNotification(token, item.id);
    } catch (error) {
      if (!mounted) {
        return;
      }
      _showError(error);
      await _refresh();
    }
  }

  Future<void> _clearAll() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear all notifications?'),
        content: const Text(
          'This removes every notification from your list. This cannot be '
          'undone.',
        ),
        actions: [
          TestKeys.semantics(
            TestKeys.notificationsClearAllCancel,
            TextButton(
              key: TestKeys.notificationsClearAllCancel,
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel'),
            ),
          ),
          TestKeys.semantics(
            TestKeys.notificationsClearAllConfirm,
            TextButton(
              key: TestKeys.notificationsClearAllConfirm,
              onPressed: () => Navigator.of(context).pop(true),
              style: TextButton.styleFrom(
                foregroundColor: AppStatusColors.error,
              ),
              child: const Text('Clear all'),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      return;
    }
    final token = _token;
    if (token == null) {
      return;
    }
    try {
      await ref.read(backendRepositoryProvider).clearAllNotifications(token);
      if (!mounted) {
        return;
      }
      setState(() {
        _items.clear();
        _hasMore = false;
        _nextOffset = 0;
      });
      _setUnreadFlag(false);
    } catch (error) {
      if (!mounted) {
        return;
      }
      _showError(error);
    }
  }

  Future<void> _openNotification(NotificationItem item) async {
    await _markRead(item);
    if (!mounted) {
      return;
    }

    final session = ref.read(sessionProvider);
    final route = resolveNotificationRoute(session, item.data);
    if (route != null && route.isNotEmpty) {
      context.push(route);
    }
  }

  void _showError(Object error) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(describeError(ref, error))));
  }

  void _setUnreadFlag(bool hasUnread) {
    ref.read(unreadNotificationsProvider.notifier).state = hasUnread;
  }

  @override
  Widget build(BuildContext context) {
    final hasUnread = _items.any((item) => !item.isRead);
    final isMember = ref.watch(sessionProvider)?.role == UserRole.member;
    final sections = _groupNotifications(_items);
    final content = Column(
      children: [
        TestKeys.semantics(
          TestKeys.memberNotificationsHeader,
          CenteredTitleBar(
            key: TestKeys.memberNotificationsHeader,
            title: widget.title,
            leading: widget.embeddedInShell
                ? null
                : TestKeys.semantics(
                    TestKeys.notificationsBack,
                    IconButton(
                      key: TestKeys.notificationsBack,
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(
                        Icons.arrow_back_ios_new_rounded,
                        size: 18,
                      ),
                    ),
                  ),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              children: [
                if (_items.isNotEmpty)
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    children: [
                      TestKeys.semantics(
                        TestKeys.notificationsClearAll,
                        TextButton(
                          key: TestKeys.notificationsClearAll,
                          onPressed: _clearAll,
                          style: TextButton.styleFrom(
                            foregroundColor: AppStatusColors.error,
                          ),
                          child: const Text('Clear all'),
                        ),
                      ),
                      if (hasUnread)
                        TestKeys.semantics(
                          TestKeys.notificationsMarkAllRead,
                          TextButton(
                            key: TestKeys.notificationsMarkAllRead,
                            onPressed: _markAllRead,
                            style: TextButton.styleFrom(
                              foregroundColor: AppColors.textSecondary,
                            ),
                            child: Text(widget.markAllReadLabel),
                          ),
                        ),
                    ],
                  ),
                if (_initialLoading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 48),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (_error != null)
                  TestKeys.semantics(
                    TestKeys.notificationsError,
                    EmptyStateCard(
                      key: TestKeys.notificationsError,
                      icon: Icons.error_outline_rounded,
                      title: 'Failed to load notifications',
                      message: describeError(ref, _error),
                    ),
                  )
                else if (_items.isEmpty)
                  TestKeys.semantics(
                    TestKeys.memberNotificationsEmpty,
                    const EmptyStateCard(
                      key: TestKeys.memberNotificationsEmpty,
                      icon: Icons.notifications_none_rounded,
                      title: 'No notifications yet',
                      message:
                          'Core events will appear here once the workflow is active.',
                    ),
                  )
                else ...[
                  ...sections.expand(
                    (section) => [
                      Text(
                        section.label,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 12),
                      ...section.items.map(
                        (item) => Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: TestKeys.semantics(
                            TestKeys.notificationDismiss(item.id),
                            Dismissible(
                              key: TestKeys.notificationDismiss(item.id),
                              direction: DismissDirection.endToStart,
                              onDismissed: (_) => _dismiss(item),
                              background: const _DismissBackground(),
                              child: _NotificationCard(
                                item: item,
                                isMember: isMember,
                                booking: isMember
                                    ? _bookingsById[item.data?['orderId']
                                          ?.toString()]
                                    : null,
                                onTap: () => _openNotification(item),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                  ),
                  if (_hasMore)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Center(
                        child: _loadingMore
                            ? const Padding(
                                padding: EdgeInsets.symmetric(vertical: 12),
                                child: SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                              )
                            : TestKeys.semantics(
                                TestKeys.notificationsLoadMore,
                                TextButton(
                                  key: TestKeys.notificationsLoadMore,
                                  onPressed: _loadMore,
                                  child: const Text('Load more'),
                                ),
                              ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ],
    );

    if (widget.embeddedInShell) {
      return content;
    }

    return AppShell(child: content);
  }

  List<_NotificationSection> _groupNotifications(List<NotificationItem> items) {
    final now = SimulatedClock.now().toLocal();
    final sections = <String, List<NotificationItem>>{};

    for (final item in items) {
      final parsed = DateTime.tryParse(item.createdAt)?.toLocal();
      final label = _sectionLabel(parsed, now);
      sections.putIfAbsent(label, () => <NotificationItem>[]).add(item);
    }

    return sections.entries
        .map((entry) => _NotificationSection(entry.key, entry.value))
        .toList();
  }

  String _sectionLabel(DateTime? value, DateTime now) {
    if (value == null) {
      return 'Earlier';
    }
    final today = DateTime.utc(now.year, now.month, now.day);
    final current = DateTime.utc(value.year, value.month, value.day);
    final difference = today.difference(current).inDays;

    if (difference <= 0) {
      return 'Today';
    }
    if (difference == 1) {
      return 'Yesterday';
    }
    if (difference < 7) {
      return 'This Week';
    }
    return DateFormat('MMMM yyyy', 'en_US').format(value);
  }
}

class _DismissBackground extends StatelessWidget {
  const _DismissBackground();

  @override
  Widget build(BuildContext context) {
    return Container(
      alignment: Alignment.centerRight,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: BoxDecoration(
        color: AppStatusColors.error,
        borderRadius: const BorderRadius.all(AppRadii.md),
      ),
      child: const Icon(Icons.delete_outline_rounded, color: AppColors.surface),
    );
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({
    required this.item,
    required this.onTap,
    required this.isMember,
    this.booking,
  });

  final NotificationItem item;
  final BookingSummary? booking;
  final bool isMember;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final meta = _notificationPresentation(item);
    final recipient = booking?.recipientName.trim();
    final title = recipient == null || recipient.isEmpty
        ? item.title
        : recipient;
    final reference = booking?.referenceCode.trim();
    final orderId = item.data?['orderId']?.toString();
    final orderReference = reference == null || reference.isEmpty
        ? orderId
        : reference;
    // Keep the reference in one quiet line, rather than repeating it in prose.
    var body = item.body;
    for (final value in {if (isMember) reference, if (isMember) orderId}) {
      if (value != null && value.isNotEmpty) {
        body = body.replaceAll(value, '');
      }
    }
    body = body.replaceAll(RegExp(r' {2,}'), ' ').trim();

    return TestKeys.semantics(
      TestKeys.notificationItem(item.id),
      InkWell(
        key: TestKeys.notificationItem(item.id),
        onTap: onTap,
        borderRadius: const BorderRadius.all(AppRadii.md),
        child: SurfaceCard(
          tint: item.isRead ? null : AppColors.primaryTint,
          borderColor: item.isRead
              ? null
              : AppColors.primary.withValues(alpha: 0.25),
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: meta.background,
                  shape: BoxShape.circle,
                ),
                child: Icon(meta.icon, color: meta.foreground, size: 21),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (!item.isRead) ...[
                          Container(
                            width: 8,
                            height: 8,
                            margin: const EdgeInsets.only(top: 6, right: 8),
                            decoration: const BoxDecoration(
                              color: AppColors.primary,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ],
                        Expanded(
                          child: Text(
                            title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(
                                  fontWeight: item.isRead
                                      ? FontWeight.w400
                                      : FontWeight.w700,
                                ),
                          ),
                        ),
                      ],
                    ),
                    if (isMember &&
                        orderReference != null &&
                        orderReference.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Order $orderReference',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Text(
                      body,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.textSecondary,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _formatTimestamp(item.createdAt),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  _NotificationPresentation _notificationPresentation(NotificationItem item) {
    final data = item.data;
    switch (data?['type']) {
      case 'intraday_insertion':
        return const _NotificationPresentation(
          icon: Icons.local_shipping_outlined,
          background: AppColors.surfaceAlt,
          foreground: AppColors.textSecondary,
        );
    }

    // Status changes carry orderId/status without a notification type.
    switch (data?['status']) {
      case 'delivered':
        return const _NotificationPresentation(
          icon: Icons.check_circle_outline_rounded,
          background: AppStatusColors.successTint,
          foreground: AppStatusColors.success,
        );
      case 'failed_attempt':
        return const _NotificationPresentation(
          icon: Icons.warning_amber_rounded,
          background: AppStatusColors.warningTint,
          foreground: AppStatusColors.warning,
        );
      case 'returned_to_sender':
        return const _NotificationPresentation(
          icon: Icons.warning_amber_rounded,
          background: AppStatusColors.errorTint,
          foreground: AppStatusColors.error,
        );
      case 'out_for_delivery':
      case 'out_for_pickup':
        return const _NotificationPresentation(
          icon: Icons.local_shipping_outlined,
          background: AppColors.surfaceAlt,
          foreground: AppColors.textSecondary,
        );
      case 'picked_up':
      case 'in_transit':
      case 'arrived_at_hub':
        return const _NotificationPresentation(
          icon: Icons.inventory_2_outlined,
          background: AppStatusColors.inProgressTint,
          foreground: AppStatusColors.inProgress,
        );
      case 'order_placed':
      case 'confirmed':
      case 'batched':
      case 'assigned':
        return const _NotificationPresentation(
          icon: Icons.assignment_outlined,
          background: AppColors.surfaceAlt,
          foreground: AppColors.textSecondary,
        );
      case 'rescheduled':
        return const _NotificationPresentation(
          icon: Icons.local_shipping_outlined,
          background: AppStatusColors.warningTint,
          foreground: AppStatusColors.warning,
        );
      case 'cancelled':
        return const _NotificationPresentation(
          icon: Icons.cancel_outlined,
          background: AppStatusColors.neutralTint,
          foreground: AppStatusColors.neutral,
        );
    }

    if (data?.containsKey('podId') ?? false) {
      return const _NotificationPresentation(
        icon: Icons.check_circle_outline_rounded,
        background: AppStatusColors.successTint,
        foreground: AppStatusColors.success,
      );
    }
    if (data?.containsKey('batchId') ?? false) {
      return const _NotificationPresentation(
        icon: Icons.local_shipping_outlined,
        background: AppColors.surfaceAlt,
        foreground: AppColors.textSecondary,
      );
    }
    return const _NotificationPresentation(
      icon: Icons.notifications_none_rounded,
      background: AppColors.surfaceAlt,
      foreground: AppColors.textSecondary,
    );
  }

  String _formatTimestamp(String raw) {
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) {
      return raw;
    }
    return formatCardTimestamp(parsed);
  }
}

class _NotificationSection {
  const _NotificationSection(this.label, this.items);

  final String label;
  final List<NotificationItem> items;
}

class _NotificationPresentation {
  const _NotificationPresentation({
    required this.icon,
    required this.background,
    required this.foreground,
  });

  final IconData icon;
  final Color background;
  final Color foreground;
}
