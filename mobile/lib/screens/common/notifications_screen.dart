import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../services/notification_routes.dart';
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
    final content = FutureBuilder<List<NotificationItem>>(
      future: _notificationsFuture,
      builder: (context, snapshot) {
        final notifications = snapshot.data ?? const <NotificationItem>[];
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              CenteredTitleBar(
                title: widget.title,
                leading: widget.embeddedInShell
                    ? null
                    : IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(
                          Icons.arrow_back_ios_new_rounded,
                          size: 18,
                        ),
                      ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (notifications.any((item) => !item.isRead))
                      Align(
                        alignment: Alignment.centerRight,
                        child: TestKeys.semantics(
                          TestKeys.notificationsMarkAllRead,
                          TextButton(
                            key: TestKeys.notificationsMarkAllRead,
                            onPressed: _markAllRead,
                            child: Text(widget.markAllReadLabel),
                          ),
                        ),
                      ),
                    if (snapshot.connectionState == ConnectionState.waiting)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 48),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (snapshot.hasError)
                      EmptyStateCard(
                        icon: Icons.error_outline_rounded,
                        title: 'Failed to load notifications',
                        message: '${snapshot.error}',
                      )
                    else if (notifications.isEmpty)
                      const EmptyStateCard(
                        icon: Icons.notifications_none_rounded,
                        title: 'No notifications yet',
                        message:
                            'Core events will appear here once the workflow is active.',
                      )
                    else
                      ...notifications.map(
                        (item) => Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: TestKeys.semantics(
                            TestKeys.notificationItem(item.id),
                            InkWell(
                              key: TestKeys.notificationItem(item.id),
                              onTap: () => _openNotification(item),
                              borderRadius: BorderRadius.circular(16),
                              child: SurfaceCard(
                                tint: item.isRead
                                    ? null
                                    : const Color(0xFFFFF3F4),
                                borderColor: item.isRead
                                    ? null
                                    : const Color(0xFFF5C2C7),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      width: 10,
                                      height: 10,
                                      margin: const EdgeInsets.only(top: 6),
                                      decoration: BoxDecoration(
                                        color: item.isRead
                                            ? const Color(0xFFD0D5DD)
                                            : const Color(0xFFD33F49),
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            item.title,
                                            style: Theme.of(
                                              context,
                                            ).textTheme.titleMedium,
                                          ),
                                          const SizedBox(height: 4),
                                          Text(item.body),
                                          const SizedBox(height: 8),
                                          Text(
                                            _formatTimestamp(item.createdAt),
                                            style: Theme.of(
                                              context,
                                            ).textTheme.bodySmall,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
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

    if (widget.embeddedInShell) {
      return content;
    }

    return AppShell(child: content);
  }

  String _formatTimestamp(String raw) {
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) {
      return raw;
    }
    return DateFormat('MMM d, h:mm a').format(parsed.toLocal());
  }
}
