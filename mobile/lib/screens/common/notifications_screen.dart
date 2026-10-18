import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../services/notification_routes.dart';
import '../../utils/error_messages.dart';
import '../../utils/philippine_time.dart';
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
      final page = await ref
          .read(backendRepositoryProvider)
          .notifications(
            token,
            limit: _pageSize,
            offset: 0,
            forceRefresh: true,
          );
      if (!mounted) {
        return;
      }
      setState(() {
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
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Clear all'),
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
    final content = Column(
      children: [
        CenteredTitleBar(
          title: widget.title,
          leading: widget.embeddedInShell
              ? null
              : IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
                ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              children: [
                if (_items.isNotEmpty)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      TestKeys.semantics(
                        TestKeys.notificationsClearAll,
                        TextButton(
                          key: TestKeys.notificationsClearAll,
                          onPressed: _clearAll,
                          child: const Text('Clear all'),
                        ),
                      ),
                      if (hasUnread)
                        TestKeys.semantics(
                          TestKeys.notificationsMarkAllRead,
                          TextButton(
                            key: TestKeys.notificationsMarkAllRead,
                            onPressed: _markAllRead,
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
                  EmptyStateCard(
                    icon: Icons.error_outline_rounded,
                    title: 'Failed to load notifications',
                    message: describeError(ref, _error),
                  )
                else if (_items.isEmpty)
                  const EmptyStateCard(
                    icon: Icons.notifications_none_rounded,
                    title: 'No notifications yet',
                    message:
                        'Core events will appear here once the workflow is active.',
                  )
                else ...[
                  ..._items.map(
                    (item) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Dismissible(
                        key: ValueKey('notification-dismiss-${item.id}'),
                        direction: DismissDirection.endToStart,
                        onDismissed: (_) => _dismiss(item),
                        background: const _DismissBackground(),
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

  String _formatTimestamp(String raw) {
    return formatPhilippineRaw(raw, 'MMM d, h:mm a');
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
        color: const Color(0xFFD33F49),
        borderRadius: BorderRadius.circular(16),
      ),
      child: const Icon(Icons.delete_outline_rounded, color: Colors.white),
    );
  }
}
