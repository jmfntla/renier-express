import '../../config/test_keys.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/design_tokens.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../utils/error_messages.dart';
import '../../widgets/app_ui.dart';

class NotificationPreferencesScreen extends ConsumerStatefulWidget {
  const NotificationPreferencesScreen({super.key});

  @override
  ConsumerState<NotificationPreferencesScreen> createState() =>
      _NotificationPreferencesScreenState();
}

class _NotificationPreferencesScreenState
    extends ConsumerState<NotificationPreferencesScreen> {
  late Future<NotificationPreferences> _future;
  NotificationPreferences? _prefs;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<NotificationPreferences> _load() async {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      throw Exception('You need to sign in again.');
    }
    final prefs = await ref
        .read(backendRepositoryProvider)
        .notificationPreferences(token, forceRefresh: true);
    _prefs = prefs;
    return prefs;
  }

  /// Re-runs the initial load. The failure this recovers from is usually a
  /// timeout against a cold backend, so the screen has to offer another
  /// attempt rather than making the user back out and come in again.
  void _retryLoad() {
    setState(() {
      _future = _load();
    });
  }

  Future<void> _update(String category, NotificationChannelPrefs next) async {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty || _saving) {
      return;
    }

    final previous = _prefs;
    // Optimistic update.
    setState(() {
      _saving = true;
      _prefs = _applyCategory(_prefs!, category, next);
    });

    try {
      final updated = await ref
          .read(backendRepositoryProvider)
          .updateNotificationPreferences(token, {category: next.toJson()});
      if (mounted) {
        setState(() => _prefs = updated);
      }
    } catch (error) {
      if (mounted) {
        setState(() => _prefs = previous);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(describeError(ref, error))));
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  static NotificationPreferences _applyCategory(
    NotificationPreferences prefs,
    String category,
    NotificationChannelPrefs next,
  ) {
    switch (category) {
      case 'booking':
        return prefs.copyWith(booking: next);
      case 'delivery':
        return prefs.copyWith(delivery: next);
      case 'account':
        return prefs.copyWith(account: next);
      case 'marketing':
        return prefs.copyWith(marketing: next);
      default:
        return prefs;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppShell(
      child: Column(
        children: [
          CenteredTitleBar(
            title: 'Notification Preferences',
            leading: TestKeys.semantics(
              TestKeys.notificationPrefsBack,
              IconButton(
                key: TestKeys.notificationPrefsBack,
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(LucideIcons.chevronLeft, size: 18),
              ),
            ),
          ),
          Expanded(
            child: FutureBuilder<NotificationPreferences>(
              future: _future,
              builder: (context, snapshot) {
                final prefs = _prefs ?? snapshot.data;
                if (snapshot.connectionState == ConnectionState.waiting &&
                    prefs == null) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError && prefs == null) {
                  // EmptyStateCard has no action slot, so the retry is
                  // composed beside it instead of widening the shared widget.
                  return Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TestKeys.semantics(
                          TestKeys.notificationPrefsError,
                          EmptyStateCard(
                            key: TestKeys.notificationPrefsError,
                            icon: LucideIcons.circleAlert,
                            title: 'Unable to load preferences',
                            message: describeError(ref, snapshot.error),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Center(
                          child: TestKeys.semantics(
                            TestKeys.notificationPrefsRetry,
                            OutlinedButton(
                              key: TestKeys.notificationPrefsRetry,
                              onPressed: _retryLoad,
                              child: const Text('Retry'),
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }
                if (prefs == null) {
                  return const SizedBox.shrink();
                }
                return ListView(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                  children: [
                    Text(
                      'Choose how you want to hear from Renier Express. In-app '
                      'notifications appear in your notifications tab; push '
                      'notifications are delivered to your device.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.textSecondary,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 16),
                    _CategoryCard(
                      category: 'booking',
                      title: 'Booking updates',
                      description:
                          'Confirmations, reschedules, and booking changes.',
                      prefs: prefs.booking,
                      onChanged: (next) => _update('booking', next),
                    ),
                    const SizedBox(height: 12),
                    _CategoryCard(
                      category: 'delivery',
                      title: 'Delivery updates',
                      description:
                          'Status changes, pickups, and proof of delivery.',
                      prefs: prefs.delivery,
                      onChanged: (next) => _update('delivery', next),
                    ),
                    const SizedBox(height: 12),
                    _CategoryCard(
                      category: 'account',
                      title: 'Account & security',
                      description:
                          'Sign-in, profile, and account-related alerts.',
                      prefs: prefs.account,
                      onChanged: (next) => _update('account', next),
                    ),
                    const SizedBox(height: 12),
                    _CategoryCard(
                      category: 'marketing',
                      title: 'Promotions',
                      description: 'News, offers, and announcements.',
                      prefs: prefs.marketing,
                      onChanged: (next) => _update('marketing', next),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryCard extends StatelessWidget {
  const _CategoryCard({
    required this.category,
    required this.title,
    required this.description,
    required this.prefs,
    required this.onChanged,
  });

  final String category;
  final String title;
  final String description;
  final NotificationChannelPrefs prefs;
  final ValueChanged<NotificationChannelPrefs> onChanged;

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: AppColors.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              description,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 6),
            TestKeys.semantics(
              TestKeys.notificationPreferencesSwitch(category, 'in_app'),
              SwitchListTile.adaptive(
                key: TestKeys.notificationPreferencesSwitch(category, 'in_app'),
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text('In-app'),
                value: prefs.inApp,
                onChanged: (value) => onChanged(prefs.copyWith(inApp: value)),
              ),
            ),
            TestKeys.semantics(
              TestKeys.notificationPreferencesSwitch(category, 'push'),
              SwitchListTile.adaptive(
                key: TestKeys.notificationPreferencesSwitch(category, 'push'),
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text('Push'),
                value: prefs.push,
                onChanged: (value) => onChanged(prefs.copyWith(push: value)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
