import '../../config/test_keys.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../config/maps_config.dart';
import '../../config/design_tokens.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../utils/error_messages.dart';
import '../../utils/philippine_time.dart';
import '../../utils/status_palette.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/route_preview_map.dart';

class AdminBatchDetailScreen extends ConsumerStatefulWidget {
  const AdminBatchDetailScreen({
    required this.batchId,
    super.key,
    this.startInEditMode = false,
    this.embeddedInShell = false,
  });

  final String batchId;
  final bool startInEditMode;
  final bool embeddedInShell;

  @override
  ConsumerState<AdminBatchDetailScreen> createState() =>
      _AdminBatchDetailScreenState();
}

class _AdminBatchDetailScreenState
    extends ConsumerState<AdminBatchDetailScreen> {
  bool _isLoading = true;
  bool _isRefreshing = false;
  bool _isEditMode = false;
  bool _isSavingRoute = false;
  bool _isOptimizing = false;
  bool _isChangingRider = false;
  String? _error;
  BatchDetail? _detail;
  List<AdminRiderSummary> _riders = const [];
  List<BatchStopDetail> _draftStops = const [];
  bool _hasRouteChanges = false;
  List<BatchStopDetail>? _eligibleStopsCache;
  List<BatchSummary>? _mergeCandidatesCache;
  List<BatchSummary>? _moveCandidatesCache;

  @override
  void initState() {
    super.initState();
    _isEditMode = widget.startInEditMode;
    _load(refreshRiders: true);
  }

  Future<void> _load({
    bool forceRefresh = false,
    bool refreshRiders = false,
  }) async {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isLoading = false;
        _error = 'You need to sign in again.';
      });
      return;
    }

    if (mounted) {
      setState(() {
        if (_detail == null) {
          _isLoading = true;
        } else {
          _isRefreshing = true;
        }
        _error = null;
      });
    }

    try {
      final repository = ref.read(backendRepositoryProvider);
      final detailFuture = repository.batchDetail(
        token,
        widget.batchId,
        forceRefresh: forceRefresh,
      );
      final ridersFuture = refreshRiders || _riders.isEmpty
          ? repository.adminRiders(token, forceRefresh: forceRefresh)
          : Future<List<AdminRiderSummary>>.value(_riders);
      final results = await Future.wait([detailFuture, ridersFuture]);

      if (!mounted) {
        return;
      }

      final detail = results[0] as BatchDetail;
      setState(() {
        _detail = detail;
        _riders = results[1] as List<AdminRiderSummary>;
        _draftStops = List<BatchStopDetail>.from(detail.stops);
        _hasRouteChanges = false;
        _isLoading = false;
        _isRefreshing = false;
        if (_isEditMode && !detail.canEdit) {
          _isEditMode = false;
        }
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = describeError(ref, error);
        _isLoading = false;
        _isRefreshing = false;
      });
    }
  }

  void _invalidateEditorCaches() {
    _eligibleStopsCache = null;
    _mergeCandidatesCache = null;
    _moveCandidatesCache = null;
  }

  void _exitEditMode() {
    if (!mounted) {
      return;
    }
    setState(() {
      _isEditMode = false;
      _draftStops = List<BatchStopDetail>.from(_detail?.stops ?? const []);
      _hasRouteChanges = false;
    });
  }

  void _updateLocalDetail({
    String? assignedRiderId,
    String? assignedRiderName,
    List<String>? assignedRiderCoverageZone,
    List<BatchStopDetail>? stops,
    int? stopCount,
    bool? isRouteOptimized,
    double? totalDistanceKm,
    double? estimatedDurationHours,
  }) {
    final detail = _detail;
    if (detail == null || !mounted) {
      return;
    }

    final updatedStops = stops ?? detail.stops;
    setState(() {
      _detail = BatchDetail(
        id: detail.id,
        hub: detail.hub,
        stopCount: stopCount ?? detail.stopCount,
        batchDate: detail.batchDate,
        isConfirmed: detail.isConfirmed,
        isRouteOptimized: isRouteOptimized ?? detail.isRouteOptimized,
        canEdit: detail.canEdit,
        // The server owns the status now, so carry the last served value
        // forward rather than guessing a new one from the flags — the next
        // refresh brings the real one.
        status: detail.status,
        statusLabel: detail.statusLabel,
        stops: updatedStops,
        assignedRiderId: assignedRiderId ?? detail.assignedRiderId,
        assignedRiderName: assignedRiderName ?? detail.assignedRiderName,
        assignedRiderCoverageZone:
            assignedRiderCoverageZone ?? detail.assignedRiderCoverageZone,
        totalDistanceKm: totalDistanceKm ?? detail.totalDistanceKm,
        estimatedDurationHours:
            estimatedDurationHours ?? detail.estimatedDurationHours,
      );
      _draftStops = List<BatchStopDetail>.from(updatedStops);
    });
  }

  Future<void> _handleBack() async {
    if (_isEditMode && _hasRouteChanges) {
      final discard = await showAppConfirmationDialog(
        context: context,
        title: 'Discard route changes?',
        message:
            'Your route order has changed but has not been saved yet. Leave edit mode anyway?',
        confirmLabel: 'Discard',
        destructive: true,
      );
      if (!discard || !mounted) {
        return;
      }
    }

    if (_isEditMode && mounted) {
      _exitEditMode();
      return;
    }

    Navigator.of(context).pop(_hasRouteChanges);
  }

  Future<void> _enterEditMode() async {
    if (!(_detail?.canEdit ?? false)) {
      return;
    }
    setState(() {
      _isEditMode = true;
      _draftStops = List<BatchStopDetail>.from(_detail?.stops ?? const []);
      _hasRouteChanges = false;
    });
  }

  Future<void> _saveRouteOrder() async {
    final detail = _detail;
    final token = ref.read(sessionProvider)?.accessToken;
    if (detail == null || token == null || token.isEmpty || !_hasRouteChanges) {
      return;
    }

    setState(() => _isSavingRoute = true);
    try {
      final repository = ref.read(backendRepositoryProvider);
      await Future.wait([
        for (var index = 0; index < _draftStops.length; index += 1)
          repository.moveStop(
            token,
            _draftStops[index].id,
            routeSequenceIndex: index,
          ),
      ]);

      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Route order updated.')));
      _invalidateEditorCaches();
      _exitEditMode();
      await _load(forceRefresh: true);
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(describeError(ref, error))));
    } finally {
      if (mounted) {
        setState(() => _isSavingRoute = false);
      }
    }
  }

  Future<void> _runOptimization() async {
    final detail = _detail;
    final token = ref.read(sessionProvider)?.accessToken;
    if (detail == null || token == null || token.isEmpty) {
      return;
    }

    setState(() => _isOptimizing = true);
    try {
      await ref
          .read(backendRepositoryProvider)
          .optimizeBatchRoute(token, detail.id);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Route optimization completed.')),
      );
      await _load(forceRefresh: true);
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(describeError(ref, error))));
    } finally {
      if (mounted) {
        setState(() => _isOptimizing = false);
      }
    }
  }

  Future<void> _changeRider() async {
    final detail = _detail;
    final token = ref.read(sessionProvider)?.accessToken;
    if (detail == null || token == null || token.isEmpty) {
      return;
    }

    final riders = _riders.where((rider) => rider.canReceiveBatches).toList()
      ..sort((left, right) {
        final leftRank = left.status == 'available' ? 0 : 1;
        final rightRank = right.status == 'available' ? 0 : 1;
        if (leftRank != rightRank) {
          return leftRank - rightRank;
        }
        return left.fullName.compareTo(right.fullName);
      });

    final selected = await showModalBottomSheet<AdminRiderSummary>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) =>
          _BatchRiderPickerSheet(batch: detail, riders: riders),
    );
    if (selected == null || !mounted) {
      return;
    }

    final confirmed = await showAppConfirmationDialog(
      context: context,
      title: 'Change rider?',
      message:
          '${selected.fullName} will be assigned to ${detail.displayCode} (${detail.stopCount} stops).',
      confirmLabel: 'Confirm',
    );
    if (!confirmed || !mounted) {
      return;
    }

    setState(() => _isChangingRider = true);
    try {
      await ref
          .read(backendRepositoryProvider)
          .updateBatch(token, detail.id, assignedRiderId: selected.id);
      if (!mounted) {
        return;
      }
      _updateLocalDetail(
        assignedRiderId: selected.id,
        assignedRiderName: selected.fullName,
        assignedRiderCoverageZone: selected.coverageZone,
      );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Assigned ${selected.fullName} to ${detail.displayCode}.',
          ),
        ),
      );
      unawaited(_load(forceRefresh: true));
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(describeError(ref, error))));
    } finally {
      if (mounted) {
        setState(() => _isChangingRider = false);
      }
    }
  }

  Future<void> _showAddOrdersSheet() async {
    final detail = _detail;
    final token = ref.read(sessionProvider)?.accessToken;
    if (detail == null || token == null || token.isEmpty) {
      return;
    }

    try {
      final repository = ref.read(backendRepositoryProvider);
      final eligibleFuture = _eligibleStopsCache != null
          ? Future<List<BatchStopDetail>>.value(_eligibleStopsCache)
          : repository
                .eligibleStopsForBatch(token, detail.id, forceRefresh: true)
                .then((stops) {
                  _eligibleStopsCache = stops;
                  return stops;
                });
      final selectedIds = await showModalBottomSheet<List<String>>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (context) =>
            _AddOrdersSheetLoader(batch: detail, stopsFuture: eligibleFuture),
      );
      if (selectedIds == null || selectedIds.isEmpty || !mounted) {
        return;
      }

      await Future.wait(
        selectedIds.map(
          (stopId) =>
              repository.moveStop(token, stopId, targetBatchId: detail.id),
        ),
      );

      if (!mounted) {
        return;
      }
      _invalidateEditorCaches();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${selectedIds.length} order${selectedIds.length == 1 ? '' : 's'} added to ${detail.displayCode}.',
          ),
        ),
      );
      await _load(forceRefresh: true);
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(describeError(ref, error))));
    }
  }

  Future<void> _removeStop(BatchStopDetail stop) async {
    final detail = _detail;
    final token = ref.read(sessionProvider)?.accessToken;
    if (detail == null || token == null || token.isEmpty) {
      return;
    }

    final confirmed = await showAppConfirmationDialog(
      context: context,
      title: 'Remove from batch?',
      message:
          '${stop.referenceCode ?? stop.id} will return to the unassigned pool for ${_formatBatchDate(detail.batchDate)}.',
      confirmLabel: 'Remove',
      destructive: true,
    );
    if (!confirmed || !mounted) {
      return;
    }

    try {
      await ref
          .read(backendRepositoryProvider)
          .moveStop(token, stop.id, clearBatch: true);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Stop removed from batch.')));
      _invalidateEditorCaches();
      await _load(forceRefresh: true);
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(describeError(ref, error))));
    }
  }

  Future<void> _moveStopToBatch(BatchStopDetail stop) async {
    final detail = _detail;
    final token = ref.read(sessionProvider)?.accessToken;
    if (detail == null || token == null || token.isEmpty) return;

    try {
      final repository = ref.read(backendRepositoryProvider);
      final candidatesFuture = _moveCandidatesCache != null
          ? Future<List<BatchSummary>>.value(_moveCandidatesCache)
          : repository
                .batches(token, date: detail.batchDate, forceRefresh: true)
                .then((batches) {
                  final candidates = batches
                      .where((b) => b.id != detail.id && !b.isConfirmed)
                      .toList();
                  _moveCandidatesCache = candidates;
                  return candidates;
                });

      final target = await showModalBottomSheet<BatchSummary>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (context) => _MoveStopSheetLoader(
          stop: stop,
          candidatesFuture: candidatesFuture,
        ),
      );
      if (target == null || !mounted) return;

      await repository.moveStop(token, stop.id, targetBatchId: target.id);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${stop.referenceCode ?? stop.id} moved to ${target.displayCode}.',
          ),
        ),
      );
      _invalidateEditorCaches();
      await _load(forceRefresh: true);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(describeError(ref, error))));
    }
  }

  Future<void> _showSplitSheet() async {
    final detail = _detail;
    final token = ref.read(sessionProvider)?.accessToken;
    if (detail == null || token == null || token.isEmpty) {
      return;
    }

    final stopIds = await showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _SplitBatchSheet(batch: detail),
    );
    if (stopIds == null || stopIds.isEmpty || !mounted) {
      return;
    }

    final confirmed = await showAppConfirmationDialog(
      context: context,
      title: 'Split batch?',
      message:
          '${stopIds.length} stop${stopIds.length == 1 ? '' : 's'} will move to a new batch.',
      confirmLabel: 'Split Batch',
    );
    if (!confirmed || !mounted) {
      return;
    }

    try {
      await ref
          .read(backendRepositoryProvider)
          .splitBatch(token, detail.id, stopIds: stopIds);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('A new batch was created successfully.')),
      );
      _invalidateEditorCaches();
      await _load(forceRefresh: true);
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(describeError(ref, error))));
    }
  }

  Future<void> _showMergeSheet() async {
    final detail = _detail;
    final token = ref.read(sessionProvider)?.accessToken;
    if (detail == null || token == null || token.isEmpty) {
      return;
    }

    try {
      final repository = ref.read(backendRepositoryProvider);
      final candidatesFuture = _mergeCandidatesCache != null
          ? Future<List<BatchSummary>>.value(_mergeCandidatesCache)
          : repository
                .batches(token, date: detail.batchDate, forceRefresh: true)
                .then((batches) {
                  final candidates = batches
                      .where(
                        (batch) =>
                            batch.id != detail.id &&
                            batch.hub == detail.hub &&
                            !batch.isConfirmed,
                      )
                      .toList();
                  _mergeCandidatesCache = candidates;
                  return candidates;
                });
      final selected = await showModalBottomSheet<BatchSummary>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (context) => _MergeBatchSheetLoader(
          currentBatch: detail,
          candidatesFuture: candidatesFuture,
        ),
      );
      if (selected == null || !mounted) {
        return;
      }

      final confirmed = await showAppConfirmationDialog(
        context: context,
        title: 'Merge batches?',
        message:
            '${detail.displayCode} will merge into ${selected.displayCode}. The merged batch will need route optimization again.',
        confirmLabel: 'Merge',
      );
      if (!confirmed || !mounted) {
        return;
      }

      await repository.mergeBatches(
        token,
        sourceBatchId: detail.id,
        targetBatchId: selected.id,
      );

      if (!mounted) {
        return;
      }
      _invalidateEditorCaches();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Batch merged successfully.')),
      );
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(describeError(ref, error))));
    }
  }

  Future<void> _deleteBatch() async {
    final detail = _detail;
    final token = ref.read(sessionProvider)?.accessToken;
    if (detail == null || token == null || token.isEmpty) {
      return;
    }

    final confirmed = await showAppConfirmationDialog(
      context: context,
      title: 'Delete batch?',
      message:
          'All ${detail.stopCount} stops will return to the pending pool. This cannot be undone.',
      confirmLabel: 'Delete Batch',
      destructive: true,
    );
    if (!confirmed || !mounted) {
      return;
    }

    try {
      await ref.read(backendRepositoryProvider).deleteBatch(token, detail.id);
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Batch deleted.')));
      _invalidateEditorCaches();
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(describeError(ref, error))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = _buildContent();

    if (widget.embeddedInShell) {
      return content;
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(child: content),
    );
  }

  Widget _buildContent() {
    final title = _isEditMode && _detail != null
        ? 'Edit ${_detail!.displayCode}'
        : (_detail?.displayCode ?? 'Batch Detail');
    final canEdit = _detail?.canEdit ?? false;
    final trailingActions = canEdit
        ? Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_isEditMode)
                TestKeys.semantics(
                  TestKeys.adminBatchRouteSave,
                  IconButton(
                    key: TestKeys.adminBatchRouteSave,
                    onPressed: _isSavingRoute
                        ? null
                        : (_hasRouteChanges ? _saveRouteOrder : _exitEditMode),
                    icon: _isSavingRoute
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.check_rounded, size: 20),
                  ),
                )
              else
                TestKeys.semantics(
                  TestKeys.adminBatchEditRoute,
                  IconButton(
                    key: TestKeys.adminBatchEditRoute,
                    onPressed: _enterEditMode,
                    icon: const Icon(Icons.edit_outlined, size: 20),
                  ),
                ),
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert_rounded, size: 20),
                enabled: !_isSavingRoute,
                onSelected: (value) {
                  switch (value) {
                    case 'split':
                      unawaited(_showSplitSheet());
                    case 'merge':
                      unawaited(_showMergeSheet());
                    case 'delete':
                      unawaited(_deleteBatch());
                  }
                },
                itemBuilder: (context) => [
                  PopupMenuItem<String>(
                    value: 'split',
                    child: Row(
                      children: [
                        Icon(
                          Icons.call_split_rounded,
                          size: 20,
                          color: AppColors.textSecondary,
                        ),
                        const SizedBox(width: 12),
                        const Text('Split Batch'),
                      ],
                    ),
                  ),
                  PopupMenuItem<String>(
                    value: 'merge',
                    child: Row(
                      children: [
                        Icon(
                          Icons.merge_type_rounded,
                          size: 20,
                          color: AppColors.textSecondary,
                        ),
                        const SizedBox(width: 12),
                        const Text('Merge with Another Batch'),
                      ],
                    ),
                  ),
                  const PopupMenuDivider(),
                  PopupMenuItem<String>(
                    value: 'delete',
                    child: Row(
                      children: [
                        const Icon(
                          Icons.delete_outline_rounded,
                          size: 20,
                          color: AppColors.primary,
                        ),
                        const SizedBox(width: 12),
                        const Text(
                          'Delete Batch',
                          style: TextStyle(color: AppColors.primary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          )
        : null;

    return Column(
      children: [
        CenteredTitleBar(
          title: title,
          leading: TestKeys.semantics(
            TestKeys.adminBatchMenu,
            IconButton(
              key: TestKeys.adminBatchMenu,
              onPressed: _handleBack,
              icon: Icon(
                _isEditMode ? Icons.close_rounded : Icons.arrow_back_rounded,
                size: 20,
              ),
            ),
          ),
          trailing: trailingActions,
          trailingWidth: canEdit ? 112 : null,
        ),
        if (_detail != null && !_detail!.isRouteOptimized && !_isLoading)
          _OptimizationBanner(
            isOptimizing: _isOptimizing,
            onRunOptimization: _runOptimization,
          ),
        Expanded(child: _buildBody()),
      ],
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TestKeys.semantics(
            TestKeys.adminBatchError,
            EmptyStateCard(
              key: TestKeys.adminBatchError,
              icon: Icons.error_outline_rounded,
              title: 'Unable to load batch',
              message: _error!,
            ),
          ),
          const SizedBox(height: 16),
          TestKeys.semantics(
            TestKeys.adminBatchRetry,
            ElevatedButton(
              key: TestKeys.adminBatchRetry,
              onPressed: () => _load(forceRefresh: true),
              child: const Text('Try Again'),
            ),
          ),
        ],
      );
    }

    final detail = _detail;
    if (detail == null) {
      return const SizedBox.shrink();
    }

    return RefreshIndicator(
      onRefresh: () => _load(forceRefresh: true),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          if (_isRefreshing)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: LinearProgressIndicator(minHeight: 2),
            ),
          _BatchHeroCard(
            detail: detail,
            overrideStops: _isEditMode && _hasRouteChanges ? _draftStops : null,
          ),
          const SizedBox(height: 14),
          _BatchMetaCard(detail: detail),
          const SizedBox(height: 14),
          _BatchRiderCard(
            detail: detail,
            onChangeRider: _changeRider,
            isChangingRider: _isChangingRider,
          ),
          const SizedBox(height: 14),
          _BatchRouteCard(
            detail: detail,
            isOptimizing: _isOptimizing,
            onRunOptimization: _runOptimization,
          ),
          const SizedBox(height: 18),
          if (_isEditMode) ...[
            SizedBox(
              width: double.infinity,
              child: TestKeys.semantics(
                TestKeys.adminBatchAddOrders,
                OutlinedButton.icon(
                  key: TestKeys.adminBatchAddOrders,
                  onPressed: detail.canEdit ? _showAddOrdersSheet : null,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Add Orders'),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Text(
                  'Stops (${_draftStops.length})',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                Text(
                  'Drag to reorder',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ] else
            SectionHeader(title: 'Stops (${detail.stops.length})'),
          const SizedBox(height: 8),
          if (_isEditMode)
            _EditableStopList(
              stops: _draftStops,
              onReorder: (updatedStops) {
                setState(() {
                  _draftStops = updatedStops;
                  _hasRouteChanges = true;
                });
              },
              onRemove: _removeStop,
              onMove: _moveStopToBatch,
            )
          else
            Column(
              children: detail.stops
                  .asMap()
                  .entries
                  .map(
                    (entry) => Padding(
                      padding: EdgeInsets.only(
                        bottom: entry.key == detail.stops.length - 1 ? 0 : 10,
                      ),
                      child: TestKeys.semantics(
                        TestKeys.adminBatchStop(entry.value.id),
                        _StopCard(
                          key: TestKeys.adminBatchStop(entry.value.id),
                          stop: entry.value,
                          index: entry.key + 1,
                          editable: false,
                          onRemove: null,
                          onTap: () => context.push(
                            '/admin/bookings/${entry.value.orderId}',
                          ),
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
        ],
      ),
    );
  }
}

class _OptimizationBanner extends StatelessWidget {
  const _OptimizationBanner({
    required this.isOptimizing,
    required this.onRunOptimization,
  });

  final bool isOptimizing;
  final VoidCallback onRunOptimization;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: AppColors.amberTint,
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
      child: Row(
        children: [
          const Icon(Icons.route_outlined, size: 16, color: AppColors.amber),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Route optimization needed',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          TestKeys.semantics(
            TestKeys.adminBatchOptimizeInline,
            TextButton(
              key: TestKeys.adminBatchOptimizeInline,
              onPressed: isOptimizing ? null : onRunOptimization,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                foregroundColor: AppColors.amber,
              ),
              child: isOptimizing
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.amber,
                      ),
                    )
                  : const Text('Optimize Now'),
            ),
          ),
        ],
      ),
    );
  }
}

class _BatchHeroCard extends StatelessWidget {
  const _BatchHeroCard({required this.detail, this.overrideStops});

  final BatchDetail detail;
  final List<BatchStopDetail>? overrideStops;

  @override
  Widget build(BuildContext context) {
    final stopsSource = overrideStops ?? detail.stops;
    final previewStops = overrideStops != null
        ? _routePreviewStopsFromList(stopsSource)
        : _routePreviewStops(stopsSource);
    // The map carries the route and nothing else. The code, date, stop count
    // and rider used to be painted over the tiles, where road lines and the
    // map's own legend ran straight through them; every one of those values is
    // rendered legibly elsewhere on this screen (the code in the title bar, the
    // date in _BatchMetaCard, the stop count in _BatchRouteCard and the section
    // header, the rider in _BatchRiderCard).
    return SizedBox(
      width: double.infinity,
      child: SurfaceCard(
        padding: EdgeInsets.zero,
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: AppRadii.md),
          child: SizedBox(
            height: 220,
            child: previewStops.isNotEmpty && MapsConfig.isConfigured
                ? RoutePreviewMap(
                    mapId: 'admin-batch-${detail.id}',
                    hubId: detail.hub,
                    stops: previewStops,
                    height: 220,
                  )
                : DecoratedBox(
                    decoration: const BoxDecoration(
                      borderRadius: BorderRadius.vertical(top: AppRadii.md),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF13243B), Color(0xFF21496F)],
                      ),
                    ),
                    child: Opacity(
                      opacity: 0.14,
                      child: CustomPaint(painter: _RoutePreviewPainter()),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _BatchMetaCard extends StatelessWidget {
  const _BatchMetaCard({required this.detail});

  final BatchDetail detail;

  @override
  Widget build(BuildContext context) {
    final batchStatus = statusStyleFor(detail.status);
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _formatBatchDate(detail.batchDate),
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              InfoPill(
                label: formatStatusLabel(detail.hub),
                backgroundColor: AppColors.primaryTint,
                foregroundColor: AppColors.primary,
              ),
              // The batch's own state, in the app-wide status vocabulary, so
              // this pill matches the one on the batch card that led here.
              // It used to be coloured by isRouteOptimized, which answers a
              // different question than the label it sits behind.
              InfoPill(
                label: detail.displayStatus,
                icon: batchStatus.icon,
                backgroundColor: batchStatus.background,
                foregroundColor: batchStatus.foreground,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _BatchRiderCard extends StatelessWidget {
  const _BatchRiderCard({
    required this.detail,
    required this.onChangeRider,
    required this.isChangingRider,
  });

  final BatchDetail detail;
  final VoidCallback onChangeRider;
  final bool isChangingRider;

  @override
  Widget build(BuildContext context) {
    final coverage = detail.assignedRiderCoverageZone.isEmpty
        ? 'No coverage zone listed'
        : detail.assignedRiderCoverageZone.join(', ');

    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: AppColors.primaryTint,
                foregroundColor: AppColors.primary,
                child: const Icon(Icons.electric_moped_rounded),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      detail.assignedRiderName ?? 'No rider assigned',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      coverage,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: TestKeys.semantics(
              TestKeys.adminBatchChangeRider,
              OutlinedButton(
                key: TestKeys.adminBatchChangeRider,
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: isChangingRider ? null : onChangeRider,
                child: isChangingRider
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Change Rider'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BatchRouteCard extends StatelessWidget {
  const _BatchRouteCard({
    required this.detail,
    required this.isOptimizing,
    required this.onRunOptimization,
  });

  final BatchDetail detail;
  final bool isOptimizing;
  final VoidCallback onRunOptimization;

  @override
  Widget build(BuildContext context) {
    final accent = detail.isRouteOptimized ? AppColors.teal : AppColors.amber;
    final label = detail.isRouteOptimized
        ? 'Optimized Route'
        : 'Route Optimization Needed';

    return SurfaceCard(
      tint: detail.isRouteOptimized ? AppColors.tealTint : AppColors.amberTint,
      borderColor: accent.withValues(alpha: 0.22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                detail.isRouteOptimized
                    ? Icons.check_circle_outline_rounded
                    : Icons.route_outlined,
                color: accent,
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: accent,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 16,
            runSpacing: 10,
            children: [
              _MetricChip(
                label: 'Distance',
                value: detail.totalDistanceKm == null
                    ? '--'
                    : '${detail.totalDistanceKm!.toStringAsFixed(1)} km',
              ),
              _MetricChip(
                label: 'Est. Time',
                value: detail.estimatedDurationHours == null
                    ? '--'
                    : '~${detail.estimatedDurationHours!.toStringAsFixed(1)} hrs',
              ),
              _MetricChip(label: 'Stops', value: '${detail.stopCount}'),
            ],
          ),
          if (!detail.isRouteOptimized) ...[
            const SizedBox(height: 14),
            TestKeys.semantics(
              TestKeys.adminBatchRunVrp,
              ElevatedButton(
                key: TestKeys.adminBatchRunVrp,
                onPressed: isOptimizing ? null : onRunOptimization,
                child: isOptimizing
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Run VRP Optimization'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MetricChip extends StatelessWidget {
  const _MetricChip({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
        ),
      ],
    );
  }
}

class _EditableStopList extends StatelessWidget {
  const _EditableStopList({
    required this.stops,
    required this.onReorder,
    required this.onRemove,
    required this.onMove,
  });

  final List<BatchStopDetail> stops;
  final ValueChanged<List<BatchStopDetail>> onReorder;
  final ValueChanged<BatchStopDetail> onRemove;
  final ValueChanged<BatchStopDetail> onMove;

  @override
  Widget build(BuildContext context) {
    return ReorderableListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: stops.length,
      onReorder: (oldIndex, newIndex) {
        final updated = List<BatchStopDetail>.from(stops);
        if (newIndex > oldIndex) {
          newIndex -= 1;
        }
        final item = updated.removeAt(oldIndex);
        updated.insert(newIndex, item);
        onReorder(updated);
      },
      proxyDecorator: (child, index, animation) => Material(
        elevation: 4,
        borderRadius: BorderRadius.circular(16),
        child: child,
      ),
      buildDefaultDragHandles: false,
      itemBuilder: (context, index) {
        final stop = stops[index];
        return Padding(
          key: ValueKey(stop.id),
          padding: EdgeInsets.only(bottom: index == stops.length - 1 ? 0 : 10),
          child: TestKeys.semantics(
            TestKeys.adminBatchStop(stop.id),
            _StopCard(
              key: TestKeys.adminBatchStop(stop.id),
              stop: stop,
              index: index + 1,
              editable: true,
              showDragHandle: true,
              dragIndex: index,
              onRemove: () => onRemove(stop),
              onMove: () => onMove(stop),
            ),
          ),
        );
      },
    );
  }
}

class _StopCard extends StatelessWidget {
  const _StopCard({
    super.key,
    required this.stop,
    required this.index,
    this.editable = false,
    this.showDragHandle = false,
    this.dragIndex,
    this.onRemove,
    this.onMove,
    this.onTap,
  });

  final BatchStopDetail stop;
  final int index;
  final bool editable;
  final bool showDragHandle;
  final int? dragIndex;
  final VoidCallback? onRemove;
  final VoidCallback? onMove;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final target = stop.target;
    final isPickup = target.isPickup;
    final typeColor = isPickup ? AppColors.teal : AppColors.primary;
    final background = stop.isCompleted
        ? AppColors.tealTint
        : AppColors.surface;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: background,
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
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              color: stop.isCompleted
                                  ? AppColors.teal
                                  : typeColor,
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              '$index',
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              stop.referenceCode ?? stop.id,
                              style: Theme.of(context).textTheme.labelMedium
                                  ?.copyWith(
                                    color: AppColors.textSecondary,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: isPickup
                                  ? AppColors.tealTint
                                  : AppColors.primaryTint,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              target.kind.chipLabel,
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: isPickup
                                        ? AppColors.teal
                                        : AppColors.primary,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 0.5,
                                  ),
                            ),
                          ),
                          if (showDragHandle && dragIndex != null) ...[
                            const SizedBox(width: 6),
                            ReorderableDragStartListener(
                              index: dragIndex!,
                              child: const Icon(
                                Icons.drag_indicator_rounded,
                                color: AppColors.textTertiary,
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 10),
                      // The stop's own destination leads. Rendering the order's
                      // endpoints made the PICKUP and DELIVERY stops of one
                      // order byte-identical apart from the chip, so neither
                      // said where the rider actually goes for that stop.
                      _StopLine(
                        icon: isPickup
                            ? Icons.place_outlined
                            : Icons.adjust_rounded,
                        label: target.targetLine,
                        subLabel: target.address,
                      ),
                      if (target.counterpartLine != null) ...[
                        const SizedBox(height: 8),
                        _StopLine(
                          icon: isPickup
                              ? Icons.adjust_rounded
                              : Icons.place_outlined,
                          label: target.counterpartLine!,
                          subLabel: target.counterpartAddress,
                          dimmed: true,
                        ),
                      ],
                      if ((stop.timeWindowPreference ?? '').isNotEmpty) ...[
                        const SizedBox(height: 8),
                        _StopLine(
                          icon: Icons.schedule_outlined,
                          label: formatStatusLabel(
                            stop.timeWindowPreference ?? '',
                          ),
                        ),
                      ],
                      if (_hasMorningConflict(stop)) ...[
                        const SizedBox(height: 10),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.amberTint,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            'Conflict: Routed for PM but prefers AM',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: AppColors.amber,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ),
                      ],
                      if (editable && (onRemove != null || onMove != null)) ...[
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            if (onMove != null)
                              TestKeys.semantics(
                                TestKeys.adminBatchStopMove(stop.id),
                                TextButton(
                                  key: TestKeys.adminBatchStopMove(stop.id),
                                  onPressed: onMove,
                                  style: TextButton.styleFrom(
                                    foregroundColor: AppColors.textSecondary,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                    minimumSize: Size.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  child: const Text('Move to Batch'),
                                ),
                              ),
                            if (onRemove != null && onMove != null)
                              const SizedBox(width: 4),
                            if (onRemove != null)
                              TestKeys.semantics(
                                TestKeys.adminBatchStopRemove(stop.id),
                                TextButton(
                                  key: TestKeys.adminBatchStopRemove(stop.id),
                                  onPressed: onRemove,
                                  style: TextButton.styleFrom(
                                    foregroundColor: AppColors.primary,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                    minimumSize: Size.zero,
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  child: const Text('Remove'),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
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

class _StopLine extends StatelessWidget {
  const _StopLine({
    required this.icon,
    required this.label,
    this.subLabel,
    this.dimmed = false,
  });

  final IconData icon;
  final String label;
  final String? subLabel;

  /// Used for the other end of the order, which is context rather than
  /// somewhere the rider goes for this stop.
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 26,
          child: Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(
                icon,
                size: 16,
                color: dimmed
                    ? AppColors.textTertiary
                    : AppColors.textSecondary,
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: dimmed ? AppColors.textSecondary : null,
                ),
              ),
              if (subLabel != null && subLabel!.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  subLabel!,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textTertiary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _BatchRiderPickerSheet extends StatefulWidget {
  const _BatchRiderPickerSheet({required this.batch, required this.riders});

  final BatchDetail batch;
  final List<AdminRiderSummary> riders;

  @override
  State<_BatchRiderPickerSheet> createState() => _BatchRiderPickerSheetState();
}

class _BatchRiderPickerSheetState extends State<_BatchRiderPickerSheet> {
  String? _selectedRiderId;

  @override
  void initState() {
    super.initState();
    _selectedRiderId = widget.batch.assignedRiderId;
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Change Rider', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 6),
            Text(
              'Assigning rider for ${widget.batch.displayCode} • ${widget.batch.stopCount} stops • ${formatStatusLabel(widget.batch.hub)}',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: widget.riders.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final rider = widget.riders[index];
                  final selected = rider.id == _selectedRiderId;
                  final subtitle = rider.coverageZone.isEmpty
                      ? rider.email
                      : '${rider.coverageZone.join(', ')} • ${formatStatusLabel(rider.status)}';

                  return TestKeys.semantics(
                    TestKeys.adminBatchRiderOption(rider.id),
                    InkWell(
                      key: TestKeys.adminBatchRiderOption(rider.id),
                      onTap: () => setState(() => _selectedRiderId = rider.id),
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: selected
                              ? AppColors.primaryTint
                              : AppColors.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: selected
                                ? AppColors.primary
                                : AppColors.border,
                          ),
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              backgroundColor: selected
                                  ? AppColors.primary
                                  : AppColors.surfaceAlt,
                              foregroundColor: selected
                                  ? Colors.white
                                  : AppColors.textSecondary,
                              child: const Icon(Icons.electric_moped_rounded),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    rider.fullName,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    subtitle,
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(
                                          color: AppColors.textSecondary,
                                        ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    rider.currentBatchId == null
                                        ? 'No active batch'
                                        : rider.currentBatchId!,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(
                                          color: AppColors.textTertiary,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                            _SelectionIndicator(selected: selected),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 16),
            TestKeys.semantics(
              TestKeys.adminBatchRiderConfirm,
              ElevatedButton(
                key: TestKeys.adminBatchRiderConfirm,
                onPressed: _selectedRiderId == null
                    ? null
                    : () {
                        final rider = widget.riders.firstWhere(
                          (item) => item.id == _selectedRiderId,
                        );
                        Navigator.of(context).pop(rider);
                      },
                child: const Text('Confirm Change'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MoveStopSheetLoader extends ConsumerWidget {
  const _MoveStopSheetLoader({
    required this.stop,
    required this.candidatesFuture,
  });

  final BatchStopDetail stop;
  final Future<List<BatchSummary>> candidatesFuture;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FutureBuilder<List<BatchSummary>>(
      future: candidatesFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return _AsyncBottomSheetState(
            title: 'Move to Another Batch',
            subtitle: stop.referenceCode ?? stop.id,
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        }

        if (snapshot.hasError) {
          return _AsyncBottomSheetState(
            title: 'Move to Another Batch',
            subtitle: stop.referenceCode ?? stop.id,
            child: TestKeys.semantics(
              TestKeys.adminBatchListError,
              EmptyStateCard(
                key: TestKeys.adminBatchListError,
                icon: Icons.error_outline_rounded,
                title: 'Unable to load batches',
                message: describeError(ref, snapshot.error),
              ),
            ),
          );
        }

        return _MoveStopSheet(
          stop: stop,
          candidates: snapshot.data ?? const [],
        );
      },
    );
  }
}

class _MoveStopSheet extends StatefulWidget {
  const _MoveStopSheet({required this.stop, required this.candidates});

  final BatchStopDetail stop;
  final List<BatchSummary> candidates;

  @override
  State<_MoveStopSheet> createState() => _MoveStopSheetState();
}

class _MoveStopSheetState extends State<_MoveStopSheet> {
  String? _selectedBatchId;

  @override
  Widget build(BuildContext context) {
    final isPickup = widget.stop.type == 'pickup';
    final typeColor = isPickup ? AppColors.teal : AppColors.primary;
    final typeLabel = isPickup ? 'Pickup' : 'Delivery';

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Move to Another Batch',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                InfoPill(
                  label: typeLabel,
                  backgroundColor: typeColor.withValues(alpha: 0.12),
                  foregroundColor: typeColor,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.stop.referenceCode ?? widget.stop.id,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (widget.candidates.isEmpty)
              TestKeys.semantics(
                TestKeys.adminBatchListEmpty,
                const EmptyStateCard(
                  key: TestKeys.adminBatchListEmpty,
                  icon: Icons.grid_view_rounded,
                  title: 'No available batches',
                  message:
                      'There are no other editable batches for this date to move to.',
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: widget.candidates.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final batch = widget.candidates[index];
                    final selected = batch.id == _selectedBatchId;
                    return TestKeys.semantics(
                      TestKeys.adminBatchTarget(batch.id),
                      InkWell(
                        key: TestKeys.adminBatchTarget(batch.id),
                        onTap: () =>
                            setState(() => _selectedBatchId = batch.id),
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: selected
                                ? AppColors.primaryTint
                                : AppColors.surface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: selected
                                  ? AppColors.primary
                                  : AppColors.border,
                            ),
                          ),
                          child: Row(
                            children: [
                              _SelectionIndicator(selected: selected),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          batch.displayCode,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                        const SizedBox(width: 8),
                                        InfoPill(
                                          label:
                                              batch.hub
                                                  .substring(0, 1)
                                                  .toUpperCase() +
                                              batch.hub.substring(1),
                                          backgroundColor: AppColors.surfaceAlt,
                                          foregroundColor:
                                              AppColors.textSecondary,
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      batch.assignedRiderName ?? 'Unassigned',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(
                                            color: AppColors.textSecondary,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                '${batch.stopCount} stops',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: AppColors.textTertiary),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            if (widget.candidates.isNotEmpty) ...[
              const SizedBox(height: 16),
              TestKeys.semantics(
                TestKeys.adminBatchMoveStopSubmit,
                ElevatedButton(
                  key: TestKeys.adminBatchMoveStopSubmit,
                  onPressed: _selectedBatchId == null
                      ? null
                      : () {
                          final batch = widget.candidates.firstWhere(
                            (b) => b.id == _selectedBatchId,
                          );
                          Navigator.of(context).pop(batch);
                        },
                  child: const Text('Move Stop'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AddOrdersSheet extends StatefulWidget {
  const _AddOrdersSheet({required this.batch, required this.stops});

  final BatchDetail batch;
  final List<BatchStopDetail> stops;

  @override
  State<_AddOrdersSheet> createState() => _AddOrdersSheetState();
}

class _AddOrdersSheetState extends State<_AddOrdersSheet> {
  final Set<String> _selectedIds = <String>{};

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
              'Add Orders to Batch',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            Text(
              '${widget.batch.displayCode} • Select unassigned orders',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),
            if (widget.stops.isEmpty)
              TestKeys.semantics(
                TestKeys.adminBatchOrdersEmpty,
                const EmptyStateCard(
                  key: TestKeys.adminBatchOrdersEmpty,
                  icon: Icons.inventory_2_outlined,
                  title: 'No eligible orders',
                  message:
                      'There are no unassigned stops for this date and hub.',
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: widget.stops.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final stop = widget.stops[index];
                    final selected = _selectedIds.contains(stop.id);
                    return TestKeys.semantics(
                      TestKeys.adminBatchStopPick(stop.id),
                      InkWell(
                        key: TestKeys.adminBatchStopPick(stop.id),
                        onTap: () {
                          setState(() {
                            if (!selected) {
                              _selectedIds.add(stop.id);
                            } else {
                              _selectedIds.remove(stop.id);
                            }
                          });
                        },
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: selected
                                ? AppColors.primaryTint
                                : AppColors.surface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: selected
                                  ? AppColors.primary
                                  : AppColors.border,
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Checkbox(
                                value: selected,
                                onChanged: (_) {
                                  setState(() {
                                    if (!selected) {
                                      _selectedIds.add(stop.id);
                                    } else {
                                      _selectedIds.remove(stop.id);
                                    }
                                  });
                                },
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      stop.referenceCode ?? stop.id,
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelMedium
                                          ?.copyWith(
                                            color: AppColors.textSecondary,
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      stop.target.targetLine,
                                      style: Theme.of(
                                        context,
                                      ).textTheme.bodyMedium,
                                    ),
                                    Text(
                                      stop.target.address,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color: AppColors.textTertiary,
                                          ),
                                    ),
                                    if (stop.target.counterpartLine !=
                                        null) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        stop.target.counterpartLine!,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodyMedium
                                            ?.copyWith(
                                              color: AppColors.textSecondary,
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
                    );
                  },
                ),
              ),
            if (widget.stops.isNotEmpty) ...[
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: AppColors.primaryTint,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '${_selectedIds.length} order${_selectedIds.length == 1 ? '' : 's'} selected',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              TestKeys.semantics(
                TestKeys.adminBatchAddToBatch,
                ElevatedButton(
                  key: TestKeys.adminBatchAddToBatch,
                  onPressed: _selectedIds.isEmpty
                      ? null
                      : () => Navigator.of(context).pop(_selectedIds.toList()),
                  child: const Text('Add to Batch'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AddOrdersSheetLoader extends ConsumerWidget {
  const _AddOrdersSheetLoader({required this.batch, required this.stopsFuture});

  final BatchDetail batch;
  final Future<List<BatchStopDetail>> stopsFuture;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FutureBuilder<List<BatchStopDetail>>(
      future: stopsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return _AsyncBottomSheetState(
            title: 'Add Orders to Batch',
            subtitle: '${batch.displayCode} • Select unassigned orders',
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        }

        if (snapshot.hasError) {
          return _AsyncBottomSheetState(
            title: 'Add Orders to Batch',
            subtitle: '${batch.displayCode} • Select unassigned orders',
            child: TestKeys.semantics(
              TestKeys.adminBatchOrdersError,
              EmptyStateCard(
                key: TestKeys.adminBatchOrdersError,
                icon: Icons.error_outline_rounded,
                title: 'Unable to load orders',
                message: describeError(ref, snapshot.error),
              ),
            ),
          );
        }

        return _AddOrdersSheet(batch: batch, stops: snapshot.data ?? const []);
      },
    );
  }
}

class _SplitBatchSheet extends StatefulWidget {
  const _SplitBatchSheet({required this.batch});

  final BatchDetail batch;

  @override
  State<_SplitBatchSheet> createState() => _SplitBatchSheetState();
}

class _SplitBatchSheetState extends State<_SplitBatchSheet> {
  final Set<String> _selectedIds = <String>{};

  int get _movingCount => _selectedIds.length;
  int get _stayingCount => widget.batch.stops.length - _selectedIds.length;

  @override
  Widget build(BuildContext context) {
    final allSelected = _selectedIds.length == widget.batch.stops.length;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Split Batch', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 6),
            Text(
              'Select stops to move into a new batch.',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 14),
            // Live two-bin counter
            Row(
              children: [
                Expanded(
                  child: _SplitBinChip(
                    label: widget.batch.displayCode,
                    count: _stayingCount,
                    accent: AppColors.primary,
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8),
                  child: Icon(
                    Icons.arrow_forward_rounded,
                    size: 16,
                    color: AppColors.textTertiary,
                  ),
                ),
                Expanded(
                  child: _SplitBinChip(
                    label: 'New Batch',
                    count: _movingCount,
                    accent: _movingCount > 0
                        ? AppColors.teal
                        : AppColors.textTertiary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            // Select All / Clear shortcuts
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TestKeys.semantics(
                  TestKeys.adminBatchSplitSelectAll,
                  TextButton(
                    key: TestKeys.adminBatchSplitSelectAll,
                    onPressed: allSelected
                        ? null
                        : () => setState(() {
                            _selectedIds.addAll(
                              widget.batch.stops.map((s) => s.id),
                            );
                          }),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('Select All'),
                  ),
                ),
                Text(
                  ' · ',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textTertiary,
                  ),
                ),
                TestKeys.semantics(
                  TestKeys.adminBatchSplitClear,
                  TextButton(
                    key: TestKeys.adminBatchSplitClear,
                    onPressed: _selectedIds.isEmpty
                        ? null
                        : () => setState(() => _selectedIds.clear()),
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: const Text('Clear'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: widget.batch.stops.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final stop = widget.batch.stops[index];
                  final selected = _selectedIds.contains(stop.id);
                  return TestKeys.semantics(
                    TestKeys.adminBatchStopPick(stop.id),
                    InkWell(
                      key: TestKeys.adminBatchStopPick(stop.id),
                      onTap: () {
                        setState(() {
                          if (!selected) {
                            _selectedIds.add(stop.id);
                          } else {
                            _selectedIds.remove(stop.id);
                          }
                        });
                      },
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: selected
                              ? AppColors.tealTint
                              : AppColors.surface,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: selected ? AppColors.teal : AppColors.border,
                          ),
                        ),
                        child: Row(
                          children: [
                            Checkbox(
                              value: selected,
                              activeColor: AppColors.teal,
                              onChanged: (_) {
                                setState(() {
                                  if (!selected) {
                                    _selectedIds.add(stop.id);
                                  } else {
                                    _selectedIds.remove(stop.id);
                                  }
                                });
                              },
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    stop.referenceCode ?? stop.id,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium
                                        ?.copyWith(
                                          color: AppColors.textSecondary,
                                          fontWeight: FontWeight.w700,
                                        ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    stop.target.targetLine,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodyMedium,
                                  ),
                                  Text(
                                    stop.target.address,
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(
                                          color: AppColors.textTertiary,
                                        ),
                                  ),
                                  if (stop.target.counterpartLine != null) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      stop.target.counterpartLine!,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(
                                            color: AppColors.textSecondary,
                                          ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            if (selected)
                              const Icon(
                                Icons.arrow_forward_rounded,
                                size: 16,
                                color: AppColors.teal,
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 14),
            TestKeys.semantics(
              TestKeys.adminBatchSplitSubmit,
              ElevatedButton(
                key: TestKeys.adminBatchSplitSubmit,
                onPressed: _selectedIds.isEmpty || allSelected
                    ? null
                    : () => Navigator.of(context).pop(_selectedIds.toList()),
                child: Text(
                  _movingCount == 0
                      ? 'Move Stops to New Batch'
                      : 'Move $_movingCount ${_movingCount == 1 ? 'Stop' : 'Stops'} to New Batch',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SplitBinChip extends StatelessWidget {
  const _SplitBinChip({
    required this.label,
    required this.count,
    required this.accent,
  });

  final String label;
  final int count;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: accent,
              fontWeight: FontWeight.w700,
            ),
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            '$count ${count == 1 ? 'stop' : 'stops'}',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: accent,
            ),
          ),
        ],
      ),
    );
  }
}

class _MergeBatchSheet extends StatefulWidget {
  const _MergeBatchSheet({
    required this.currentBatch,
    required this.candidates,
  });

  final BatchDetail currentBatch;
  final List<BatchSummary> candidates;

  @override
  State<_MergeBatchSheet> createState() => _MergeBatchSheetState();
}

class _MergeBatchSheetState extends State<_MergeBatchSheet> {
  String? _selectedBatchId;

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
              'Merge with Another Batch',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            Text(
              '${widget.currentBatch.displayCode} (${widget.currentBatch.stopCount} stops) • ${formatStatusLabel(widget.currentBatch.hub)}',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),
            if (widget.candidates.isEmpty)
              TestKeys.semantics(
                TestKeys.adminBatchMergeEmpty,
                const EmptyStateCard(
                  key: TestKeys.adminBatchMergeEmpty,
                  icon: Icons.merge_type_rounded,
                  title: 'No merge targets',
                  message:
                      'There are no other editable batches for this date and hub.',
                ),
              )
            else
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: widget.candidates.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final batch = widget.candidates[index];
                    final selected = batch.id == _selectedBatchId;
                    final mergedStopCount =
                        batch.stopCount + widget.currentBatch.stopCount;
                    return TestKeys.semantics(
                      TestKeys.adminBatchTarget(batch.id),
                      InkWell(
                        key: TestKeys.adminBatchTarget(batch.id),
                        onTap: () =>
                            setState(() => _selectedBatchId = batch.id),
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: selected
                                ? AppColors.primaryTint
                                : AppColors.surface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: selected
                                  ? AppColors.primary
                                  : AppColors.border,
                            ),
                          ),
                          child: Row(
                            children: [
                              _SelectionIndicator(selected: selected),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      batch.displayCode,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      batch.assignedRiderName ?? 'Unassigned',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(
                                            color: AppColors.textSecondary,
                                          ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '$mergedStopCount stops total after merge',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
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
                  },
                ),
              ),
            if (widget.candidates.isNotEmpty) ...[
              if (_selectedBatchId != null) ...[
                const SizedBox(height: 14),
                _MergePreviewCard(
                  sourceDisplayCode: widget.currentBatch.displayCode,
                  sourceStopCount: widget.currentBatch.stopCount,
                  targetDisplayCode: widget.candidates
                      .firstWhere((b) => b.id == _selectedBatchId)
                      .displayCode,
                  targetStopCount: widget.candidates
                      .firstWhere((b) => b.id == _selectedBatchId)
                      .stopCount,
                ),
              ],
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.amberTint,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'The merged batch will be re-optimized.',
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: AppColors.textPrimary),
                ),
              ),
              const SizedBox(height: 14),
              TestKeys.semantics(
                TestKeys.adminBatchMergeSubmit,
                ElevatedButton(
                  key: TestKeys.adminBatchMergeSubmit,
                  onPressed: _selectedBatchId == null
                      ? null
                      : () {
                          final batch = widget.candidates.firstWhere(
                            (item) => item.id == _selectedBatchId,
                          );
                          Navigator.of(context).pop(batch);
                        },
                  child: const Text('Merge Batches'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MergePreviewCard extends StatelessWidget {
  const _MergePreviewCard({
    required this.sourceDisplayCode,
    required this.sourceStopCount,
    required this.targetDisplayCode,
    required this.targetStopCount,
  });

  final String sourceDisplayCode;
  final int sourceStopCount;
  final String targetDisplayCode;
  final int targetStopCount;

  @override
  Widget build(BuildContext context) {
    final mergedCount = sourceStopCount + targetStopCount;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.primaryTint,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.20)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: _MergeBatchChip(
                  label: sourceDisplayCode,
                  count: sourceStopCount,
                  isSource: true,
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Icon(
                  Icons.arrow_forward_rounded,
                  color: AppColors.primary,
                  size: 18,
                ),
              ),
              Expanded(
                child: _MergeBatchChip(
                  label: targetDisplayCode,
                  count: targetStopCount,
                  isSource: false,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '$sourceDisplayCode will be absorbed into $targetDisplayCode.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 4),
          RichText(
            text: TextSpan(
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
              children: [
                const TextSpan(text: 'Result: '),
                TextSpan(
                  text: '$mergedCount stops',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
                const TextSpan(text: ' • Re-optimization required'),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MergeBatchChip extends StatelessWidget {
  const _MergeBatchChip({
    required this.label,
    required this.count,
    required this.isSource,
  });

  final String label;
  final int count;
  final bool isSource;

  @override
  Widget build(BuildContext context) {
    final fgColor = isSource ? AppColors.textSecondary : AppColors.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: isSource
            ? AppColors.surface
            : AppColors.primary.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isSource
              ? AppColors.border
              : AppColors.primary.withValues(alpha: 0.30),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: fgColor,
              fontWeight: FontWeight.w700,
            ),
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(
            '$count stops',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: fgColor,
              decoration: isSource ? TextDecoration.lineThrough : null,
              decorationColor: fgColor,
            ),
          ),
        ],
      ),
    );
  }
}

class _MergeBatchSheetLoader extends ConsumerWidget {
  const _MergeBatchSheetLoader({
    required this.currentBatch,
    required this.candidatesFuture,
  });

  final BatchDetail currentBatch;
  final Future<List<BatchSummary>> candidatesFuture;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FutureBuilder<List<BatchSummary>>(
      future: candidatesFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return _AsyncBottomSheetState(
            title: 'Merge with Another Batch',
            subtitle:
                '${currentBatch.id} (${currentBatch.stopCount} stops) • ${formatStatusLabel(currentBatch.hub)}',
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        }

        if (snapshot.hasError) {
          return _AsyncBottomSheetState(
            title: 'Merge with Another Batch',
            subtitle:
                '${currentBatch.id} (${currentBatch.stopCount} stops) • ${formatStatusLabel(currentBatch.hub)}',
            child: TestKeys.semantics(
              TestKeys.adminBatchMergeError,
              EmptyStateCard(
                key: TestKeys.adminBatchMergeError,
                icon: Icons.error_outline_rounded,
                title: 'Unable to load merge targets',
                message: describeError(ref, snapshot.error),
              ),
            ),
          );
        }

        return _MergeBatchSheet(
          currentBatch: currentBatch,
          candidates: snapshot.data ?? const [],
        );
      },
    );
  }
}

class _AsyncBottomSheetState extends StatelessWidget {
  const _AsyncBottomSheetState({
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 6),
            Text(
              subtitle,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),
            child,
          ],
        ),
      ),
    );
  }
}

class _SelectionIndicator extends StatelessWidget {
  const _SelectionIndicator({required this.selected});

  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Icon(
      selected
          ? Icons.radio_button_checked_rounded
          : Icons.radio_button_off_rounded,
      color: selected ? AppColors.primary : AppColors.textTertiary,
    );
  }
}

class _RoutePreviewPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final linePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.22)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;

    final dotPaint = Paint()..color = Colors.white.withValues(alpha: 0.6);
    final path = Path()
      ..moveTo(size.width * 0.16, size.height * 0.72)
      ..quadraticBezierTo(
        size.width * 0.26,
        size.height * 0.22,
        size.width * 0.48,
        size.height * 0.48,
      )
      ..quadraticBezierTo(
        size.width * 0.72,
        size.height * 0.82,
        size.width * 0.86,
        size.height * 0.30,
      );
    canvas.drawPath(path, linePaint);

    for (final point in [
      Offset(size.width * 0.18, size.height * 0.70),
      Offset(size.width * 0.35, size.height * 0.30),
      Offset(size.width * 0.52, size.height * 0.54),
      Offset(size.width * 0.82, size.height * 0.36),
    ]) {
      canvas.drawCircle(point, 8, dotPaint);
      canvas.drawCircle(
        point,
        16,
        Paint()..color = Colors.white.withValues(alpha: 0.08),
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

bool _hasMorningConflict(BatchStopDetail stop) {
  return (stop.timeWindowPreference ?? '').toLowerCase() == 'morning' &&
      (stop.routeSequenceIndex ?? 0) >= 2;
}

List<RoutePreviewStop> _routePreviewStopsFromList(List<BatchStopDetail> stops) {
  return stops
      .where(
        (stop) => stop.latitude.abs() > 0.0001 || stop.longitude.abs() > 0.0001,
      )
      .toList(growable: false)
      .asMap()
      .entries
      .map(
        (entry) => RoutePreviewStop(
          id: entry.value.id,
          sequence: entry.key + 1,
          latitude: entry.value.latitude,
          longitude: entry.value.longitude,
          isPickup: entry.value.type == 'pickup',
          title:
              '${entry.key + 1}. ${entry.value.type == 'pickup' ? 'Pickup' : 'Delivery'}',
          snippet: entry.value.referenceCode ?? entry.value.address,
        ),
      )
      .toList(growable: false);
}

List<RoutePreviewStop> _routePreviewStops(List<BatchStopDetail> stops) {
  final ordered = [...stops]
    ..sort((left, right) {
      final leftIndex = left.routeSequenceIndex ?? 999;
      final rightIndex = right.routeSequenceIndex ?? 999;
      if (leftIndex != rightIndex) {
        return leftIndex.compareTo(rightIndex);
      }
      if (left.createdAt != right.createdAt) {
        return left.createdAt.compareTo(right.createdAt);
      }
      return left.id.compareTo(right.id);
    });

  return ordered
      .where(
        (stop) => stop.latitude.abs() > 0.0001 || stop.longitude.abs() > 0.0001,
      )
      .toList(growable: false)
      .asMap()
      .entries
      .map(
        (entry) => RoutePreviewStop(
          id: entry.value.id,
          sequence: entry.key + 1,
          latitude: entry.value.latitude,
          longitude: entry.value.longitude,
          isPickup: entry.value.type == 'pickup',
          title:
              '${entry.key + 1}. ${entry.value.type == 'pickup' ? 'Pickup' : 'Delivery'}',
          snippet: entry.value.referenceCode ?? entry.value.address,
        ),
      )
      .toList(growable: false);
}

String _formatBatchDate(String value) {
  return formatPhilippineRaw(value, 'MMM d, yyyy');
}
