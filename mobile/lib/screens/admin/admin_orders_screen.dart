import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../config/design_tokens.dart';
import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../providers/realtime_providers.dart';
import '../../providers/session_provider.dart';
import '../../widgets/app_ui.dart';

enum _AdminManageTab { batches, members, riders, orders }

class AdminOrdersScreen extends ConsumerStatefulWidget {
  const AdminOrdersScreen({super.key, this.initialTab = 'batches'});

  final String initialTab;

  @override
  ConsumerState<AdminOrdersScreen> createState() => _AdminOrdersScreenState();
}

class _AdminOrdersScreenState extends ConsumerState<AdminOrdersScreen> {
  late Future<_AdminManageData> _manageFuture;
  late _AdminManageTab _selectedTab;
  late final TextEditingController _searchController;

  String _batchDateFilter = 'today';
  String _batchHubFilter = 'all';
  String _batchStatusFilter = 'all';
  String _memberFilter = 'all';
  String _riderFilter = 'all';
  String _orderFilter = 'all';
  String _orderDateFilter = 'today';
  bool _isGenerating = false;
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
    _searchController = TextEditingController(
      text: _searchQueryFor(_selectedTab),
    );
    _manageFuture = _load(forceRefresh: true);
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

    final results = await Future.wait([
      repository.adminBookings(token, forceRefresh: forceRefresh),
      repository.adminMembers(token, forceRefresh: forceRefresh),
      repository.adminRiders(token, forceRefresh: forceRefresh),
      repository.batches(token, date: batchDate, forceRefresh: forceRefresh),
    ]);

