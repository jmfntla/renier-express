import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../config/maps_config.dart';
import '../../config/design_tokens.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../utils/philippine_time.dart';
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
  bool _isReorderMode = false;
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
          _isReorderMode = false;
        }
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = error.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
        _isRefreshing = false;
      });
    }
  }

  void _invalidateEditorCaches() {
    _eligibleStopsCache = null;
    _mergeCandidatesCache = null;
  }

  void _exitEditMode() {
    if (!mounted) {
      return;
    }
    setState(() {
      _isEditMode = false;
      _isReorderMode = false;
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
      _isReorderMode = false;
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
        ),
      );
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
        ),
      );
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

    final riders = [..._riders]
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
        ),
      );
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
        ),
      );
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
        ),
      );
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
        ),
      );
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
        ),
      );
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
        ),
      );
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

    return Column(
      children: [
        CenteredTitleBar(
          title: title,
          leading: IconButton(
            onPressed: _handleBack,
            icon: Icon(
              _isEditMode ? Icons.close_rounded : Icons.arrow_back_rounded,
              size: 20,
            ),
          ),
          trailing: _isEditMode
              ? IconButton(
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
                )
              : ((_detail?.canEdit ?? false)
                    ? IconButton(
                        onPressed: _enterEditMode,
                        icon: const Icon(Icons.edit_outlined, size: 20),
                      )
                    : null),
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
          EmptyStateCard(
            icon: Icons.error_outline_rounded,
            title: 'Unable to load batch',
            message: _error!,
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: () => _load(forceRefresh: true),
            child: const Text('Try Again'),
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
            overrideStops: _isReorderMode && _hasRouteChanges
                ? _draftStops
                : null,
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
              child: OutlinedButton.icon(
                onPressed: detail.canEdit ? _showAddOrdersSheet : null,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Add Orders'),
              ),
            ),
            const SizedBox(height: 14),
            SwitchListTile.adaptive(
              contentPadding: EdgeInsets.zero,
              value: _isReorderMode,
              activeTrackColor: AppColors.primaryTint,
              activeThumbColor: AppColors.primary,
              onChanged: (value) {
                setState(() => _isReorderMode = value);
              },
              title: const Text('Re-arrange Mode'),
              subtitle: Text(
                _isReorderMode
                    ? 'Drag stops to adjust the route order.'
                    : 'Turn on to re-order stops before saving.',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
              ),
            ),
            const SizedBox(height: 8),
          ] else
            SectionHeader(title: 'Deliveries (${detail.stops.length})'),
          const SizedBox(height: 8),
          _isEditMode && _isReorderMode
              ? _EditableStopList(
                  stops: _draftStops,
                  onReorder: (updatedStops) {
                    setState(() {
                      _draftStops = updatedStops;
                      _hasRouteChanges = true;
                    });
                  },
                  onRemove: _removeStop,
                )
              : Column(
                  children: (_isEditMode ? _draftStops : detail.stops)
                      .asMap()
                      .entries
                      .map(
                        (entry) => Padding(
                          padding: EdgeInsets.only(
                            bottom: entry.key == detail.stops.length - 1
                                ? 0
                                : 10,
                          ),
                          child: _StopCard(
                            stop: entry.value,
                            index: entry.key + 1,
                            editable: _isEditMode,
                            onRemove: _isEditMode
                                ? () => _removeStop(entry.value)
                                : null,
                          ),
                        ),
                      )
                      .toList(),
                ),
          if (_isEditMode) ...[
            const SizedBox(height: 24),
            Text(
              'Batch Actions',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: detail.canEdit ? _showSplitSheet : null,
              child: const Text('Split Batch'),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: detail.canEdit ? _showMergeSheet : null,
              child: const Text('Merge with Another Batch'),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: detail.canEdit ? _deleteBatch : null,
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primary,
                side: const BorderSide(color: AppColors.primary),
              ),
              child: const Text('Delete Batch'),
            ),
          ],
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
    return SizedBox(
      width: double.infinity,
      child: SurfaceCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: AppRadii.md),
            child: SizedBox(
              height: 220,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: previewStops.isNotEmpty && MapsConfig.isConfigured
                        ? RoutePreviewMap(
                            mapId: 'admin-batch-${detail.id}',
                            hubId: detail.hub,
                            stops: previewStops,
                            height: 220,
                          )
                        : DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: const BorderRadius.vertical(
                                top: AppRadii.md,
                              ),
                              gradient: const LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [Color(0xFF13243B), Color(0xFF21496F)],
                              ),
                            ),
                            child: Opacity(
                              opacity: 0.14,
                              child: CustomPaint(
                                painter: _RoutePreviewPainter(),
                              ),
                            ),
                          ),
                  ),
                  Positioned.fill(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: const BorderRadius.vertical(
                            top: AppRadii.md,
                          ),
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.black.withValues(alpha: 0.10),
                              Colors.black.withValues(alpha: 0.42),
                            ],
                            stops: const [0.28, 1],
                          ),
                        ),
                      ),
                    ),
                  ),
                  IgnorePointer(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Spacer(),
                          Text(
                            detail.displayCode,
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 12,
                            runSpacing: 8,
                            children: [
                              _HeroStat(
                                label: 'Date',
                                value: _formatBatchDate(detail.batchDate),
                              ),
                              _HeroStat(
                                label: 'Stops',
                                value: '${detail.stopCount}',
                              ),
                              _HeroStat(
                                label: 'Rider',
                                value: detail.assignedRiderName ?? 'Unassigned',
                              ),
                            ],
                          ),
                        ],
                      ),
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

