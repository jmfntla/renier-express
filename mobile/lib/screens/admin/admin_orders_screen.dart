import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../config/design_tokens.dart';
import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../services/backend_repository.dart';
import '../../utils/error_messages.dart';
import '../../utils/philippine_time.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/live_refresh.dart';

enum _AdminManageTab { batches, members, riders, orders }

class AdminOrdersScreen extends ConsumerStatefulWidget {
  const AdminOrdersScreen({super.key, this.initialTab = 'batches'});

  final String initialTab;

  @override
  ConsumerState<AdminOrdersScreen> createState() => _AdminOrdersScreenState();
}

class _AdminOrdersScreenState extends ConsumerState<AdminOrdersScreen>
    with LiveRefreshMixin {
  /// The generate-batches FAB floats over the list, so the tabs that show it
  /// reserve its height plus its margin at the bottom of the scrolling
  /// content. Without this the last card's stat row sits under the button at
  /// every scroll offset and its stop count is never readable.
  static const double _fabClearance = 72;

  late Future<_AdminManageData> _manageFuture;
  late _AdminManageTab _selectedTab;
  late final TextEditingController _searchController;

  DateTime? _batchDateFilter;
  String _batchStatusFilter = 'all';
  String _memberFilter = 'all';
  String _riderFilter = 'all';
  String _orderFilter = 'all';
  DateTime? _orderDateFilter;
  int _batchItemsShown = 20;
  int _orderItemsShown = 20;
  bool _isLoadingMoreOrders = false;
  final Map<_AdminManageTab, String> _searchQueries = {
    _AdminManageTab.batches: '',
    _AdminManageTab.members: '',
    _AdminManageTab.riders: '',
    _AdminManageTab.orders: '',
  };

  @override
  void initState() {
    super.initState();
    _selectedTab = _tabFromKey(widget.initialTab);
    _batchDateFilter = philippineToday();
    _orderDateFilter = philippineToday();
    _searchController = TextEditingController(
      text: _searchQueryFor(_selectedTab),
    );
    _manageFuture = _load();
    startLiveRefresh();
  }

  @override
  Future<void> onLiveRefresh() => _silentRefresh();

  /// Asks the server for a larger page. The button previously widened a local
  /// `.take()` over rows that had all been downloaded already.
  Future<void> _loadMoreOrders() async {
    if (_isLoadingMoreOrders) {
      return;
    }
    setState(() {
      _isLoadingMoreOrders = true;
      _orderItemsShown += 20;
    });
    try {
      await _silentRefresh();
    } finally {
      if (mounted) {
        setState(() => _isLoadingMoreOrders = false);
      }
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<_AdminManageData> _load({bool forceRefresh = false}) async {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return Future.error('You need to sign in again.');
    }

    final repository = ref.read(backendRepositoryProvider);
    final batchDate = _batchDateQueryValue();

    // Orders are paged and searched by the database. This screen used to pull
    // every order in the system and slice it locally, so "Load More" moved a
    // counter rather than fetching anything.
    final results = await Future.wait([
      repository.adminBookings(
        token,
        forceRefresh: forceRefresh,
        limit: _orderItemsShown,
        offset: 0,
        search: _searchQueryFor(_AdminManageTab.orders),
      ),
      repository.adminMembers(token, forceRefresh: forceRefresh),
      repository.adminRiders(token, forceRefresh: forceRefresh),
      repository.batches(token, date: batchDate, forceRefresh: forceRefresh),
    ]);

    final ordersPage = results[0] as ResultPage<BookingSummary>;
    return _AdminManageData(
      orders: ordersPage.items,
      ordersTotal: ordersPage.total,
      ordersHasMore: ordersPage.hasMore,
      members: results[1] as List<AdminMemberSummary>,
      riders: results[2] as List<AdminRiderSummary>,
      batches: results[3] as List<BatchSummary>,
    );
  }

  Future<void> _refresh() async {
    final future = _load(forceRefresh: true);
    if (!mounted) {
      return;
    }
    setState(() {
      _manageFuture = future;
    });
    await future;
  }

  /// Background refresh: swaps in already-resolved data so the list does not
  /// flash back through its loading state on every poll.
  Future<void> _silentRefresh() async {
    final data = await _load(forceRefresh: true);
    if (!mounted) {
      return;
    }
    setState(() {
      _manageFuture = Future<_AdminManageData>.value(data);
    });
  }

  Future<void> _reloadBatchesForDate(DateTime? date) async {
    setState(() {
      _batchDateFilter = date;
      _batchItemsShown = 20;
      _manageFuture = _load(forceRefresh: true);
    });
    await _manageFuture;
  }

  Future<void> _generateBatches() async {
    await context.push('/admin/batches/generate');
    if (!mounted) {
      return;
    }
    await _refresh();
  }

  Future<void> _assignBatch(
    BatchSummary batch,
    List<AdminRiderSummary> riders,
  ) async {
    final availableRiders = [...riders]
      ..sort((left, right) {
        final leftRank = left.status == 'available' ? 0 : 1;
        final rightRank = right.status == 'available' ? 0 : 1;
        if (leftRank != rightRank) {
          return leftRank - rightRank;
        }
        return left.fullName.compareTo(right.fullName);
      });

    final selectedRider = await showModalBottomSheet<AdminRiderSummary>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) =>
          _BatchRiderAssignmentSheet(batch: batch, riders: availableRiders),
    );
    if (selectedRider == null || !mounted) {
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return;
    }

    try {
      await ref
          .read(backendRepositoryProvider)
          .updateBatch(
            token,
            batch.id,
            assignedRiderId: selectedRider.id,
            isConfirmed: true,
          );
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            'Assigned ${selectedRider.fullName} to ${batch.displayCode}.',
          ),
        ),
      );
      await _refresh();
    } catch (error) {
      if (!mounted) {
        return;
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(describeError(ref, error)),
        ),
      );
    }
  }

  Future<void> _reviewMember(AdminMemberSummary member) async {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty || !mounted) return;

    final result = await showModalBottomSheet<_MemberReviewResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _MemberReviewSheet(
        member: member,
        repository: ref.read(backendRepositoryProvider),
        accessToken: token,
      ),
    );

    if (result == null || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);

    if (result.approved) {
      await ref.read(backendRepositoryProvider).approveMember(token, member.id);
      messenger.showSnackBar(
        SnackBar(content: Text('${member.fullName} approved')),
      );
    } else {
      await ref
          .read(backendRepositoryProvider)
          .rejectMember(token, member.id, rejectionReason: result.reason);
      messenger.showSnackBar(
        SnackBar(content: Text('${member.fullName} rejected')),
      );
    }

    await _refresh();
  }

  Future<void> _suspendMember(AdminMemberSummary member) async {
    final confirmed = await showAppConfirmationDialog(
      context: context,
      title: 'Suspend member',
      message: 'Suspend ${member.fullName} from new bookings?',
      confirmLabel: 'Suspend',
      destructive: true,
    );
    if (!confirmed || !mounted) {
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return;
    }

    await ref
        .read(backendRepositoryProvider)
        .suspendMember(
          token,
          member.id,
          reason: 'This account has been suspended by an admin.',
        );
    messenger.showSnackBar(
      SnackBar(content: Text('${member.fullName} suspended')),
    );
    await _refresh();
  }

  Future<void> _reactivateMember(AdminMemberSummary member) async {
    final messenger = ScaffoldMessenger.of(context);
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return;
    }

    await ref
        .read(backendRepositoryProvider)
        .reactivateMember(token, member.id);
    messenger.showSnackBar(
      SnackBar(content: Text('${member.fullName} reactivated')),
    );
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_AdminManageData>(
      future: _manageFuture,
      builder: (context, snapshot) {
        final data = snapshot.data ?? _AdminManageData.empty();
        final showsGenerateFab = _selectedTab == _AdminManageTab.batches;
        return Scaffold(
          backgroundColor: AppColors.background,
          floatingActionButton: showsGenerateFab
              ? TestKeys.semantics(
                  TestKeys.adminGenerateBatches,
                  FloatingActionButton(
                    key: TestKeys.adminGenerateBatches,
                    onPressed: _generateBatches,
                    backgroundColor: const Color(0xFFC5343E),
                    foregroundColor: Colors.white,
                    child: const Icon(Icons.add_rounded),
                  ),
                )
              : null,
          body: SafeArea(
            child: Column(
              children: [
                CenteredTitleBar(
                  // Manage is a root tab: nothing sits under it on the stack,
                  // so there is nothing to go back to. The arrow that used to
                  // be here went sideways to the Home tab, which the nav bar
                  // below already does (F7).
                  title: _titleForTab(_selectedTab),
                  trailing: IconButton(
                    onPressed: _refresh,
                    icon: const Icon(Icons.refresh_rounded, size: 20),
                  ),
                ),
                _ManageTabBar(
                  selected: _selectedTab,
                  onSelected: _handleTabSelected,
                ),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: _refresh,
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: EdgeInsets.fromLTRB(
                        16,
                        12,
                        16,
                        showsGenerateFab ? 24 + _fabClearance : 24,
                      ),
                      children: [
                        snapshot.connectionState == ConnectionState.waiting
                            ? const Padding(
                                padding: EdgeInsets.symmetric(vertical: 56),
                                child: Center(
                                    child: CircularProgressIndicator()),
                              )
                            : snapshot.hasError
                            ? EmptyStateCard(
                                icon: Icons.error_outline_rounded,
                                title: 'Unable to load management data',
                                message: describeError(ref, snapshot.error),
                              )
                            : _buildTabContent(data),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildTabContent(_AdminManageData data) {
    switch (_selectedTab) {
      case _AdminManageTab.batches:
        return _buildBatchTab(data.batches, data.riders);
      case _AdminManageTab.members:
        return _buildMemberTab(data.members);
      case _AdminManageTab.riders:
        return _buildRiderTab(data.riders);
      case _AdminManageTab.orders:
        return _buildOrderTab(data);
    }
  }

  Widget _buildBatchTab(
    List<BatchSummary> batches,
    List<AdminRiderSummary> riders,
  ) {
    final filtered = _filteredBatches(batches);
    final visible = filtered.take(_batchItemsShown).toList();
    final hasMore = filtered.length > _batchItemsShown;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SearchField(
          fieldKey: ValueKey('admin-manage-search-${_selectedTab.name}'),
          controller: _searchController,
          hintText: 'Search',
          onChanged: (value) =>
              setState(() => _searchQueries[_selectedTab] = value),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _DateFilterButton(
                selectedDate: _batchDateFilter,
                onDateChanged: _reloadBatchesForDate,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _FilterDropdown(
                fieldKey: ValueKey('batch-status-$_batchStatusFilter'),
                value: _batchStatusFilter,
                items: const [
                  ('all', 'All Status'),
                  ('draft', 'Unassigned'),
                  ('assigned', 'Assigned'),
                  ('active', 'In Progress'),
                  ('completed', 'Completed'),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setState(() {
                      _batchStatusFilter = value;
                      _batchItemsShown = 20;
                    });
                  }
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          '${filtered.length} batch${filtered.length == 1 ? '' : 'es'}',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: AppColors.textTertiary,
          ),
        ),
        const SizedBox(height: 12),
        if (visible.isEmpty)
          const EmptyStateCard(
            icon: Icons.grid_view_rounded,
            title: 'No batches found',
            message: 'Batches matching this view will appear here.',
          )
        else ...[
          ...visible.map(
            (batch) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _BatchManagementCard(
                batch: batch,
                onView: () => context.push('/admin/batches/${batch.id}'),
                onAssign: () => _assignBatch(batch, riders),
              ),
            ),
          ),
          if (hasMore)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: OutlinedButton(
                onPressed: () =>
                    setState(() => _batchItemsShown += 20),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                child: Text(
                  'Load More (${filtered.length - _batchItemsShown} remaining)',
                ),
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildMemberTab(List<AdminMemberSummary> members) {
    final filtered = _filteredMembers(members);
    final pendingCount = members.where(_isPendingMember).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SearchField(
          fieldKey: ValueKey('admin-manage-search-${_selectedTab.name}'),
          controller: _searchController,
          hintText: 'Search',
          onChanged: (value) =>
              setState(() => _searchQueries[_selectedTab] = value),
        ),
        const SizedBox(height: 12),
        _FilterDropdown(
          fieldKey: ValueKey('member-filter-$_memberFilter'),
          value: _memberFilter,
          items: const [
            ('all', 'All Members'),
            ('verified', 'Verified'),
            ('pending', 'Pending'),
            ('suspended', 'Suspended'),
          ],
          onChanged: (value) {
            if (value != null) {
              setState(() => _memberFilter = value);
            }
          },
        ),
        if (pendingCount > 0) ...[
          const SizedBox(height: 14),
          _PendingBanner(
            count: pendingCount,
            onReviewNow: () => setState(() => _memberFilter = 'pending'),
          ),
        ],
        const SizedBox(height: 16),
        if (filtered.isEmpty)
          const EmptyStateCard(
            icon: Icons.person_outline_rounded,
            title: 'No members found',
            message: 'Members matching this filter will appear here.',
          )
        else
          ...filtered.map(
            (member) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _MemberManagementCard(
                member: member,
                onReview: _isPendingMember(member)
                    ? () => _reviewMember(member)
                    : null,
                onSuspend:
                    member.registrationStatus == 'approved' && member.isActive
                    ? () => _suspendMember(member)
                    : null,
                onReactivate: !member.isActive
                    ? () => _reactivateMember(member)
                    : null,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildRiderTab(List<AdminRiderSummary> riders) {
    final filtered = _filteredRiders(riders);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SearchField(
          fieldKey: ValueKey('admin-manage-search-${_selectedTab.name}'),
          controller: _searchController,
          hintText: 'Search',
          onChanged: (value) =>
              setState(() => _searchQueries[_selectedTab] = value),
        ),
        const SizedBox(height: 12),
        _FilterDropdown(
          fieldKey: ValueKey('rider-filter-$_riderFilter'),
          value: _riderFilter,
          items: const [
            ('all', 'All Riders'),
            ('on_route', 'On Route'),
            ('available', 'Available'),
            ('offline', 'Offline'),
          ],
          onChanged: (value) {
            if (value != null) {
              setState(() => _riderFilter = value);
            }
          },
        ),
        const SizedBox(height: 16),
        if (filtered.isEmpty)
          const EmptyStateCard(
            icon: Icons.electric_moped_outlined,
            title: 'No riders found',
            message: 'Riders matching this filter will appear here.',
          )
        else
          ...filtered.map(
            (rider) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _RiderManagementCard(rider: rider),
            ),
          ),
      ],
    );
  }

  /// True when the status/date chips narrow the page the server returned.
  /// The search box does not count: the server applies it, so `ordersTotal`
  /// already reflects it.
  bool get _hasLocalOrderFilter =>
      _orderFilter != 'all' || _orderDateFilter != null;

  /// The line above the order list. `ordersTotal` counts every order matching
  /// on the server, which is the honest answer only while the chips are off;
  /// once they narrow the downloaded page the only number this screen can
  /// stand behind is how many of the rows it holds matched. Printing the
  /// server total there is what put "218 orders" above "No orders found".
  String _orderCountLabel(_AdminManageData data, int matching) {
    final loaded = data.orders.length;
    final total = data.ordersTotal;
    if (!_hasLocalOrderFilter) {
      return data.ordersHasMore
          ? 'Showing $loaded of $total order${total == 1 ? '' : 's'}'
          : '$total order${total == 1 ? '' : 's'}';
    }
    if (data.ordersHasMore) {
      return '$matching of the first $loaded order${loaded == 1 ? '' : 's'} '
          'match this filter ($total in total)';
    }
    return '$matching of $loaded order${loaded == 1 ? '' : 's'} '
        'match this filter';
  }

  Widget _buildOrderTab(_AdminManageData data) {
    // The server already applied the text search and the page size; only the
    // status/date chips are still narrowed here.
    final visible = _filteredOrders(data.orders);
    final hasMore = data.ordersHasMore;
    final remaining = data.ordersTotal - data.orders.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _SearchField(
          fieldKey: ValueKey('admin-manage-search-${_selectedTab.name}'),
          controller: _searchController,
          hintText: 'Search',
          onChanged: (value) =>
              setState(() => _searchQueries[_selectedTab] = value),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _DateFilterButton(
                selectedDate: _orderDateFilter,
                onDateChanged: (date) => setState(() {
                  _orderDateFilter = date;
                  _orderItemsShown = 20;
                }),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _FilterDropdown(
                fieldKey: ValueKey('order-status-filter-$_orderFilter'),
                value: _orderFilter,
                items: const [
                  ('all', 'All Status'),
                  ('active', 'Pending / In Transit'),
                  ('completed', 'Delivered'),
                  ('failed', 'Failed'),
                  ('cancelled', 'Cancelled'),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setState(() {
                      _orderFilter = value;
                      _orderItemsShown = 20;
                    });
                  }
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          _orderCountLabel(data, visible.length),
          key: const ValueKey('admin.manage.orders.count'),
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: AppColors.textTertiary,
          ),
        ),
        const SizedBox(height: 12),
        if (visible.isEmpty)
          EmptyStateCard(
            icon: Icons.inventory_2_outlined,
            title: 'No orders found',
            // A chip can filter a whole page away while later pages still
            // hold matches, so say that rather than implying there are none.
            message: hasMore
                ? 'None of the ${data.orders.length} orders loaded so far '
                      'match this filter. Load more to keep looking.'
                : 'Orders that match this filter will appear here.',
          )
        else
          ...visible.map(
            (order) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _AdminOrderManagementCard(
                order: order,
                onTap: () => context.push('/admin/bookings/${order.id}'),
              ),
            ),
          ),
        if (hasMore)
          Padding(
            // The cards carry their own 12px gap; the empty state does not.
            padding: EdgeInsets.only(
              top: visible.isEmpty ? 12 : 0,
              bottom: 12,
            ),
            child: OutlinedButton(
              onPressed: _isLoadingMoreOrders ? null : _loadMoreOrders,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              child: Text(
                _isLoadingMoreOrders
                    ? 'Loading…'
                    : 'Load More ($remaining remaining)',
              ),
            ),
          ),
      ],
    );
  }

  List<BatchSummary> _filteredBatches(List<BatchSummary> batches) {
    return batches.where((batch) {
      final query = _searchQueryFor(
        _AdminManageTab.batches,
      ).trim().toLowerCase();
      final matchesQuery =
          query.isEmpty ||
          batch.displayCode.toLowerCase().contains(query) ||
          batch.hub.toLowerCase().contains(query) ||
          (batch.assignedRiderName ?? '').toLowerCase().contains(query);
      final matchesStatus =
          _batchStatusFilter == 'all' ||
          _normalizeFilterValue(batch.status) == _batchStatusFilter;
      return matchesQuery && matchesStatus;
    }).toList();
  }

  List<AdminMemberSummary> _filteredMembers(List<AdminMemberSummary> members) {
    return members.where((member) {
      final query = _searchQueryFor(
        _AdminManageTab.members,
      ).trim().toLowerCase();
      final matchesQuery =
          query.isEmpty ||
          member.fullName.toLowerCase().contains(query) ||
          member.email.toLowerCase().contains(query) ||
          member.contactNumber.toLowerCase().contains(query);

      final status = _memberStatus(member);
      final matchesStatus = _memberFilter == 'all' || status == _memberFilter;
      return matchesQuery && matchesStatus;
    }).toList();
  }

  List<AdminRiderSummary> _filteredRiders(List<AdminRiderSummary> riders) {
    return riders.where((rider) {
      final query = _searchQueryFor(
        _AdminManageTab.riders,
      ).trim().toLowerCase();
      final matchesQuery =
          query.isEmpty ||
          rider.fullName.toLowerCase().contains(query) ||
          rider.contactNumber.toLowerCase().contains(query) ||
          rider.coverageZone.join(', ').toLowerCase().contains(query) ||
          (rider.currentBatchId ?? '').toLowerCase().contains(query);
      final matchesStatus =
          _riderFilter == 'all' ||
          _normalizeFilterValue(rider.status) == _riderFilter;
      return matchesQuery && matchesStatus;
    }).toList();
  }

  List<BookingSummary> _filteredOrders(List<BookingSummary> orders) {
    return orders.where((order) {
      final query = _searchQueryFor(
        _AdminManageTab.orders,
      ).trim().toLowerCase();
      final matchesQuery =
          query.isEmpty ||
          order.referenceCode.toLowerCase().contains(query) ||
          order.recipientName.toLowerCase().contains(query) ||
          (order.senderName ?? '').toLowerCase().contains(query) ||
          (order.pickupAddress ?? '').toLowerCase().contains(query) ||
          (order.dropoffAddress ?? '').toLowerCase().contains(query);

      final matchesStatus = switch (_orderFilter) {
        'active' =>
          !_isCompletedStatus(order.status) &&
              !_isFailedStatus(order.status) &&
              order.status != 'cancelled',
        'completed' => _isCompletedStatus(order.status),
        'failed' => _isFailedStatus(order.status),
        'cancelled' => order.status == 'cancelled',
        _ => true,
      };

      final bool matchesDate;
      if (_orderDateFilter == null) {
        matchesDate = true;
      } else {
        final orderDate = DateTime.tryParse(order.deliveryDate);
        matchesDate = orderDate != null &&
            DateUtils.isSameDay(orderDate, _orderDateFilter);
      }

      return matchesQuery && matchesStatus && matchesDate;
    }).toList();
  }

  String? _batchDateQueryValue() {
    if (_batchDateFilter == null) return null;
    return philippineDateKey(_batchDateFilter!);
  }

  bool _isPendingMember(AdminMemberSummary member) {
    return member.registrationStatus == 'pending';
  }

  String _memberStatus(AdminMemberSummary member) {
    if (_isPendingMember(member)) {
      return 'pending';
    }
    if (!member.isActive || member.registrationStatus == 'rejected') {
      return 'suspended';
    }
    return 'verified';
  }

  String _normalizeFilterValue(String value) {
    return value
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
  }

  String _searchQueryFor(_AdminManageTab tab) {
    return _searchQueries[tab] ?? '';
  }

  void _handleTabSelected(_AdminManageTab tab) {
    if (tab == _selectedTab) {
      return;
    }

    final nextQuery = _searchQueryFor(tab);
    setState(() => _selectedTab = tab);
    _searchController.value = TextEditingValue(
      text: nextQuery,
      selection: TextSelection.collapsed(offset: nextQuery.length),
    );
  }
}

class _ManageTabBar extends StatelessWidget {
  const _ManageTabBar({required this.selected, required this.onSelected});

  final _AdminManageTab selected;
  final ValueChanged<_AdminManageTab> onSelected;

  @override
  Widget build(BuildContext context) {
    Key keyForTab(_AdminManageTab tab) {
      return switch (tab) {
        _AdminManageTab.members => TestKeys.adminManageMembersTab,
        _AdminManageTab.batches => TestKeys.adminManageBatchesTab,
        _AdminManageTab.riders => const ValueKey('admin.manage.tab.riders'),
        _AdminManageTab.orders => const ValueKey('admin.manage.tab.orders'),
      };
    }

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          for (final item in const [
            (_AdminManageTab.batches, 'Batches'),
            (_AdminManageTab.members, 'Members'),
            (_AdminManageTab.riders, 'Riders'),
            (_AdminManageTab.orders, 'Orders'),
          ])
            Expanded(
              child: TestKeys.semantics(
                keyForTab(item.$1),
                InkWell(
                  key: keyForTab(item.$1),
                  onTap: () => onSelected(item.$1),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            item.$2,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(
                                  color: selected == item.$1
                                      ? AppColors.primary
                                      : AppColors.textSecondary,
                                  fontWeight: selected == item.$1
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                          ),
                        ),
                      ),
                      Container(
                        height: 2.5,
                        color: selected == item.$1
                            ? AppColors.primary
                            : Colors.transparent,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  const _SearchField({
    required this.fieldKey,
    required this.controller,
    required this.hintText,
    required this.onChanged,
  });

  final Key fieldKey;
  final TextEditingController controller;
  final String hintText;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return TestKeys.semantics(
      TestKeys.adminManageSearch,
      TextFormField(
        key: fieldKey,
        controller: controller,
        onChanged: onChanged,
        decoration: InputDecoration(
          hintText: hintText,
          suffixIcon: const Icon(
            Icons.search_rounded,
            color: AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _FilterDropdown extends StatelessWidget {
  const _FilterDropdown({
    this.fieldKey,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final Key? fieldKey;
  final String value;
  final List<(String, String)> items;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final labelStyle = Theme.of(context).textTheme.bodyMedium?.copyWith(
      color: AppColors.textPrimary,
    );

    return DropdownButtonFormField<String>(
      key: fieldKey,
      initialValue: value,
      onChanged: onChanged,
      isExpanded: true,
      icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 22),
      selectedItemBuilder: (context) => [
        for (final item in items)
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              item.$2,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: labelStyle,
            ),
          ),
      ],
      items: [
        for (final item in items)
          DropdownMenuItem<String>(
            value: item.$1,
            child: Text(
              item.$2,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: labelStyle,
            ),
          ),
      ],
      decoration: InputDecoration(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 10,
        ),
      ),
    );
  }
}

class _DateFilterButton extends StatelessWidget {
  const _DateFilterButton({
    required this.selectedDate,
    required this.onDateChanged,
  });

  final DateTime? selectedDate;
  final ValueChanged<DateTime?> onDateChanged;

  @override
  Widget build(BuildContext context) {
    final now = philippineToday();
    final String label;
    if (selectedDate == null) {
      label = 'All Dates';
    } else if (DateUtils.isSameDay(selectedDate!, now)) {
      label = 'Today';
    } else if (DateUtils.isSameDay(
      selectedDate!,
      now.add(const Duration(days: 1)),
    )) {
      label = 'Tomorrow';
    } else {
      label = formatPhilippineRaw(
        selectedDate!.toIso8601String(),
        'MMM d, yyyy',
        fallback: 'Selected',
      );
    }

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () async {
        final picked = await showDatePicker(
          context: context,
          initialDate: selectedDate ?? now,
          firstDate: DateTime(2024),
          lastDate: now.add(const Duration(days: 365)),
        );
        if (picked != null) {
          onDateChanged(picked);
        }
      },
      child: InputDecorator(
        decoration: const InputDecoration(
          contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.calendar_today_rounded,
              size: 16,
              color: AppColors.textSecondary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            if (selectedDate != null)
              GestureDetector(
                onTap: () => onDateChanged(null),
                child: const Padding(
                  padding: EdgeInsets.only(left: 4),
                  child: Icon(
                    Icons.close_rounded,
                    size: 16,
                    color: AppColors.textTertiary,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PendingBanner extends StatelessWidget {
  const _PendingBanner({required this.count, required this.onReviewNow});

  final int count;
  final VoidCallback onReviewNow;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 360;
        final title = Text(
          '$count pending verification${count == 1 ? '' : 's'}',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: AppColors.amber,
            fontWeight: FontWeight.w700,
          ),
        );
        final subtitle = Text(
          'New member registrations awaiting your review',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: AppColors.amber),
        );
        final button = ElevatedButton(
          onPressed: onReviewNow,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.amber,
            foregroundColor: Colors.white,
            minimumSize: const Size(0, 42),
            padding: const EdgeInsets.symmetric(horizontal: 14),
          ),
          child: const Text('Review Now'),
        );

        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.amberTint,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.amber),
          ),
          child: compact
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      color: AppColors.amber,
                      size: 22,
                    ),
                    const SizedBox(height: 10),
                    title,
                    const SizedBox(height: 4),
                    subtitle,
                    const SizedBox(height: 12),
                    button,
                  ],
                )
              : Row(
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      color: AppColors.amber,
                      size: 22,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [title, subtitle],
                      ),
                    ),
                    const SizedBox(width: 10),
                    button,
                  ],
                ),
        );
      },
    );
  }
}

class _ManagementCardFrame extends StatelessWidget {
  const _ManagementCardFrame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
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
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: child,
      ),
    );
  }
}

class _BatchManagementCard extends StatelessWidget {
  const _BatchManagementCard({required this.batch, this.onView, this.onAssign});

  final BatchSummary batch;
  final VoidCallback? onView;
  final VoidCallback? onAssign;

  bool get _needsAttention =>
      batch.status.toLowerCase() == 'draft' ||
      batch.assignedRiderId == null;

  @override
  Widget build(BuildContext context) {
    final statusKey = batch.status.toLowerCase();
    final statusPill = _batchStatusPalette(statusKey);
    // The stop count reads as part of the status, so it takes the same accent.
    final accent = statusPill.foreground;
    final hubLabel = formatStatusLabel(batch.hub);
    final theme = Theme.of(context);

    return _ManagementCardFrame(
      child: TestKeys.semantics(
        TestKeys.adminBatchCard(batch.id),
        InkWell(
          key: TestKeys.adminBatchCard(batch.id),
          onTap: onView,
          borderRadius: BorderRadius.circular(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          batch.displayCode,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Icon(
                              batch.assignedRiderName == null
                                  ? Icons.person_off_outlined
                                  : Icons.person_outline_rounded,
                              size: 15,
                              color: batch.assignedRiderName == null
                                  ? AppColors.primary
                                  : AppColors.textSecondary,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                batch.assignedRiderName ?? 'Not assigned',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: batch.assignedRiderName == null
                                      ? AppColors.primary
                                      : AppColors.textSecondary,
                                  fontWeight: batch.assignedRiderName == null
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      InfoPill(
                        label: hubLabel,
                        icon: Icons.place_outlined,
                        backgroundColor: AppColors.primaryTint,
                        foregroundColor: AppColors.primary,
                      ),
                      const SizedBox(height: 6),
                      InfoPill(
                        label: batch.displayStatus,
                        icon: statusPill.icon,
                        backgroundColor: statusPill.background,
                        foregroundColor: statusPill.foreground,
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(10),
                ),
                // The two indicators share whatever the total is not using.
                // Their words scale down rather than ellipsise, so a wider
                // count never costs a label its ending. The stop total keeps
                // its full width — it is the number that matters most here.
                child: Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: _StopIndicator(
                              icon: Icons.arrow_upward_rounded,
                              color: AppColors.teal,
                              label: 'Pickup',
                              count: batch.pickupCount,
                            ),
                          ),
                          Container(
                            width: 1,
                            height: 30,
                            margin: const EdgeInsets.symmetric(horizontal: 8),
                            color: AppColors.border,
                          ),
                          Flexible(
                            child: _StopIndicator(
                              icon: Icons.arrow_downward_rounded,
                              color: AppColors.primary,
                              label: 'Delivery',
                              count: batch.deliveryCount,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${batch.stopCount}',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: accent,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'stops',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              if (batch.totalDistanceKm != null ||
                  batch.estimatedDurationHours != null) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    if (batch.totalDistanceKm != null) ...[
                      Icon(Icons.straighten_rounded,
                          size: 14, color: AppColors.textTertiary),
                      const SizedBox(width: 4),
                      Text(
                        '${batch.totalDistanceKm!.toStringAsFixed(1)} km',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                    if (batch.totalDistanceKm != null &&
                        batch.estimatedDurationHours != null)
                      const SizedBox(width: 14),
                    if (batch.estimatedDurationHours != null) ...[
                      Icon(Icons.schedule_rounded,
                          size: 14, color: AppColors.textTertiary),
                      const SizedBox(width: 4),
                      Text(
                        '~${batch.estimatedDurationHours!.toStringAsFixed(1)} hrs',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
              if (onAssign != null) ...[
                const SizedBox(height: 12),
                TestKeys.semantics(
                  TestKeys.adminBatchAssign(batch.id),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      key: TestKeys.adminBatchAssign(batch.id),
                      onPressed: onAssign,
                      icon: Icon(
                        batch.assignedRiderId == null
                            ? Icons.person_add_alt_1_rounded
                            : Icons.swap_horiz_rounded,
                        size: 18,
                      ),
                      label: Text(
                        batch.assignedRiderId == null
                            ? 'Assign Rider'
                            : 'Reassign Rider',
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _needsAttention
                            ? AppColors.primary
                            : Color.lerp(
                                AppColors.primary, Colors.white, 0.12),
                        foregroundColor: Colors.white,
                        minimumSize: const Size.fromHeight(44),
                      ),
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

class _StopIndicator extends StatelessWidget {
  const _StopIndicator({
    required this.icon,
    required this.color,
    required this.label,
    required this.count,
  });

  final IconData icon;
  final Color color;
  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(width: 4),
        Text(
          '$count',
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            color: color,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(width: 3),
        // A wider count used to eat the label's box and ellipsise the longer
        // of the two words ("Delive..."). Scaling the word down keeps it whole
        // at any width the row can still fit the icon and count in.
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              label,
              maxLines: 1,
              softWrap: false,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _BatchRiderAssignmentSheet extends StatelessWidget {
  const _BatchRiderAssignmentSheet({required this.batch, required this.riders});

  final BatchSummary batch;
  final List<AdminRiderSummary> riders;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Assign rider to ${batch.displayCode}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            Text(
              'Choose the rider who should handle this batch. Confirming the assignment will also mark the batch ready for route work.',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),
            if (riders.isEmpty)
              const EmptyStateCard(
                icon: Icons.electric_moped_outlined,
                title: 'No riders available',
                message:
                    'Riders will appear here once their profiles are ready.',
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: riders.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final rider = riders[index];
                    final statusLabel = rider.status == 'available'
                        ? 'Available'
                        : formatStatusLabel(rider.status);
                    final subtitle = rider.coverageZone.isEmpty
                        ? rider.email
                        : '${rider.coverageZone.join(', ')} | ${rider.email}';

                    return TestKeys.semantics(
                      TestKeys.adminBatchAssignOption(rider.id),
                      ListTile(
                        key: TestKeys.adminBatchAssignOption(rider.id),
                        onTap: () => Navigator.of(context).pop(rider),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: const BorderSide(color: AppColors.border),
                        ),
                        tileColor: rider.status == 'available'
                            ? AppColors.tealTint
                            : AppColors.surface,
                        leading: CircleAvatar(
                          backgroundColor: rider.status == 'available'
                              ? AppColors.teal
                              : AppColors.surfaceAlt,
                          foregroundColor: rider.status == 'available'
                              ? Colors.white
                              : AppColors.textSecondary,
                          child: const Icon(Icons.electric_moped_rounded),
                        ),
                        title: Text(rider.fullName),
                        subtitle: Text(subtitle),
                        trailing: InfoPill(
                          label: statusLabel,
                          backgroundColor: rider.status == 'available'
                              ? AppColors.tealTint
                              : AppColors.surfaceAlt,
                          foregroundColor: rider.status == 'available'
                              ? AppColors.teal
                              : AppColors.textSecondary,
                        ),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MemberManagementCard extends StatelessWidget {
  const _MemberManagementCard({
    required this.member,
    this.onReview,
    this.onSuspend,
    this.onReactivate,
  });

  final AdminMemberSummary member;
  final VoidCallback? onReview;
  final VoidCallback? onSuspend;
  final VoidCallback? onReactivate;

  @override
  Widget build(BuildContext context) {
    final status = _memberStatus(member);
    final palette = _statusPalette(status);
    final dateLabel = member.lastBookingAt == null
        ? 'Registered: ${_formatDate(member.createdAt, fallback: member.createdAt)}'
        : 'Last booking: ${_formatDate(member.lastBookingAt!, fallback: member.lastBookingAt!)}';
    final hasActions = onReview != null || onSuspend != null || onReactivate != null;

    return _ManagementCardFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: palette.$1,
                foregroundColor: palette.$2,
                child: Text(_initials(member.fullName)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      member.fullName,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    InfoPill(
                      label: _memberStatusLabel(status),
                      backgroundColor: palette.$1,
                      foregroundColor: palette.$2,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _InfoLine(icon: Icons.call_outlined, text: member.contactNumber),
          const SizedBox(height: 6),
          _InfoLine(icon: Icons.mail_outline_rounded, text: member.email),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(
                Icons.inventory_2_outlined,
                size: 14,
                color: AppColors.textTertiary,
              ),
              const SizedBox(width: 4),
              Text(
                '${member.bookingCount} booking${member.bookingCount == 1 ? '' : 's'}',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  dateLabel,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textTertiary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          if (onReview != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.amberTint,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.badge_outlined,
                    size: 13,
                    color: AppColors.amber,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'DCPH ID photo submitted',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.amber,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (hasActions) ...[
            const SizedBox(height: 12),
            const Divider(height: 1, color: AppColors.border),
            const SizedBox(height: 8),
            Row(
              children: [
                if (onReview != null) ...[
                  Expanded(
                    child: TestKeys.semantics(
                      TestKeys.adminPendingApprove(member.id),
                      FilledButton.icon(
                        key: TestKeys.adminPendingApprove(member.id),
                        onPressed: onReview,
                        icon: const Icon(Icons.manage_search_rounded, size: 18),
                        label: const Text('Review Application'),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.amber,
                          foregroundColor: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
                if (onSuspend != null) ...[
                  TestKeys.semantics(
                    TestKeys.adminMemberSuspend(member.id),
                    TextButton(
                      key: TestKeys.adminMemberSuspend(member.id),
                      onPressed: onSuspend,
                      child: const Text('Suspend'),
                    ),
                  ),
                ],
                if (onReactivate != null) ...[
                  TestKeys.semantics(
                    TestKeys.adminMemberReactivate(member.id),
                    TextButton(
                      key: TestKeys.adminMemberReactivate(member.id),
                      onPressed: onReactivate,
                      child: const Text('Reactivate'),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _RiderManagementCard extends StatelessWidget {
  const _RiderManagementCard({required this.rider});

  final AdminRiderSummary rider;

  @override
  Widget build(BuildContext context) {
    final palette = _statusPalette(rider.status);
    final subtitle = rider.coverageZone.isEmpty
        ? 'Coverage zone not set'
        : rider.coverageZone.join(', ');
    final statusText = switch (rider.status) {
      'on_route' => 'On Route (${rider.currentBatchStopCount} deliveries)',
      'offline' => 'Offline',
      _ => 'Available',
    };

    return _ManagementCardFrame(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 24,
            backgroundColor: palette.$1,
            foregroundColor: palette.$2,
            child: const Icon(Icons.electric_moped_rounded),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  rider.fullName,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                _InfoLine(icon: Icons.call_outlined, text: rider.contactNumber),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: palette.$2,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      statusText,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                        color: palette.$2,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                if (rider.currentBatchId != null) ...[
                  const SizedBox(height: 8),
                  // `/admin/riders` carries the current batch's uuid and no
                  // batch code, so this line used to be a bare uuid wrapped
                  // over two lines. The same payload does carry the batch's
                  // progress, which is what an admin can act on.
                  Text(
                    'Current batch: ${rider.remainingStops} of '
                    '${rider.currentBatchStopCount} stops remaining',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AdminOrderManagementCard extends StatelessWidget {
  const _AdminOrderManagementCard({required this.order, required this.onTap});

  final BookingSummary order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = _orderPalette(order.status);
    final routeLabel =
        '${_cityLabel(order.pickupAddress)} → ${_cityLabel(order.dropoffAddress)}';
    final hasSender = order.senderName?.trim().isNotEmpty == true;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: _ManagementCardFrame(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    order.referenceCode,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                InfoPill(
                  label: formatStatusLabel(order.status),
                  backgroundColor: palette.$1,
                  foregroundColor: palette.$2,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(
                  Icons.route_outlined,
                  size: 15,
                  color: AppColors.textTertiary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    routeLabel,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(
                  Icons.person_outline_rounded,
                  size: 15,
                  color: AppColors.textTertiary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    hasSender
                        ? '${order.senderName} → ${order.recipientName}'
                        : order.recipientName,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(
                  Icons.calendar_today_outlined,
                  size: 13,
                  color: AppColors.textTertiary,
                ),
                const SizedBox(width: 4),
                Text(
                  _formatDate(order.deliveryDate, fallback: order.deliveryDate),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textTertiary,
                  ),
                ),
                if (order.batchId != null) ...[
                  const SizedBox(width: 8),
                  Container(
                    constraints: const BoxConstraints(maxWidth: 160),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceAlt,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      order.batchId!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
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
        Icon(icon, size: 16, color: AppColors.textTertiary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
          ),
        ),
      ],
    );
  }
}

class _AdminManageData {
  const _AdminManageData({
    required this.orders,
    required this.members,
    required this.riders,
    required this.batches,
    this.ordersTotal = 0,
    this.ordersHasMore = false,
  });

  factory _AdminManageData.empty() {
    return const _AdminManageData(
      orders: [],
      members: [],
      riders: [],
      batches: [],
    );
  }

  /// How many orders match on the server, not how many were downloaded.
  final int ordersTotal;
  final bool ordersHasMore;
  final List<BookingSummary> orders;
  final List<AdminMemberSummary> members;
  final List<AdminRiderSummary> riders;
  final List<BatchSummary> batches;
}

_AdminManageTab _tabFromKey(String key) {
  return switch (key) {
    'members' => _AdminManageTab.members,
    'riders' => _AdminManageTab.riders,
    'orders' => _AdminManageTab.orders,
    _ => _AdminManageTab.batches,
  };
}

String _titleForTab(_AdminManageTab tab) {
  return switch (tab) {
    _AdminManageTab.batches => 'Batch Management',
    _AdminManageTab.members => 'Member Management',
    _AdminManageTab.riders => 'Rider Management',
    _AdminManageTab.orders => 'Order Management',
  };
}

String _initials(String name) {
  final parts = name.trim().split(RegExp(r'\s+'));
  if (parts.isEmpty || parts.first.isEmpty) {
    return '?';
  }
  if (parts.length == 1) {
    return parts.first.substring(0, 1).toUpperCase();
  }
  return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
}

String _formatDate(String value, {required String fallback}) {
  final date = DateTime.tryParse(value);
  if (date == null) {
    return fallback;
  }
  return formatPhilippineRaw(value, 'MMM d, yyyy', fallback: fallback);
}

String _cityLabel(String? address) {
  if (address == null || address.trim().isEmpty) {
    return 'Unknown';
  }
  final parts = address.split(',').map((part) => part.trim()).toList();
  if (parts.length >= 2) {
    return parts[parts.length - 2];
  }
  return parts.first;
}

bool _isCompletedStatus(String status) => status == 'delivered';

bool _isFailedStatus(String status) {
  return status == 'failed_attempt' || status == 'returned_to_sender';
}

class _MemberReviewResult {
  const _MemberReviewResult({required this.approved, this.reason});
  final bool approved;
  final String? reason;
}

class _MemberReviewSheet extends StatefulWidget {
  const _MemberReviewSheet({
    required this.member,
    required this.repository,
    required this.accessToken,
  });

  final AdminMemberSummary member;
  final BackendRepository repository;
  final String accessToken;

  @override
  State<_MemberReviewSheet> createState() => _MemberReviewSheetState();
}

class _MemberReviewSheetState extends State<_MemberReviewSheet> {
  String? _photoUrl;
  bool _loadingPhoto = true;
  bool _photoExpanded = false;

  @override
  void initState() {
    super.initState();
    _fetchPhoto();
  }

  Future<void> _fetchPhoto() async {
    if (widget.member.dcphIdPhotoPath == null ||
        widget.member.dcphIdPhotoPath!.isEmpty) {
      setState(() => _loadingPhoto = false);
      return;
    }
    final url = await widget.repository.getMemberDcphPhotoUrl(
      widget.accessToken,
      widget.member.id,
    );
    if (mounted) {
      setState(() {
        _photoUrl = url;
        _loadingPhoto = false;
      });
    }
  }

  Future<void> _reject() async {
    final reason = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _RejectionReasonSheet(memberName: widget.member.fullName),
    );
    if (reason == null || !mounted) return;
    Navigator.of(
      context,
    ).pop(_MemberReviewResult(approved: false, reason: reason));
  }

  void _approve() {
    Navigator.of(context).pop(const _MemberReviewResult(approved: true));
  }

  @override
  Widget build(BuildContext context) {
    final member = widget.member;
    final regDate = _formatDate(member.createdAt, fallback: '—');

    return DraggableScrollableSheet(
      initialChildSize: 0.92,
      minChildSize: 0.6,
      maxChildSize: 0.95,
      expand: false,
      builder: (ctx, scrollController) => ListView(
        controller: scrollController,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: AppColors.amberTint,
                foregroundColor: AppColors.amber,
                child: Text(_initials(member.fullName)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      member.fullName,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Registered $regDate',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.amberTint,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.badge_rounded,
                  size: 15,
                  color: AppColors.amber,
                ),
                const SizedBox(width: 6),
                Text(
                  'Verification method: DCPH ID Photo',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.amber,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'DCPH ID Photo',
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          _buildPhotoSection(context),
          const SizedBox(height: 20),
          Text(
            'Applicant Details',
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          _InfoLine(icon: Icons.phone_outlined, text: member.contactNumber),
          const SizedBox(height: 6),
          _InfoLine(icon: Icons.mail_outline_rounded, text: member.email),
          const SizedBox(height: 28),
          FilledButton(
            onPressed: _approve,
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.teal,
              minimumSize: const Size.fromHeight(48),
            ),
            child: const Text('Approve Registration'),
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: _reject,
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.primary,
              side: const BorderSide(color: AppColors.primary),
              minimumSize: const Size.fromHeight(48),
            ),
            child: const Text('Reject Registration'),
          ),
        ],
      ),
    );
  }

  Widget _buildPhotoSection(BuildContext context) {
    if (_loadingPhoto) {
      return Container(
        height: 200,
        decoration: BoxDecoration(
          color: AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(10),
        ),
        child: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_photoUrl == null) {
      return Container(
        height: 140,
        decoration: BoxDecoration(
          color: AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.border),
        ),
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.image_not_supported_outlined,
                size: 32,
                color: AppColors.textTertiary,
              ),
              const SizedBox(height: 8),
              Text(
                'Photo not available',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              Text(
                'The signed link may have expired — pull to refresh.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.textTertiary,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return GestureDetector(
      onTap: () => setState(() => _photoExpanded = !_photoExpanded),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeInOut,
        height: _photoExpanded ? 340 : 200,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Image.network(
              _photoUrl!,
              fit: BoxFit.cover,
              loadingBuilder: (_, child, progress) {
                if (progress == null) return child;
                return Container(
                  color: AppColors.surfaceAlt,
                  child: const Center(child: CircularProgressIndicator()),
                );
              },
              errorBuilder: (context, error, stack) => Container(
                color: AppColors.surfaceAlt,
                child: const Center(
                  child: Icon(
                    Icons.broken_image_outlined,
                    color: AppColors.textTertiary,
                    size: 36,
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 8,
              right: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _photoExpanded
                          ? Icons.zoom_out_rounded
                          : Icons.zoom_in_rounded,
                      size: 14,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _photoExpanded ? 'Tap to shrink' : 'Tap to expand',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RejectionReasonSheet extends StatefulWidget {
  const _RejectionReasonSheet({required this.memberName});
  final String memberName;

  @override
  State<_RejectionReasonSheet> createState() => _RejectionReasonSheetState();
}

class _RejectionReasonSheetState extends State<_RejectionReasonSheet> {
  static const _presetReasons = [
    'ID photo is blurry or unreadable',
    'ID photo does not match registration details',
    'ID document appears expired',
    'Suspected fraudulent or altered document',
    'Incomplete ID — photo cut off or partially covered',
  ];

  String? _selectedPreset;
  final _customController = TextEditingController();
  bool _useCustom = false;

  @override
  void dispose() {
    _customController.dispose();
    super.dispose();
  }

  String? get _effectiveReason {
    if (_useCustom) {
      final text = _customController.text.trim();
      return text.isEmpty ? null : text;
    }
    return _selectedPreset;
  }

  void _submit() {
    final reason = _effectiveReason;
    if (reason == null) return;
    Navigator.of(context).pop(reason);
  }

  @override
  Widget build(BuildContext context) {
    final canSubmit = _effectiveReason != null;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Reject ${widget.memberName}?',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Select a reason — this will be sent to the applicant.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            ..._presetReasons.map(
              (reason) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: InkWell(
                  onTap: () => setState(() {
                    _selectedPreset = reason;
                    _useCustom = false;
                  }),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: _selectedPreset == reason && !_useCustom
                          ? AppColors.primaryTint
                          : AppColors.surfaceAlt,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: _selectedPreset == reason && !_useCustom
                            ? AppColors.primary
                            : AppColors.border,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _selectedPreset == reason && !_useCustom
                              ? Icons.radio_button_checked_rounded
                              : Icons.radio_button_unchecked_rounded,
                          size: 18,
                          color: _selectedPreset == reason && !_useCustom
                              ? AppColors.primary
                              : AppColors.textTertiary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            reason,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            InkWell(
              onTap: () => setState(() {
                _useCustom = true;
                _selectedPreset = null;
              }),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: _useCustom ? AppColors.primaryTint : AppColors.surfaceAlt,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: _useCustom ? AppColors.primary : AppColors.border,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      _useCustom
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 18,
                      color: _useCustom ? AppColors.primary : AppColors.textTertiary,
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'Other reason…',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (_useCustom) ...[
              const SizedBox(height: 10),
              TextField(
                controller: _customController,
                maxLines: 3,
                autofocus: true,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  hintText: 'Describe the reason for rejection…',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: canSubmit ? _submit : null,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                minimumSize: const Size.fromHeight(48),
              ),
              child: const Text('Confirm Rejection'),
            ),
          ],
        ),
      ),
    );
  }
}

String _memberStatus(AdminMemberSummary member) {
  if (member.registrationStatus == 'pending') {
    return 'pending';
  }
  if (!member.isActive || member.registrationStatus == 'rejected') {
    return 'suspended';
  }
  return 'verified';
}

String _memberStatusLabel(String status) {
  return switch (status) {
    'pending' => 'Pending',
    'suspended' => 'Suspended',
    _ => 'Verified',
  };
}

(Color, Color) _statusPalette(String status) {
  return switch (status) {
    'active' => (AppColors.primaryTint, AppColors.primary),
    'assigned' => (AppColors.amberTint, AppColors.amber),
    'completed' => (AppColors.tealTint, AppColors.teal),
    'pending' => (AppColors.amberTint, AppColors.amber),
    'suspended' => (AppColors.primaryTint, AppColors.primary),
    'verified' => (AppColors.tealTint, AppColors.teal),
    'on_route' => (AppColors.tealTint, AppColors.teal),
    'offline' => (AppColors.amberTint, AppColors.amber),
    'available' => (AppColors.surfaceAlt, AppColors.textSecondary),
    'cancelled' => (AppColors.surfaceAlt, AppColors.textSecondary),
    'failed' => (AppColors.primaryTint, AppColors.primary),
    _ => (AppColors.surfaceAlt, AppColors.textSecondary),
  };
}

/// Colours for a batch's status pill, off the normalised status the backend
/// serves (`draft` | `assigned` | `active` | `completed`).
///
/// The hub pill and the status pill both used the brand red, so an in-progress
/// batch read as an error next to its region. Red is now the hub tag's alone:
/// amber means "waiting on something", teal "under way or finished" — the same
/// reading as the order pills below and the rider pills above — and the icon
/// plus the label separate In Progress from Completed.
({Color background, Color foreground, IconData icon}) _batchStatusPalette(
  String status,
) {
  return switch (status) {
    'assigned' => (
      background: AppColors.amberTint,
      foreground: AppColors.amber,
      icon: Icons.assignment_ind_outlined,
    ),
    'active' => (
      background: AppColors.tealTint,
      foreground: AppColors.teal,
      icon: Icons.local_shipping_outlined,
    ),
    'completed' => (
      background: AppColors.tealTint,
      foreground: AppColors.teal,
      icon: Icons.check_circle_outline,
    ),
    // 'draft', and anything a later backend adds: nothing is under way yet.
    _ => (
      background: AppColors.surfaceAlt,
      foreground: AppColors.textSecondary,
      icon: Icons.person_off_outlined,
    ),
  };
}

(Color, Color) _orderPalette(String status) {
  if (_isCompletedStatus(status)) {
    return (AppColors.tealTint, AppColors.teal);
  }
  if (_isFailedStatus(status)) {
    return (AppColors.primaryTint, AppColors.primary);
  }
  if (status == 'cancelled') {
    return (AppColors.surfaceAlt, AppColors.textSecondary);
  }
  if (status == 'in_transit') {
    return (AppColors.amberTint, AppColors.amber);
  }
  return (AppColors.primaryTint, AppColors.primary);
}