    return _AdminManageData(
      orders: results[0] as List<BookingSummary>,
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

  Future<void> _reloadBatchesForDate(String value) async {
    setState(() {
      _batchDateFilter = value;
      _manageFuture = _load(forceRefresh: true);
    });
    await _manageFuture;
  }

  Future<void> _generateBatches() async {
    final messenger = ScaffoldMessenger.of(context);
    final session = ref.read(sessionProvider);
    final token = session?.accessToken;
    if (token == null || token.isEmpty) {
      return;
    }

    final selectedDate = _selectedBatchDate();
    final confirmed = await showAppConfirmationDialog(
      context: context,
      title: 'Generate batches',
      message:
          'Generate delivery batches for ${DateFormat('MMM d, yyyy').format(selectedDate)}?',
      confirmLabel: 'Generate',
    );
    if (!confirmed) {
      return;
    }

    setState(() => _isGenerating = true);
    try {
      final result = await ref
          .read(backendRepositoryProvider)
          .generateBatches(token, date: selectedDate);
      final createdCount = result.batches.length;
      final unassignedCount = result.unassignedStopCount;
      final dateLabel = DateFormat('MMM d, yyyy').format(selectedDate);

      final message = createdCount > 0
          ? 'Created $createdCount batch${createdCount == 1 ? '' : 'es'} for $dateLabel.${unassignedCount > 0 ? ' $unassignedCount stop${unassignedCount == 1 ? '' : 's'} left unassigned.' : ''}'
          : unassignedCount > 0
          ? 'No valid batches were created for $dateLabel. $unassignedCount stop${unassignedCount == 1 ? '' : 's'} still need manual attention.'
          : 'No eligible unbatched stops were found for $dateLabel.';

      messenger.showSnackBar(SnackBar(content: Text(message)));
      await _refresh();
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isGenerating = false);
      }
    }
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
          content: Text('Assigned ${selectedRider.fullName} to ${batch.id}.'),
        ),
      );
      await _refresh();
    } catch (error) {
      if (!mounted) {
        return;
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
        ),
      );
    }
  }

  Future<void> _approveMember(AdminMemberSummary member) async {
    final messenger = ScaffoldMessenger.of(context);
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return;
    }

    await ref.read(backendRepositoryProvider).approveMember(token, member.id);
    messenger.showSnackBar(
      SnackBar(content: Text('${member.fullName} approved')),
    );
    await _refresh();
  }

  Future<void> _rejectMember(AdminMemberSummary member) async {
    final confirmed = await showAppConfirmationDialog(
      context: context,
      title: 'Reject member',
      message: 'Reject ${member.fullName} for now?',
      confirmLabel: 'Reject',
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
        .rejectMember(
          token,
          member.id,
          rejectionReason: 'Registration needs revision before approval.',
        );
    messenger.showSnackBar(
      SnackBar(content: Text('${member.fullName} rejected')),
    );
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
    ref.listen<AsyncValue<void>>(ordersChangesProvider, (_, next) {
      if (mounted) {
        unawaited(_refresh());
      }
    });
    ref.listen<AsyncValue<void>>(orderStatusHistoryChangesProvider, (_, next) {
      if (mounted) {
        unawaited(_refresh());
      }
    });
    ref.listen<AsyncValue<void>>(batchesChangesProvider, (_, next) {
      if (mounted) {
        unawaited(_refresh());
      }
    });
    ref.listen<AsyncValue<void>>(stopsChangesProvider, (_, next) {
      if (mounted) {
        unawaited(_refresh());
      }
    });

    return FutureBuilder<_AdminManageData>(
      future: _manageFuture,
      builder: (context, snapshot) {
        final data = snapshot.data ?? _AdminManageData.empty();
        return Scaffold(
          backgroundColor: AppColors.background,
          floatingActionButton: _selectedTab == _AdminManageTab.batches
              ? TestKeys.semantics(
                  TestKeys.adminGenerateBatches,
                  FloatingActionButton(
                    key: TestKeys.adminGenerateBatches,
                    onPressed: _isGenerating ? null : _generateBatches,
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    child: _isGenerating
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                Colors.white,
                              ),
                            ),
                          )
                        : const Icon(Icons.add_rounded),
                  ),
                )
              : null,
          body: SafeArea(
            child: RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.zero,
                children: [
                  CenteredTitleBar(
                    title: _titleForTab(_selectedTab),
                    leading: IconButton(
                      onPressed: () => context.go('/admin'),
                      icon: const Icon(Icons.arrow_back_rounded, size: 20),
                    ),
                    trailing: IconButton(
                      onPressed: _refresh,
                      icon: const Icon(Icons.refresh_rounded, size: 20),
                    ),
                  ),
                  _ManageTabBar(
                    selected: _selectedTab,
                    onSelected: _handleTabSelected,
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                    child: snapshot.connectionState == ConnectionState.waiting
                        ? const Padding(
                            padding: EdgeInsets.symmetric(vertical: 56),
                            child: Center(child: CircularProgressIndicator()),
                          )
                        : snapshot.hasError
                        ? EmptyStateCard(
                            icon: Icons.error_outline_rounded,
                            title: 'Unable to load management data',
                            message: '${snapshot.error}',
                          )
                        : _buildTabContent(data),
                  ),
                ],
              ),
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
        return _buildOrderTab(data.orders);
    }
  }

  Widget _buildBatchTab(
    List<BatchSummary> batches,
    List<AdminRiderSummary> riders,
  ) {
    final filtered = _filteredBatches(batches);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SearchField(
          fieldKey: ValueKey('admin-manage-search-${_selectedTab.name}'),
          controller: _searchController,
          hintText: 'Search',
          onChanged: (value) =>
              setState(() => _searchQueries[_selectedTab] = value),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 390;
            final gap = compact ? 6.0 : 10.0;
            return Row(
              children: [
                Expanded(
                  child: _FilterDropdown(
                    fieldKey: ValueKey('batch-date-$_batchDateFilter'),
                    value: _batchDateFilter,
                    compact: compact,
                    items: const [
                      ('today', 'Today'),
                      ('tomorrow', 'Tomorrow'),
                      ('all', 'All Dates'),
                    ],
                    onChanged: (value) {
                      if (value == null) {
                        return;
                      }
                      _reloadBatchesForDate(value);
                    },
                  ),
                ),
                SizedBox(width: gap),
                Expanded(
                  child: _FilterDropdown(
                    fieldKey: ValueKey('batch-hub-$_batchHubFilter'),
                    value: _batchHubFilter,
                    compact: compact,
                    items: const [
                      ('all', 'All Hubs'),
                      ('bulacan', 'Bulacan'),
                      ('makati', 'Makati'),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => _batchHubFilter = value);
                      }
                    },
                  ),
                ),
                SizedBox(width: gap),
                Expanded(
                  child: _FilterDropdown(
                    fieldKey: ValueKey('batch-status-$_batchStatusFilter'),
                    value: _batchStatusFilter,
                    compact: compact,
                    items: const [
                      ('all', 'All Status'),
                      ('draft', 'Draft'),
                      ('assigned', 'Assigned'),
                      ('active', 'Active'),
                      ('completed', 'Completed'),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setState(() => _batchStatusFilter = value);
                      }
                    },
                  ),
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 16),
        if (filtered.isEmpty)
          const EmptyStateCard(
            icon: Icons.grid_view_rounded,
            title: 'No batches found',
            message: 'Batches matching this view will appear here.',
          )
        else
          ...filtered.map(
            (batch) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _BatchManagementCard(
                batch: batch,
                onAssign: () => _assignBatch(batch, riders),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildMemberTab(List<AdminMemberSummary> members) {
    final filtered = _filteredMembers(members);
    final pendingCount = members.where(_isPendingMember).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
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
                onApprove: _isPendingMember(member)
                    ? () => _approveMember(member)
                    : null,
                onReject: _isPendingMember(member)
                    ? () => _rejectMember(member)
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
      crossAxisAlignment: CrossAxisAlignment.start,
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

  Widget _buildOrderTab(List<BookingSummary> orders) {
    final filtered = _filteredOrders(orders);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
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
              child: _FilterDropdown(
                fieldKey: ValueKey('order-status-filter-$_orderFilter'),
                value: _orderFilter,
                items: const [
                  ('all', 'All Status'),
                  ('active', 'Active'),
                  ('completed', 'Completed'),
                  ('failed', 'Failed'),
                  ('cancelled', 'Cancelled'),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setState(() => _orderFilter = value);
                  }
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _FilterDropdown(
                fieldKey: ValueKey('order-date-filter-$_orderDateFilter'),
                value: _orderDateFilter,
                items: const [
                  ('today', 'Today'),
                  ('tomorrow', 'Tomorrow'),
                  ('this_week', 'This Week'),
                  ('all', 'All Dates'),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setState(() => _orderDateFilter = value);
                  }
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (filtered.isEmpty)
          const EmptyStateCard(
            icon: Icons.inventory_2_outlined,
            title: 'No orders found',
            message: 'Orders that match this filter will appear here.',
          )
        else
          ...filtered.map(
            (order) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _AdminOrderManagementCard(
                order: order,
                onTap: () => context.push('/admin/bookings/${order.id}'),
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
          batch.id.toLowerCase().contains(query) ||
          batch.hub.toLowerCase().contains(query) ||
          (batch.assignedRiderName ?? '').toLowerCase().contains(query);
      final matchesHub =
          _batchHubFilter == 'all' ||
          _normalizeFilterValue(batch.hub) == _batchHubFilter;
      final matchesStatus =
          _batchStatusFilter == 'all' ||
          _normalizeFilterValue(batch.status) == _batchStatusFilter;
      return matchesQuery && matchesHub && matchesStatus;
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

      final orderDate = DateTime.tryParse(order.deliveryDate);
      final now = DateUtils.dateOnly(DateTime.now());
      final tomorrow = now.add(const Duration(days: 1));
      final weekEnd = now.add(Duration(days: 7 - now.weekday));
      final matchesDate = switch (_orderDateFilter) {
        'today' => orderDate != null && DateUtils.isSameDay(orderDate, now),
        'tomorrow' =>
          orderDate != null && DateUtils.isSameDay(orderDate, tomorrow),
        'this_week' =>
          orderDate != null &&
              !orderDate.isBefore(now) &&
              !orderDate.isAfter(weekEnd),
        _ => true,
      };

      return matchesQuery && matchesStatus && matchesDate;
    }).toList();
  }

  String? _batchDateQueryValue() {
    if (_batchDateFilter == 'all') {
      return null;
    }
    return DateFormat('yyyy-MM-dd').format(_selectedBatchDate());
  }

  DateTime _selectedBatchDate() {
    final today = DateUtils.dateOnly(DateTime.now());
    if (_batchDateFilter == 'tomorrow') {
      return today.add(const Duration(days: 1));
    }
    return today;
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
    this.compact = false,
  });

  final Key? fieldKey;
  final String value;
  final List<(String, String)> items;
  final ValueChanged<String?> onChanged;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final labelStyle = Theme.of(context).textTheme.bodyMedium?.copyWith(
      fontSize: compact ? 13 : null,
      color: AppColors.textPrimary,
    );

    return DropdownButtonFormField<String>(
      key: fieldKey,
      initialValue: value,
      onChanged: onChanged,
      isExpanded: true,
      icon: Icon(Icons.keyboard_arrow_down_rounded, size: compact ? 18 : 22),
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
        contentPadding: EdgeInsets.symmetric(
          horizontal: compact ? 8 : 14,
          vertical: 10,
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
  const _ManagementCardFrame({required this.accentColor, required this.child});

  final Color accentColor;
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
      child: Stack(
        children: [
          Positioned.fill(
            child: Align(
              alignment: Alignment.centerLeft,
              child: Container(
                width: 4,
                decoration: BoxDecoration(
                  color: accentColor,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(16),
                    bottomLeft: Radius.circular(16),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
            child: child,
          ),
        ],
      ),
    );
  }
}

class _BatchManagementCard extends StatelessWidget {
  const _BatchManagementCard({required this.batch, this.onAssign});

  final BatchSummary batch;
  final VoidCallback? onAssign;

  @override
  Widget build(BuildContext context) {
    final accent = switch (batch.status.toLowerCase()) {
      'active' => AppColors.primary,
      'assigned' => AppColors.amber,
      'completed' => AppColors.teal,
      _ => AppColors.textTertiary,
    };
    final statusPill = _statusPalette(batch.status.toLowerCase());
    final hubLabel = formatStatusLabel(batch.hub);

    return _ManagementCardFrame(
      accentColor: accent,
      child: TestKeys.semantics(
        TestKeys.adminBatchCard(batch.id),
        Container(
          key: TestKeys.adminBatchCard(batch.id),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 360;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (compact) ...[
                    Text(
                      batch.id,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    InfoPill(
                      label: hubLabel,
                      backgroundColor: AppColors.primaryTint,
                      foregroundColor: AppColors.primary,
                    ),
                  ] else
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            batch.id,
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(width: 8),
                        InfoPill(
                          label: hubLabel,
                          backgroundColor: AppColors.primaryTint,
                          foregroundColor: AppColors.primary,
                        ),
                      ],
                    ),
                  const SizedBox(height: 14),
                  RichText(
                    text: TextSpan(
                      children: [
                        TextSpan(
                          text: '${batch.stopCount}',
                          style: Theme.of(context).textTheme.headlineMedium
                              ?.copyWith(
                                color: accent,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                        TextSpan(
                          text: ' deliveries',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(color: AppColors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    batch.assignedRiderName == null
                        ? 'Not assigned'
                        : 'Rider: ${batch.assignedRiderName}',
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: batch.assignedRiderName == null
                          ? AppColors.primary
                          : AppColors.textPrimary,
                      fontWeight: batch.assignedRiderName == null
                          ? FontWeight.w600
                          : FontWeight.w500,
                    ),
                  ),
                  if (batch.totalDistanceKm != null ||
                      batch.estimatedDurationHours != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      '${batch.totalDistanceKm?.toStringAsFixed(1) ?? '--'} km  ~${batch.estimatedDurationHours?.toStringAsFixed(1) ?? '--'} hrs',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      InfoPill(
                        label: batch.status,
                        backgroundColor: statusPill.$1,
                        foregroundColor: statusPill.$2,
                      ),
                      if (onAssign != null)
                        TestKeys.semantics(
                          TestKeys.adminBatchAssign(batch.id),
                          OutlinedButton(
                            key: TestKeys.adminBatchAssign(batch.id),
                            onPressed: onAssign,
                            child: Text(
                              batch.assignedRiderId == null
                                  ? 'Assign Rider'
                                  : 'Reassign Rider',
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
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
              'Assign rider to ${batch.id}',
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
    this.onApprove,
    this.onReject,
    this.onSuspend,
    this.onReactivate,
  });

  final AdminMemberSummary member;
  final VoidCallback? onApprove;
  final VoidCallback? onReject;
  final VoidCallback? onSuspend;
  final VoidCallback? onReactivate;

  @override
  Widget build(BuildContext context) {
    final status = _memberStatus(member);
    final palette = _statusPalette(status);
    final dateLabel = member.lastBookingAt == null
        ? 'Registered: ${_formatDate(member.createdAt, fallback: member.createdAt)}'
        : 'Last booking: ${_formatDate(member.lastBookingAt!, fallback: member.lastBookingAt!)}';

    return _ManagementCardFrame(
      accentColor: palette.$2,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 380;
          final statusActions = Column(
            crossAxisAlignment: compact
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.end,
            children: [
              InfoPill(
                label: _memberStatusLabel(status),
                backgroundColor: palette.$1,
                foregroundColor: palette.$2,
              ),
              if (onApprove != null ||
                  onReject != null ||
                  onSuspend != null ||
                  onReactivate != null) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  alignment: compact ? WrapAlignment.start : WrapAlignment.end,
                  children: [
                    if (onApprove != null)
                      TestKeys.semantics(
                        TestKeys.adminPendingApprove(member.id),
                        TextButton(
                          key: TestKeys.adminPendingApprove(member.id),
                          onPressed: onApprove,
                          child: const Text('Approve'),
                        ),
                      ),
                    if (onReject != null)
                      TestKeys.semantics(
                        TestKeys.adminPendingReject(member.id),
                        TextButton(
                          key: TestKeys.adminPendingReject(member.id),
                          onPressed: onReject,
                          child: const Text('Reject'),
                        ),
                      ),
                    if (onSuspend != null)
                      TestKeys.semantics(
                        TestKeys.adminMemberSuspend(member.id),
                        TextButton(
                          key: TestKeys.adminMemberSuspend(member.id),
                          onPressed: onSuspend,
                          child: const Text('Suspend'),
                        ),
                      ),
                    if (onReactivate != null)
                      TestKeys.semantics(
                        TestKeys.adminMemberReactivate(member.id),
                        TextButton(
                          key: TestKeys.adminMemberReactivate(member.id),
                          onPressed: onReactivate,
                          child: const Text('Reactivate'),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          );

          final details = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                member.fullName,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              _InfoLine(icon: Icons.call_outlined, text: member.contactNumber),
              const SizedBox(height: 6),
              _InfoLine(icon: Icons.mail_outline_rounded, text: member.email),
            ],
          );

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (compact) ...[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(
                      radius: 24,
                      backgroundColor: palette.$1,
                      foregroundColor: palette.$2,
                      child: Text(_initials(member.fullName)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: details),
                  ],
                ),
                const SizedBox(height: 12),
                statusActions,
              ] else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CircleAvatar(
                      radius: 24,
                      backgroundColor: palette.$1,
                      foregroundColor: palette.$2,
                      child: Text(_initials(member.fullName)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: details),
                    const SizedBox(width: 12),
                    Flexible(child: statusActions),
                  ],
                ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 6,
                children: [
                  Text(
                    '${member.bookingCount} booking${member.bookingCount == 1 ? '' : 's'}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  Text(
                    dateLabel,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.textTertiary,
                    ),
                  ),
                ],
              ),
            ],
          );
        },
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
      accentColor: palette.$2,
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
                  Text(
                    rider.currentBatchId!,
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
        '${_cityLabel(order.pickupAddress)} -> ${_cityLabel(order.dropoffAddress)}';
    final senderLabel = order.senderName?.trim().isNotEmpty == true
        ? '${order.senderName} -> ${order.recipientName}'
        : order.recipientName;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: _ManagementCardFrame(
        accentColor: palette.$2,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              order.referenceCode,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(senderLabel, style: Theme.of(context).textTheme.bodyLarge),
            const SizedBox(height: 4),
            Text(
              routeLabel,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 10),
            Text(
              _formatDate(order.deliveryDate, fallback: order.deliveryDate),
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.textTertiary),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (order.batchId != null)
                  Container(
                    constraints: const BoxConstraints(maxWidth: 190),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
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
                InfoPill(
                  label: formatStatusLabel(order.status),
                  backgroundColor: palette.$1,
                  foregroundColor: palette.$2,
                ),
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
  });

  factory _AdminManageData.empty() {
    return const _AdminManageData(
      orders: [],
      members: [],
      riders: [],
      batches: [],
    );
  }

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
  return DateFormat('MMM d, yyyy').format(date.toLocal());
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
    'cancelled' => (AppColors.surfaceAlt, AppColors.textSecondary),
    'failed' => (AppColors.primaryTint, AppColors.primary),
    _ => (AppColors.surfaceAlt, AppColors.textSecondary),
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