class _BatchMetaCard extends StatelessWidget {
  const _BatchMetaCard({required this.detail});

  final BatchDetail detail;

  @override
  Widget build(BuildContext context) {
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
              InfoPill(
                label: detail.status,
                backgroundColor: detail.isRouteOptimized
                    ? AppColors.tealTint
                    : AppColors.surfaceAlt,
                foregroundColor: detail.isRouteOptimized
                    ? AppColors.teal
                    : AppColors.textPrimary,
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
            child: OutlinedButton(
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
            ElevatedButton(
              onPressed: isOptimizing ? null : onRunOptimization,
              child: isOptimizing
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Run VRP Optimization'),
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
  });

  final List<BatchStopDetail> stops;
  final ValueChanged<List<BatchStopDetail>> onReorder;
  final ValueChanged<BatchStopDetail> onRemove;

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
          padding:
              EdgeInsets.only(bottom: index == stops.length - 1 ? 0 : 10),
          child: _StopCard(
            stop: stop,
            index: index + 1,
            editable: true,
            showDragHandle: true,
            dragIndex: index,
            onRemove: () => onRemove(stop),
          ),
        );
      },
    );
  }
}

class _StopCard extends StatelessWidget {
  const _StopCard({
    required this.stop,
    required this.index,
    this.editable = false,
    this.showDragHandle = false,
    this.dragIndex,
    this.onRemove,
  });

  final BatchStopDetail stop;
  final int index;
  final bool editable;
  final bool showDragHandle;
  final int? dragIndex;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final isPickup = stop.type == 'pickup';
    final typeColor = isPickup ? AppColors.teal : AppColors.primary;
    final accent = stop.isCompleted
        ? AppColors.teal
        : _hasMorningConflict(stop)
        ? AppColors.amber
        : typeColor;
    final background = stop.isCompleted
        ? AppColors.tealTint
        : AppColors.surface;
    final destination = stop.dropoffAddress ?? stop.address;
    final source = stop.pickupAddress ?? stop.address;

