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
      return;
    }
    setState(() {
      _initialLoading = true;
      _error = null;
    });
    try {
      final page = await ref
          .read(backendRepositoryProvider)
          .notifications(token, limit: _pageSize, offset: 0, forceRefresh: true);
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
    try {
      await ref.read(backendRepositoryProvider).markAllNotificationsRead(token);
    } catch (error) {
      if (!mounted) {
        return;
      }
      _showError(error);
    }
  }

  Future<void> _dismiss(NotificationItem item) async {
    final token = _token;
    setState(() => _items.removeWhere((i) => i.id == item.id));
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

  @override
  Widget build(BuildContext context) {
    final sections = _groupNotifications(_items);

    return Column(
      children: [
        TestKeys.semantics(
          TestKeys.memberNotificationsHeader,
          _NotificationsHeader(
            key: TestKeys.memberNotificationsHeader,
            showMarkAllRead: _items.any((item) => !item.isRead),
            showClearAll: _items.isNotEmpty,
            onMarkAllRead: _markAllRead,
            onClearAll: _clearAll,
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
                      else ...[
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
                                child: Dismissible(
                                  key: ValueKey('notification-dismiss-${item.id}'),
                                  direction: DismissDirection.endToStart,
                                  onDismissed: (_) => _dismiss(item),
                                  background: const _DismissBackground(),
                                  child: _NotificationCard(
                                    item: item,
                                    onTap: () => _openNotification(item),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],
                        ),
                        if (_hasMore)
                          Center(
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
                      ],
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
    required this.showClearAll,
    required this.onMarkAllRead,
    required this.onClearAll,
    super.key,
  });

  final bool showMarkAllRead;
  final bool showClearAll;
  final VoidCallback onMarkAllRead;
  final VoidCallback onClearAll;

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
          SizedBox(
            width: 96,
            child: Align(
              alignment: Alignment.centerLeft,
              child: showClearAll
                  ? TestKeys.semantics(
                      TestKeys.notificationsClearAll,
                      TextButton(
                        key: TestKeys.notificationsClearAll,
                        onPressed: onClearAll,
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.textSecondary,
                          padding: EdgeInsets.zero,
                        ),
                        child: const Text('Clear All'),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ),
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

class _DismissBackground extends StatelessWidget {
  const _DismissBackground();

  @override
  Widget build(BuildContext context) {
    return Container(
      alignment: Alignment.centerRight,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(16),
      ),
      child: const Icon(Icons.delete_outline_rounded, color: Colors.white),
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
