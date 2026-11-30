import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../config/design_tokens.dart';
import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../utils/error_messages.dart';
import '../../utils/philippine_time.dart';
import '../../utils/status_palette.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/live_refresh.dart';

class MemberOrdersScreen extends ConsumerStatefulWidget {
  const MemberOrdersScreen({super.key});

  @override
  ConsumerState<MemberOrdersScreen> createState() => _MemberOrdersScreenState();
}

class _MemberOrdersScreenState extends ConsumerState<MemberOrdersScreen>
    with LiveRefreshMixin {
  late Future<List<BookingSummary>> _ordersFuture;
  String _filter = 'all';
  final TextEditingController _searchController = TextEditingController();
  bool _searchOpen = false;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _ordersFuture = _load();
    startLiveRefresh();
  }

  @override
  Future<void> onLiveRefresh() => _silentRefresh();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _toggleSearch() {
    setState(() {
      _searchOpen = !_searchOpen;
      if (!_searchOpen) {
        _searchController.clear();
        _searchQuery = '';
      }
    });
  }

  Future<List<BookingSummary>> _load({bool forceRefresh = false}) {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return Future.error('You need to sign in again.');
    }
    return ref
        .read(backendRepositoryProvider)
        .memberBookings(token, forceRefresh: forceRefresh)
        .then((page) => page.items);
  }

  Future<void> _openNewBooking() async {
    await context.push<bool>('/member/bookings/new');
    if (!mounted) {
      return;
    }
    await _refresh();
  }

  Future<void> _refresh() async {
    final future = _load(forceRefresh: true);
    if (!mounted) {
      return;
    }
    setState(() {
      _ordersFuture = future;
    });
    await future;
  }

  /// Retry from the error card.
  ///
  /// The FutureBuilder already renders the outcome, including a second
  /// failure, so the error is dropped here; otherwise a retry while still
  /// offline would surface as an uncaught async error from the button.
  Future<void> _retry() async {
    try {
      await _refresh();
    } catch (_) {
      // Already shown by the FutureBuilder's error branch.
    }
  }

  /// Background refresh: swaps in already-resolved data so the list does not
  /// flash back through its loading state on every poll.
  Future<void> _silentRefresh() async {
    final orders = await _load(forceRefresh: true);
    if (!mounted) {
      return;
    }
    setState(() {
      _ordersFuture = Future<List<BookingSummary>>.value(orders);
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<BookingSummary>>(
      future: _ordersFuture,
      builder: (context, snapshot) {
        final allOrders = snapshot.data ?? const <BookingSummary>[];
        final orders = _filtered(allOrders);
        return Column(
          children: [
            TestKeys.semantics(
              TestKeys.memberOrdersHeader,
              CenteredTitleBar(
                key: TestKeys.memberOrdersHeader,
                title: 'Orders',
                trailing: TestKeys.semantics(
                  TestKeys.memberOrdersRefresh,
                  IconButton(
                    key: TestKeys.memberOrdersRefresh,
                    onPressed: _toggleSearch,
                    icon: Icon(
                      _searchOpen ? Icons.close_rounded : Icons.search_rounded,
                      size: 20,
                    ),
                  ),
                ),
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
                          if (_searchOpen) ...[
                            TestKeys.semantics(
                              TestKeys.memberOrdersSearch,
                              TextField(
                                key: TestKeys.memberOrdersSearch,
                                controller: _searchController,
                                autofocus: true,
                                textInputAction: TextInputAction.search,
                                onChanged: (value) =>
                                    setState(() => _searchQuery = value),
                                decoration: InputDecoration(
                                  isDense: true,
                                  hintText:
                                      'Search by reference, recipient, address',
                                  prefixIcon: const Icon(
                                    Icons.search_rounded,
                                    size: 20,
                                  ),
                                  suffixIcon: _searchQuery.isEmpty
                                      ? null
                                      : TestKeys.semantics(
                                          TestKeys.memberOrdersSearchClear,
                                          IconButton(
                                            key: TestKeys
                                                .memberOrdersSearchClear,
                                            icon: const Icon(
                                              Icons.clear_rounded,
                                              size: 18,
                                            ),
                                            onPressed: () {
                                              _searchController.clear();
                                              setState(() => _searchQuery = '');
                                            },
                                          ),
                                        ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                          ],
                          _FilterRow(
                            selected: _filter,
                            onSelected: (value) =>
                                setState(() => _filter = value),
                          ),
                          const SizedBox(height: 18),
                          if (snapshot.connectionState ==
                              ConnectionState.waiting)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 48),
                              child: Center(child: CircularProgressIndicator()),
                            )
                          else if (snapshot.hasError)
                            TestKeys.semantics(
                              TestKeys.memberOrdersError,
                              EmptyStateCard(
                                key: TestKeys.memberOrdersError,
                                icon: Icons.error_outline_rounded,
                                title: 'Unable to load orders',
                                message: describeError(ref, snapshot.error),
                                action: TestKeys.semantics(
                                  TestKeys.memberOrdersRetry,
                                  OutlinedButton(
                                    key: TestKeys.memberOrdersRetry,
                                    onPressed: _retry,
                                    child: const Text('Try again'),
                                  ),
                                ),
                              ),
                            )
                          // Nothing to filter yet: this account has never booked, so
                          // the state offers the first booking instead of telling
                          // the member their filter matched nothing.
                          else if (allOrders.isEmpty)
                            _FirstBookingEmptyState(onBook: _openNewBooking)
                          else if (orders.isEmpty)
                            TestKeys.semantics(
                              TestKeys.memberOrdersEmpty,
                              EmptyStateCard(
                                key: TestKeys.memberOrdersEmpty,
                                icon: Icons.inventory_2_outlined,
                                title: 'No orders found',
                                message: _searchQuery.trim().isEmpty
                                    ? 'Bookings that match this filter appear here.'
                                    : 'No bookings match your search. Try another '
                                          'reference, recipient or address.',
                              ),
                            )
                          else
                            ...orders.map(
                              (order) => Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: _OrderHistoryCard(
                                  order: order,
                                  onTap: () => context.push(
                                    '/member/bookings/${order.id}',
                                  ),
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

  List<BookingSummary> _filtered(List<BookingSummary> orders) {
    final query = _searchQuery.trim().toLowerCase();
    return orders.where((order) {
      final status = order.status;
      final matchesFilter = switch (_filter) {
        'active' => ![
          'delivered',
          'cancelled',
          'failed_attempt',
        ].contains(status),
        'delivered' => status == 'delivered',
        'cancelled' => status == 'cancelled',
        _ => true,
      };
      if (!matchesFilter) {
        return false;
      }
      if (query.isEmpty) {
        return true;
      }
      final haystack = [
        order.referenceCode,
        order.recipientName,
        order.dropoffAddress ?? '',
        order.pickupAddress ?? '',
      ].join(' ').toLowerCase();
      return haystack.contains(query);
    }).toList();
  }
}

/// First-run state for an account with no bookings at all.
///
/// The call to action sits under the card rather than in
/// [EmptyStateCard.action]: it is a full-width primary button with its own
/// automation id, and moving it into the slot would change both its layout
/// and the card it belongs to.
class _FirstBookingEmptyState extends StatelessWidget {
  const _FirstBookingEmptyState({required this.onBook});

  final VoidCallback onBook;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TestKeys.semantics(
          TestKeys.memberOrdersEmptyFirstRun,
          const EmptyStateCard(
            key: TestKeys.memberOrdersEmptyFirstRun,
            icon: Icons.local_shipping_rounded,
            title: 'No bookings yet',
            message:
                'You have not booked a delivery yet. Your orders will show up '
                'here once you do.',
          ),
        ),
        const SizedBox(height: 12),
        TestKeys.semantics(
          TestKeys.memberOrdersBookFirst,
          ElevatedButton.icon(
            key: TestKeys.memberOrdersBookFirst,
            onPressed: onBook,
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Book a Delivery'),
          ),
        ),
      ],
    );
  }
}

class _FilterRow extends StatelessWidget {
  const _FilterRow({required this.selected, required this.onSelected});

  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    const items = [
      ('all', 'All', TestKeys.memberOrdersFilterAll),
      ('active', 'Ongoing', TestKeys.memberOrdersFilterActive),
      ('delivered', 'Delivered', TestKeys.memberOrdersFilterDelivered),
      ('cancelled', 'Cancelled', TestKeys.memberOrdersFilterCancelled),
    ];

    return Row(
      children: [
        for (var index = 0; index < items.length; index++) ...[
          Expanded(
            child: TestKeys.semantics(
              items[index].$3,
              ChoiceChip(
                key: items[index].$3,
                showCheckmark: false,
                label: SizedBox(
                  width: double.infinity,
                  child: Text(
                    items[index].$2,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                labelPadding: EdgeInsets.zero,
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: const RoundedRectangleBorder(
                  borderRadius: BorderRadius.all(AppRadii.pill),
                ),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
                selected: selected == items[index].$1,
                onSelected: (_) => onSelected(items[index].$1),
              ),
            ),
          ),
          if (index != items.length - 1) const SizedBox(width: 8),
        ],
      ],
    );
  }
}

class _OrderHistoryCard extends StatelessWidget {
  const _OrderHistoryCard({required this.order, required this.onTap});

  final BookingSummary order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final date = DateTime.tryParse(order.deliveryDate);
    final dateLabel = date == null
        ? order.deliveryDate
        : formatPhilippineRaw(order.deliveryDate, 'MMM d');
    final status = statusStyleFor(order.status);
    // The Track button is offered only while there is something to track.
    final isClosed = closedOrderStatuses.contains(order.status);

    return TestKeys.semantics(
      TestKeys.memberOrderItem(order.id),
      InkWell(
        key: TestKeys.memberOrderItem(order.id),
        onTap: onTap,
        borderRadius: const BorderRadius.all(AppRadii.md),
        child: SurfaceCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      order.referenceCode,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  InfoPill(
                    label: formatStatusLabel(order.status),
                    backgroundColor: status.background,
                    foregroundColor: status.foreground,
                    icon: status.icon,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                order.recipientName,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  const Icon(
                    Icons.map_rounded,
                    size: 16,
                    color: AppColors.textTertiary,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      'Delivery date',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  const Icon(
                    Icons.calendar_today_rounded,
                    size: 15,
                    color: AppColors.textTertiary,
                  ),
                  const SizedBox(width: 7),
                  Text(dateLabel, style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
              if (!isClosed) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: TestKeys.semantics(
                    TestKeys.memberOrderTrack(order.id),
                    TextButton(
                      key: TestKeys.memberOrderTrack(order.id),
                      onPressed: onTap,
                      style: TextButton.styleFrom(
                        backgroundColor: AppColors.primaryTint,
                        foregroundColor: AppColors.primary,
                        shape: const RoundedRectangleBorder(
                          borderRadius: BorderRadius.all(AppRadii.sm),
                        ),
                      ),
                      child: const Text('Track Order ->'),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