    return Container(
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
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 4,
            height: editable ? 154 : 138,
            decoration: BoxDecoration(
              color: accent,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(16),
                bottomLeft: Radius.circular(16),
              ),
            ),
          ),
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
                      if (showDragHandle && dragIndex != null)
                        ReorderableDragStartListener(
                          index: dragIndex!,
                          child: const Icon(
                            Icons.drag_indicator_rounded,
                            color: AppColors.textTertiary,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _StopLine(icon: Icons.place_outlined, label: 'From: $source'),
                  const SizedBox(height: 8),
                  _StopLine(
                    icon: Icons.adjust_rounded,
                    label: 'To: $destination',
                  ),
                  const SizedBox(height: 8),
                  _StopLine(
                    icon: Icons.person_outline_rounded,
                    label: stop.recipientName ?? stop.contactName,
                  ),
                  if ((stop.timeWindowPreference ?? '').isNotEmpty) ...[
                    const SizedBox(height: 8),
                    _StopLine(
                      icon: Icons.schedule_outlined,
                      label: formatStatusLabel(stop.timeWindowPreference ?? ''),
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
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.amber,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                  if (editable && onRemove != null) ...[
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: onRemove,
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.primary,
                        ),
                        child: const Text('Remove from Batch'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StopLine extends StatelessWidget {
  const _StopLine({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: AppColors.textSecondary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(label, style: Theme.of(context).textTheme.bodyMedium),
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

                  return InkWell(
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
                                  style: Theme.of(context).textTheme.titleMedium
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
                                  style: Theme.of(context).textTheme.labelSmall
                                      ?.copyWith(color: AppColors.textTertiary),
                                ),
                              ],
                            ),
                          ),
                          _SelectionIndicator(selected: selected),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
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
              const EmptyStateCard(
                icon: Icons.inventory_2_outlined,
                title: 'No eligible orders',
                message: 'There are no unassigned stops for this date and hub.',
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
                    return InkWell(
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
                                    'From: ${stop.pickupAddress ?? stop.address}',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodyMedium,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'To: ${stop.dropoffAddress ?? stop.address}',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodyMedium,
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    stop.recipientName ?? stop.contactName,
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(
                                          color: AppColors.textSecondary,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                          ],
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
              ElevatedButton(
                onPressed: _selectedIds.isEmpty
                    ? null
                    : () => Navigator.of(context).pop(_selectedIds.toList()),
                child: const Text('Add to Batch'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AddOrdersSheetLoader extends StatelessWidget {
  const _AddOrdersSheetLoader({required this.batch, required this.stopsFuture});

  final BatchDetail batch;
  final Future<List<BatchStopDetail>> stopsFuture;

  @override
  Widget build(BuildContext context) {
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
            child: EmptyStateCard(
              icon: Icons.error_outline_rounded,
              title: 'Unable to load orders',
              message: '${snapshot.error}',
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

  @override
  Widget build(BuildContext context) {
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
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.amberTint,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'Remaining stops stay in ${widget.batch.displayCode}. Selected stops become a new batch.',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: AppColors.textPrimary),
              ),
            ),
            const SizedBox(height: 16),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: widget.batch.stops.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final stop = widget.batch.stops[index];
                  final selected = _selectedIds.contains(stop.id);
                  return InkWell(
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
                                  style: Theme.of(context).textTheme.labelMedium
                                      ?.copyWith(
                                        color: AppColors.textSecondary,
                                        fontWeight: FontWeight.w700,
                                      ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'To: ${stop.dropoffAddress ?? stop.address}',
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  stop.recipientName ?? stop.contactName,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: AppColors.textSecondary,
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.primaryTint,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${_selectedIds.length} of ${widget.batch.stops.length} stops selected to split',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 14),
            ElevatedButton(
              onPressed:
                  _selectedIds.isEmpty ||
                      _selectedIds.length == widget.batch.stops.length
                  ? null
                  : () => Navigator.of(context).pop(_selectedIds.toList()),
              child: const Text('Create New Batch'),
            ),
          ],
        ),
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
              '${widget.currentBatch.id} (${widget.currentBatch.stopCount} stops) • ${formatStatusLabel(widget.currentBatch.hub)}',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),
            if (widget.candidates.isEmpty)
              const EmptyStateCard(
                icon: Icons.merge_type_rounded,
                title: 'No merge targets',
                message:
                    'There are no other editable batches for this date and hub.',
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
                    return InkWell(
                      onTap: () => setState(() => _selectedBatchId = batch.id),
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
                                        ?.copyWith(fontWeight: FontWeight.w700),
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
                                    style: Theme.of(context).textTheme.bodySmall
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
                    );
                  },
                ),
              ),
            if (widget.candidates.isNotEmpty) ...[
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
              ElevatedButton(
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
            ],
          ],
        ),
      ),
    );
  }
}

class _MergeBatchSheetLoader extends StatelessWidget {
  const _MergeBatchSheetLoader({
    required this.currentBatch,
    required this.candidatesFuture,
  });

  final BatchDetail currentBatch;
  final Future<List<BatchSummary>> candidatesFuture;

  @override
  Widget build(BuildContext context) {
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
            child: EmptyStateCard(
              icon: Icons.error_outline_rounded,
              title: 'Unable to load merge targets',
              message: '${snapshot.error}',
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

class _HeroStat extends StatelessWidget {
  const _HeroStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.labelSmall?.copyWith(color: Colors.white70),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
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
