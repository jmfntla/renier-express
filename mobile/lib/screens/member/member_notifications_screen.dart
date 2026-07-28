import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../config/design_tokens.dart';
import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../services/notification_routes.dart';
import '../../utils/error_messages.dart';
import '../../utils/philippine_time.dart';
import '../../widgets/app_ui.dart';

class MemberNotificationsScreen extends ConsumerStatefulWidget {
  const MemberNotificationsScreen({super.key});

  @override
  ConsumerState<MemberNotificationsScreen> createState() =>
      _MemberNotificationsScreenState();
}

class _MemberNotificationsScreenState
    extends ConsumerState<MemberNotificationsScreen> {
  late Future<List<NotificationItem>> _notificationsFuture;

  @override
  void initState() {
    super.initState();
    _notificationsFuture = _loadNotifications();
  }

  Future<List<NotificationItem>> _loadNotifications({
    bool forceRefresh = false,
  }) {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return Future.value(const []);
    }
    return ref
        .read(backendRepositoryProvider)
        .notifications(token, forceRefresh: forceRefresh);
  }

  Future<void> _refresh() async {
    final future = _loadNotifications(forceRefresh: true);
    if (!mounted) {
      return;
    }
    setState(() {
      _notificationsFuture = future;
    });
    await future;
  }

  Future<void> _markRead(NotificationItem item) async {
    if (item.isRead) {
      return;
    }
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return;
    }
    await ref
        .read(backendRepositoryProvider)
        .markNotificationRead(token, item.id);
    await _refresh();
  }

  Future<void> _markAllRead() async {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return;
    }
    await ref.read(backendRepositoryProvider).markAllNotificationsRead(token);
    await _refresh();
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

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<NotificationItem>>(
      future: _notificationsFuture,
      builder: (context, snapshot) {
        final notifications = snapshot.data ?? const <NotificationItem>[];
        final sections = _groupNotifications(notifications);

        return Column(
          children: [
            TestKeys.semantics(
              TestKeys.memberNotificationsHeader,
              _NotificationsHeader(
                key: TestKeys.memberNotificationsHeader,
                showMarkAllRead: notifications.any((item) => !item.isRead),
                onMarkAllRead: _markAllRead,
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _refresh,
                child: ListView(
                  padding: EdgeInsets.zero,
                  children: [
                    Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (snapshot.connectionState == ConnectionState.waiting)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 48),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (snapshot.hasError)
                      EmptyStateCard(
                        icon: Icons.error_outline_rounded,
                        title: 'Failed to load notifications',
                        message: describeError(ref, snapshot.error),
                      )
                    else if (notifications.isEmpty)
                      TestKeys.semantics(
                        TestKeys.memberNotificationsEmpty,
                        const EmptyStateCard(
                          key: TestKeys.memberNotificationsEmpty,
                          icon: Icons.notifications_none_rounded,
                          title: 'No notifications yet',
                          message:
                              'Booking and delivery updates will appear here once activity starts.',
                        ),
                      )
                    else
                      ...sections.expand(
                        (section) => [
                          Text(
                            section.label,
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(
                                  color: AppColors.textSecondary,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                          const SizedBox(height: 12),
                          ...section.items.map(
                            (item) => Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: _NotificationCard(
                                item: item,
                                onTap: () => _openNotification(item),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                        ],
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

  List<_NotificationSection> _groupNotifications(List<NotificationItem> items) {
    final now = philippineNow();
    final sections = <String, List<NotificationItem>>{};

    for (final item in items) {
      final parsed = parsePhilippineDisplayDateTime(item.createdAt);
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
    final today = DateTime(now.year, now.month, now.day);
    final current = DateTime(value.year, value.month, value.day);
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
    return DateFormat('MMMM yyyy').format(value);
  }
}

class _NotificationsHeader extends StatelessWidget {
  const _NotificationsHeader({
    required this.showMarkAllRead,
    required this.onMarkAllRead,
    super.key,
  });

  final bool showMarkAllRead;
  final VoidCallback onMarkAllRead;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          const SizedBox(width: 96),
          Expanded(
            child: Text(
              'Notifications',
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          SizedBox(
            width: 96,
            child: Align(
              alignment: Alignment.centerRight,
              child: showMarkAllRead
                  ? TestKeys.semantics(
                      TestKeys.notificationsMarkAllRead,
                      TextButton(
                        key: TestKeys.notificationsMarkAllRead,
                        onPressed: onMarkAllRead,
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.primary,
                          padding: EdgeInsets.zero,
                        ),
                        child: const Text('Mark All Read'),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ),
        ],
      ),
    );
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({required this.item, required this.onTap});

  final NotificationItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final meta = _notificationPresentation(item);

    return TestKeys.semantics(
      TestKeys.notificationItem(item.id),
      InkWell(
        key: TestKeys.notificationItem(item.id),
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: SurfaceCard(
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
                            item.title,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          _formatTimestamp(item.createdAt),
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: AppColors.textTertiary),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      item.body,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.textSecondary,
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
    );
  }

  _NotificationPresentation _notificationPresentation(NotificationItem item) {
    final title = item.title.toLowerCase();
    if (title.contains('delivered')) {
      return const _NotificationPresentation(
        icon: Icons.check_circle_outline_rounded,
        background: AppColors.tealTint,
        foreground: AppColors.teal,
      );
    }
    if (title.contains('picked up')) {
      return const _NotificationPresentation(
        icon: Icons.check_circle_outline_rounded,
        background: AppColors.tealTint,
        foreground: AppColors.teal,
      );
    }
    if (title.contains('failed')) {
      return const _NotificationPresentation(
        icon: Icons.warning_amber_rounded,
        background: AppColors.amberTint,
        foreground: AppColors.amber,
      );
    }
    if (title.contains('delivery') || title.contains('rider')) {
      return const _NotificationPresentation(
        icon: Icons.local_shipping_outlined,
        background: AppColors.surfaceAlt,
        foreground: AppColors.textSecondary,
      );
    }
    if (title.contains('booking')) {
      return const _NotificationPresentation(
        icon: Icons.assignment_outlined,
        background: AppColors.surfaceAlt,
        foreground: AppColors.textSecondary,
      );
    }
    return const _NotificationPresentation(
      icon: Icons.inventory_2_outlined,
      background: AppColors.amberTint,
      foreground: AppColors.amber,
    );
  }

  String _formatTimestamp(String raw) {
    final parsed = parsePhilippineDisplayDateTime(raw);
    if (parsed == null) {
      return raw;
    }
    final now = philippineNow();
    final today = DateTime(now.year, now.month, now.day);
    final current = DateTime(parsed.year, parsed.month, parsed.day);
    if (today.difference(current).inDays == 0) {
      return DateFormat('h:mm a').format(parsed);
    }
    return DateFormat('MMM d, h:mm a').format(parsed);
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
