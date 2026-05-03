import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:intl/intl.dart';

import '../../config/design_tokens.dart';
import '../../config/maps_config.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../widgets/app_ui.dart';

enum _GenerateFlowStep { selectDate, processing, review, success }

class AdminGenerateBatchesFlowScreen extends ConsumerStatefulWidget {
  const AdminGenerateBatchesFlowScreen({super.key});

  @override
  ConsumerState<AdminGenerateBatchesFlowScreen> createState() =>
      _AdminGenerateBatchesFlowScreenState();
}

class _AdminGenerateBatchesFlowScreenState
    extends ConsumerState<AdminGenerateBatchesFlowScreen> {
  final ScrollController _reviewScrollController = ScrollController();
  DateTime _selectedDate = DateTime.now();
  _GenerateFlowStep _step = _GenerateFlowStep.selectDate;
  bool _isPreviewLoading = true;
  bool _isConfirming = false;
  bool _isDiscardingDrafts = false;
  bool _cancelAfterProcessing = false;
  bool _isHandlingExit = false;
  String? _previewError;
  BatchPreviewSummary? _previewSummary;
  CapacitySummary? _capacity;
  Timer? _processingTimer;
  int _processingIndex = 0;
  double _processingProgress = 0.18;
  List<BatchSummary> _reviewBatches = const [];
  Map<String, BatchDetail> _reviewBatchDetails = const {};
  Set<String> _loadingReviewBatchIds = <String>{};
  String? _selectedReviewBatchId;
  List<AdminRiderSummary> _riders = const [];
  Map<String, String?> _selectedRiderIds = <String, String?>{};
  Map<String, _SuggestedRider> _suggestedRiders = <String, _SuggestedRider>{};
  List<BatchStopDetail> _unassignedStops = const [];
  bool _showMapView = true;
  List<_SuccessAssignment> _successAssignments = const [];

  static const List<String> _processingMessages = [
    'Filtering scheduled stops by hub...',
    'Running DBSCAN clustering...',
    'Previewing route order...',
    'Finalizing...',
  ];

  int get _pendingStopCount => _previewSummary?.stopCount ?? 0;

  @override
  void initState() {
    super.initState();
    _loadPreview(forceRefresh: true);
  }

  @override
  void dispose() {
    _processingTimer?.cancel();
    _reviewScrollController.dispose();
    super.dispose();
  }

  Future<void> _loadPreview({bool forceRefresh = false}) async {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      if (!mounted) {
        return;
      }
      setState(() {
        _isPreviewLoading = false;
        _previewError = 'You need to sign in again.';
      });
      return;
    }

    setState(() {
      _isPreviewLoading = true;
      _previewError = null;
    });

    try {
      final repository = ref.read(backendRepositoryProvider);
      final results = await Future.wait([
        repository.batchPreviewSummary(
          token,
          _selectedDate,
          forceRefresh: forceRefresh,
        ),
        repository.capacity(token, _selectedDate, forceRefresh: forceRefresh),
      ]);
      final previewSummary = results[0] as BatchPreviewSummary;
      final capacity = results[1] as CapacitySummary;

      if (!mounted) {
        return;
      }
      setState(() {
        _previewSummary = previewSummary;
        _capacity = capacity;
        _isPreviewLoading = false;
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _previewError = error.toString().replaceFirst('Exception: ', '');
        _isPreviewLoading = false;
      });
    }
  }

  Future<void> _pickDate() async {
    final selected = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime.now().subtract(const Duration(days: 7)),
      lastDate: DateTime.now().add(const Duration(days: 30)),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme.copyWith(
                primary: AppColors.primary,
              ),
        ),
        child: child ?? const SizedBox.shrink(),
      ),
    );
    if (selected == null) {
      return;
    }

    setState(() => _selectedDate = selected);
    await _loadPreview(forceRefresh: true);
  }

  void _startProcessingTicker() {
    _processingTimer?.cancel();
    _processingIndex = 0;
    _processingProgress = 0.18;
    _processingTimer = Timer.periodic(const Duration(milliseconds: 900), (
      timer,
    ) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        if (_processingIndex < _processingMessages.length - 1) {
          _processingIndex += 1;
        }
        _processingProgress =
            (_processingProgress + 0.22).clamp(0.18, 0.92).toDouble();
      });
    });
  }

  Future<void> _startGeneration() async {
    if (_pendingStopCount <= 0 || _isPreviewLoading) {
      return;
    }

    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return;
    }

    setState(() {
      _step = _GenerateFlowStep.processing;
      _processingIndex = 0;
      _processingProgress = 0.18;
      _cancelAfterProcessing = false;
    });
    _startProcessingTicker();

    try {
      final repository = ref.read(backendRepositoryProvider);
      final result = await repository.generateBatches(token, date: _selectedDate);
      await _loadReviewData(forceRefresh: true);

      if (!mounted) {
        return;
      }

      _processingTimer?.cancel();
      if (_cancelAfterProcessing) {
        final discarded = await _discardDraftBatchesForSelectedDate();
        if (!mounted) {
          return;
        }
        if (discarded) {
          await _finishCloseNavigation();
          return;
        }
      }
      setState(() {
        _unassignedStops = result.unassignedStops;
        _processingProgress = 1;
        _step = _GenerateFlowStep.review;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _reviewScrollController.hasClients) {
          _reviewScrollController.jumpTo(0);
        }
      });
    } catch (error) {
      _processingTimer?.cancel();
      final discarded = await _discardDraftBatchesForSelectedDate(
        showErrors: false,
      );
      if (!mounted) {
        return;
      }
      final failureMessage = discarded
          ? error.toString().replaceFirst('Exception: ', '')
          : '${error.toString().replaceFirst('Exception: ', '')}\n\nDraft cleanup also failed. Re-open Generate Batches and try again before continuing.';
      final retry = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Batch generation failed'),
          content: Text(failureMessage),
          actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 22),
          actions: [
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Cancel'),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Try Again'),
              ),
            ),
          ],
        ),
      );

      if (!mounted) {
        return;
      }

      setState(() {
        _step = _GenerateFlowStep.selectDate;
        _cancelAfterProcessing = false;
      });
      await _loadPreview(forceRefresh: true);
      if (retry == true) {
        unawaited(_startGeneration());
      }
    }
  }

  Future<void> _loadReviewData({bool forceRefresh = false}) async {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return;
    }

    final repository = ref.read(backendRepositoryProvider);
    final results = await Future.wait([
      repository.batches(
        token,
        date: _dateKey(_selectedDate),
        forceRefresh: forceRefresh,
      ),
      repository.adminRiders(token, forceRefresh: forceRefresh),
    ]);

    final draftBatches = (results[0] as List<BatchSummary>)
        .where((batch) => !batch.isConfirmed)
        .toList()
      ..sort((left, right) => left.id.compareTo(right.id));
    final riders = (results[1] as List<AdminRiderSummary>)
      ..sort((left, right) => left.fullName.compareTo(right.fullName));

    final suggestions = <String, _SuggestedRider>{};
    final selectedRiders = <String, String?>{
      ..._selectedRiderIds,
    };
    final draftBatchIds = draftBatches.map((batch) => batch.id).toSet();

    for (final batch in draftBatches) {
      final suggested = _suggestRider(batch, riders);
      if (suggested != null) {
        suggestions[batch.id] = suggested;
      }
      selectedRiders[batch.id] =
          selectedRiders[batch.id] ??
          batch.assignedRiderId ??
          suggested?.rider.id;
    }

    final selectedBatchId =
        draftBatches.any((batch) => batch.id == _selectedReviewBatchId)
        ? _selectedReviewBatchId
        : (draftBatches.isEmpty ? null : draftBatches.first.id);
    final retainedDetails = <String, BatchDetail>{};
    if (!forceRefresh) {
      for (final entry in _reviewBatchDetails.entries) {
        if (draftBatchIds.contains(entry.key)) {
          retainedDetails[entry.key] = entry.value;
        }
      }
    }

    if (!mounted) {
      return;
    }
    setState(() {
      _reviewBatches = draftBatches;
      _reviewBatchDetails = retainedDetails;
      _loadingReviewBatchIds = _loadingReviewBatchIds
          .where((batchId) => draftBatchIds.contains(batchId))
          .toSet();
      _selectedReviewBatchId = selectedBatchId;
      _riders = riders;
      _suggestedRiders = suggestions;
      _selectedRiderIds = selectedRiders;
    });

    if (selectedBatchId != null) {
      unawaited(
        _primeReviewBatchDetails(
          draftBatches.map((batch) => batch.id).toList(),
          forceRefresh: forceRefresh,
        ),
      );
    }
  }

  BatchSummary? get _selectedReviewBatch {
    final selectedBatchId = _selectedReviewBatchId;
    if (selectedBatchId == null) {
      return null;
    }
    for (final batch in _reviewBatches) {
      if (batch.id == selectedBatchId) {
        return batch;
      }
    }
    return null;
  }

  BatchDetail? get _selectedReviewBatchDetail {
    final selectedBatchId = _selectedReviewBatchId;
    if (selectedBatchId == null) {
      return null;
    }
    return _reviewBatchDetails[selectedBatchId];
  }

  bool get _isSelectedReviewBatchLoading {
    final selectedBatchId = _selectedReviewBatchId;
    return selectedBatchId != null && _loadingReviewBatchIds.contains(selectedBatchId);
  }

  Future<void> _primeReviewBatchDetails(
    List<String> batchIds, {
    bool forceRefresh = false,
  }) async {
    if (batchIds.isEmpty) {
      return;
    }

    final selectedBatchId = _selectedReviewBatchId;
    if (selectedBatchId != null) {
      await _ensureReviewBatchDetail(
        selectedBatchId,
        forceRefresh: forceRefresh,
      );
    }

    final remainingBatchIds = batchIds.where((id) => id != selectedBatchId).toList();
    if (remainingBatchIds.isEmpty) {
      return;
    }

    await Future.wait(
      remainingBatchIds.map(
        (batchId) => _ensureReviewBatchDetail(
          batchId,
          forceRefresh: forceRefresh,
        ),
      ),
    );
  }

  Future<void> _ensureReviewBatchDetail(
    String batchId, {
    bool forceRefresh = false,
  }) async {
    if (!forceRefresh && _reviewBatchDetails.containsKey(batchId)) {
      return;
    }
    if (_loadingReviewBatchIds.contains(batchId)) {
      return;
    }

    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return;
    }

    if (mounted) {
      setState(() {
        _loadingReviewBatchIds = {..._loadingReviewBatchIds, batchId};
      });
    }

    try {
      final detail = await ref.read(backendRepositoryProvider).batchDetail(
        token,
        batchId,
        forceRefresh: forceRefresh,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _reviewBatchDetails = {
          ..._reviewBatchDetails,
          batchId: detail,
        };
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      if (_selectedReviewBatchId == batchId) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Could not load batch preview: ${error.toString().replaceFirst('Exception: ', '')}',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _loadingReviewBatchIds = _loadingReviewBatchIds
              .where((id) => id != batchId)
              .toSet();
        });
      }
    }
  }

  void _selectReviewBatch(BatchSummary batch) {
    setState(() {
      _selectedReviewBatchId = batch.id;
    });
    if (_showMapView && _reviewScrollController.hasClients) {
      unawaited(
        _reviewScrollController.animateTo(
          0,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
        ),
      );
    }
    unawaited(_ensureReviewBatchDetail(batch.id));
  }

  _SuggestedRider? _suggestRider(
    BatchSummary batch,
    List<AdminRiderSummary> riders,
  ) {
    if (riders.isEmpty) {
      return null;
    }

    final scored = riders
        .map((rider) => MapEntry(rider, _riderScore(batch, rider)))
        .toList()
      ..sort((left, right) => right.value.compareTo(left.value));

    final best = scored.first;
    if (best.value <= 0) {
      return null;
    }

    final matchPercentage = (best.value * 100).round().clamp(58, 98);
    return _SuggestedRider(rider: best.key, matchPercentage: matchPercentage);
  }

  double _riderScore(BatchSummary batch, AdminRiderSummary rider) {
    var score = rider.status == 'available'
        ? 0.68
        : rider.status == 'on_route'
        ? 0.42
        : 0.18;

    if (rider.isAvailable) {
      score += 0.06;
    }

    final zones = rider.coverageZone.map((zone) => zone.toLowerCase()).join(' ');
    final lat = batch.centroidLat;
    final lng = batch.centroidLng;

    if (lat != null && lng != null) {
      // Coordinate-based scoring matches rider zones to actual cluster geography
      score += _geoZoneBonus(zones, lat, lng);
    } else {
      // Fallback: hub-only scoring when centroid is unavailable
      if (batch.hub == 'makati') {
        if (zones.contains('makati')) {
          score += 0.18;
        } else if (zones.contains('south')) {
          score += 0.1;
        }
      } else {
        if (zones.contains('bulacan')) {
          score += 0.18;
        } else if (zones.contains('north') || zones.contains('quezon')) {
          score += 0.1;
        }
      }
    }

    score -= rider.currentBatchStopCount * 0.01;
    score -= rider.remainingStops * 0.006;
    return score;
  }

  double _geoZoneBonus(String zones, double lat, double lng) {
    // Very north / Bulacan (lat > 14.78)
    if (lat > 14.78) {
      if (zones.contains('bulacan') || zones.contains('pampanga')) { return 0.30; }
      if (zones.contains('north') || zones.contains('caloocan') || zones.contains('valenzuela')) { return 0.18; }
      return 0;
    }
    // Northern Metro Manila (14.68 < lat ≤ 14.78)
    if (lat > 14.68) {
      if (zones.contains('north') || zones.contains('caloocan') || zones.contains('valenzuela') ||
          zones.contains('malabon') || zones.contains('navotas') || zones.contains('quezon')) { return 0.28; }
      if (zones.contains('manila')) { return 0.10; }
      return 0;
    }
    // Central Metro Manila (14.57 < lat ≤ 14.68)
    if (lat > 14.57) {
      if (zones.contains('pasig') || zones.contains('mandaluyong') || zones.contains('san juan') ||
          zones.contains('marikina') || zones.contains('quezon')) { return 0.28; }
      if (zones.contains('north') || zones.contains('manila') || zones.contains('makati')) { return 0.12; }
      return 0;
    }
    // Southern Metro Manila (lat ≤ 14.57): Makati, BGC, Paranaque, Muntinlupa, Las Pinas
    if (zones.contains('paranaque') || zones.contains('muntinlupa') || zones.contains('las pinas') ||
        zones.contains('pasay') || zones.contains('pateros')) { return 0.30; }
    if (zones.contains('makati') || zones.contains('bgc') || zones.contains('taguig') ||
        zones.contains('bonifacio')) { return 0.24; }
    if (zones.contains('south') || zones.contains('manila')) { return 0.12; }
    return 0;
  }

  Future<void> _pickRiderForBatch(BatchSummary batch) async {
    if (_riders.isEmpty) {
      return;
    }

    final selected = await showModalBottomSheet<AdminRiderSummary>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _ReviewRiderPickerSheet(
        batch: batch,
        riders: _riders,
        initiallySelectedRiderId: _selectedRiderIds[batch.id],
      ),
    );
    if (selected == null || !mounted) {
      return;
    }

    setState(() {
      _selectedRiderIds[batch.id] = selected.id;
    });
  }

  Future<void> _openBatchEditor(BatchSummary batch) async {
    await context.push('/admin/batches/${batch.id}/edit');
    if (!mounted) {
      return;
    }
    await _loadReviewData(forceRefresh: true);
  }

  Future<void> _openManageUnassignedSheet() async {
    if (_unassignedStops.isEmpty || _reviewBatches.isEmpty) return;
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) return;

    final assignedIds = await showModalBottomSheet<Set<String>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _ManageUnassignedStopsSheet(
        unassignedStops: _unassignedStops,
        reviewBatches: _reviewBatches,
        accessToken: token,
      ),
    );

    if (!mounted) return;
    if (assignedIds != null && assignedIds.isNotEmpty) {
      setState(() {
        _unassignedStops = _unassignedStops
            .where((s) => !assignedIds.contains(s.id))
            .toList();
      });
      await _loadReviewData(forceRefresh: true);
    }
  }

  Future<void> _confirmAssignments() async {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty || !_allBatchesAssigned) {
      return;
    }

    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _ConfirmAssignmentsSheet(
        assignments: _reviewBatches.map((batch) {
          final rider = _selectedRider(batch.id);
          return _AssignmentPreview(
            batchId: batch.id,
            displayCode: batch.displayCode,
            riderName: rider?.fullName ?? 'Unassigned',
            stopCount: batch.stopCount,
          );
        }).toList(),
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }

    setState(() => _isConfirming = true);
    try {
      final repository = ref.read(backendRepositoryProvider);
      final successAssignments = <_SuccessAssignment>[];

      for (final batch in _reviewBatches) {
        final riderId = _selectedRiderIds[batch.id];
        if (riderId == null) {
          continue;
        }
        final rider = _selectedRider(batch.id);
        await repository.updateBatch(
          token,
          batch.id,
          assignedRiderId: riderId,
          isConfirmed: true,
        );
        await repository.optimizeBatchRoute(token, batch.id);
        successAssignments.add(
          _SuccessAssignment(
            batchId: batch.id,
            displayCode: batch.displayCode,
            riderName: rider?.fullName ?? 'Assigned',
            stopCount: batch.stopCount,
          ),
        );
      }

      if (!mounted) {
        return;
      }

      setState(() {
        _successAssignments = successAssignments;
        _step = _GenerateFlowStep.success;
      });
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
        setState(() => _isConfirming = false);
      }
    }
  }

  AdminRiderSummary? _selectedRider(String batchId) {
    final riderId = _selectedRiderIds[batchId];
    if (riderId == null) {
      return null;
    }

    for (final rider in _riders) {
      if (rider.id == riderId) {
        return rider;
      }
    }
    return null;
  }

  bool get _allBatchesAssigned {
    if (_reviewBatches.isEmpty) {
      return false;
    }
    for (final batch in _reviewBatches) {
      if ((_selectedRiderIds[batch.id] ?? '').isEmpty) {
        return false;
      }
    }
    return true;
  }

  Future<bool> _discardDraftBatchesForSelectedDate({
    bool showErrors = true,
  }) async {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return true;
    }

    if (mounted) {
      setState(() => _isDiscardingDrafts = true);
    }
    try {
      await ref.read(backendRepositoryProvider).discardDraftBatches(
        token,
        date: _selectedDate,
      );
      return true;
    } catch (error) {
      if (showErrors && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(error.toString().replaceFirst('Exception: ', '')),
          ),
        );
      }
      return false;
    } finally {
      if (mounted) {
        setState(() => _isDiscardingDrafts = false);
      }
    }
  }

  Future<void> _finishCloseNavigation() async {
    if (context.canPop()) {
      context.pop();
      return;
    }
    context.go('/admin/orders?tab=batches');
  }

  Future<void> _closeFlow() async {
    if (_isHandlingExit || _isConfirming || _isDiscardingDrafts) {
      return;
    }

    _isHandlingExit = true;
    var shouldReleaseExitLock = true;
    try {
      if (_step == _GenerateFlowStep.processing) {
        final discardAfterProcessing = await showAppConfirmationDialog(
          context: context,
          title: 'Stop after generation finishes?',
          message:
              'The server is still generating draft batches. We cannot interrupt that request mid-run, but we can discard the drafts as soon as it finishes so your pending bookings are restored.',
          confirmLabel: 'Discard When Ready',
          destructive: true,
        );
        if (discardAfterProcessing && mounted) {
          setState(() => _cancelAfterProcessing = true);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Finishing generation, then discarding the draft batches automatically.',
              ),
            ),
          );
        }
        return;
      }

      if (_step == _GenerateFlowStep.review && _reviewBatches.isNotEmpty) {
        final discard = await showAppConfirmationDialog(
          context: context,
          title: 'Discard draft batches?',
          message:
              'These generated batches are still unconfirmed. Leaving now will return their orders to pending bookings.',
          confirmLabel: 'Discard',
          destructive: true,
        );
        if (!discard || !mounted) {
          return;
        }

        final discarded = await _discardDraftBatchesForSelectedDate();
        if (!discarded || !mounted) {
          return;
        }
      }

      shouldReleaseExitLock = false;
      await _finishCloseNavigation();
    } finally {
      if (mounted && shouldReleaseExitLock) {
        _isHandlingExit = false;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          unawaited(_closeFlow());
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: switch (_step) {
            _GenerateFlowStep.selectDate => _buildSelectDateStep(),
            _GenerateFlowStep.processing => _buildProcessingStep(),
            _GenerateFlowStep.review => _buildReviewStep(),
            _GenerateFlowStep.success => _buildSuccessStep(),
          },
        ),
      ),
    );
  }

  Widget _buildSelectDateStep() {
    final capacity = _capacity;
    final isToday = _dateKey(_selectedDate) == _dateKey(DateTime.now());
    final status = capacity == null
        ? _CapacityStatus.unknown
        : capacity.remainingCapacity <= 0
        ? (capacity.usedCapacity > capacity.totalCapacity
              ? _CapacityStatus.overCapacity
              : _CapacityStatus.atCapacity)
        : _CapacityStatus.available;

    return Column(
      children: [
        CenteredTitleBar(
          title: 'Generate Batches',
          leading: IconButton(
            onPressed: _closeFlow,
            icon: const Icon(Icons.arrow_back_rounded, size: 20),
          ),
        ),
        Expanded(
          child: ListView(
            key: const PageStorageKey<String>('generate-batches-select-date'),
            padding: const EdgeInsets.fromLTRB(16, 28, 16, 24),
            children: [
              Text(
                'Select a date to group pickup and delivery stops',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 22),
              OutlinedButton(
                onPressed: _pickDate,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 18,
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.calendar_today_rounded),
                    const SizedBox(width: 12),
                    Text(
                      DateFormat('MMMM d, yyyy').format(_selectedDate),
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              if (_isPreviewLoading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 32),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_previewError != null)
                EmptyStateCard(
                  icon: Icons.error_outline_rounded,
                  title: 'Unable to load date summary',
                  message: _previewError!,
                )
              else
                _GeneratePreviewCard(
                  previewSummary: _previewSummary!,
                  totalCapacity: capacity?.totalCapacity ?? 0,
                  status: status,
                ),
              if (isToday) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.amberTint,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.info_outline_rounded,
                        color: AppColors.amber,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'This will batch all unassigned pickup and delivery stops scheduled for this date.',
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Column(
            children: [
              ElevatedButton(
                onPressed:
                    _pendingStopCount > 0 && !_isPreviewLoading ? _startGeneration : null,
                child: const Text('Continue'),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: _closeFlow,
                child: const Text('Cancel'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildProcessingStep() {
    final stepNumber = _processingIndex.clamp(0, 2) + 1;
    final percent = (_processingProgress * 100).round();

    return Column(
      children: [
        const SizedBox(height: 84),
        Text(
          'Generating Batches...',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Clustering pickup and delivery stops...',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 28),
        SizedBox(
          width: 72,
          height: 72,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.borderStrong, width: 5),
                ),
              ),
              const SizedBox(
                width: 72,
                height: 72,
                child: CircularProgressIndicator(
                  strokeWidth: 5,
                  valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
                  backgroundColor: Colors.transparent,
                ),
              ),
              Container(
                width: 14,
                height: 14,
                decoration: const BoxDecoration(
                  color: AppColors.primary,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        Text(
          'This may take a moment',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: AppColors.textTertiary,
          ),
        ),
        const SizedBox(height: 28),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Processing $_pendingStopCount stops...',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Step $stepNumber of 3: ${_processingMessages[_processingIndex.clamp(0, 2)]}',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 14),
                LinearProgressIndicator(
                  value: _processingProgress,
                  minHeight: 7,
                  borderRadius: BorderRadius.circular(999),
                  valueColor: const AlwaysStoppedAnimation<Color>(
                    AppColors.primary,
                  ),
                  backgroundColor: AppColors.borderStrong,
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: Text(
                    '$percent%',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        if (_cancelAfterProcessing)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
            child: SurfaceCard(
              tint: AppColors.amberTint,
              borderColor: AppColors.amber.withValues(alpha: 0.32),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    color: AppColors.amber,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Cancellation queued. We are waiting for the current generation request to finish so the draft batches can be discarded safely.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: _processingMessages.map((message) {
              final index = _processingMessages.indexOf(message);
              final isComplete = index < _processingIndex;
              final isActive = index == _processingIndex;
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: isComplete || isActive
                            ? (isActive ? AppColors.primary : AppColors.teal)
                            : AppColors.borderStrong,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      message,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: isComplete || isActive
                            ? AppColors.textPrimary
                            : AppColors.textTertiary,
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildReviewStep() {
    final groupedCount = _reviewBatches.fold<int>(
      0,
      (sum, batch) => sum + (batch.orderCount > 0 ? batch.orderCount : batch.stopCount),
    );

    return Column(
      children: [
        CenteredTitleBar(
          title: 'Review Batches',
          leading: IconButton(
            onPressed: _closeFlow,
            icon: const Icon(Icons.arrow_back_rounded, size: 20),
          ),
        ),
        Expanded(
          child: ListView(
            key: const PageStorageKey<String>('generate-batches-review'),
            controller: _reviewScrollController,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              Text(
                'Generated ${_reviewBatches.length} batches • $groupedCount orders grouped',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 14),
              _MapListToggle(
                showMapView: _showMapView,
                onChanged: (value) {
                  setState(() => _showMapView = value);
                },
              ),
              const SizedBox(height: 12),
              if (_showMapView)
                _ReviewMapPreview(
                  batch: _selectedReviewBatch,
                  detail: _selectedReviewBatchDetail,
                  isLoading: _isSelectedReviewBatchLoading,
                ),
              if (_unassignedStops.isNotEmpty) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
                  decoration: BoxDecoration(
                    color: AppColors.amberTint,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.warning_amber_rounded,
                        color: AppColors.amber,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '${_unassignedStops.length} stop${_unassignedStops.length == 1 ? '' : 's'} still need manual attention.',
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: _reviewBatches.isNotEmpty
                            ? () => unawaited(_openManageUnassignedSheet())
                            : null,
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text('Manage'),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 18),
              if (_reviewBatches.isEmpty)
                const EmptyStateCard(
                  icon: Icons.grid_view_rounded,
                  title: 'No draft batches to review',
                  message:
                      'The generated set is empty, or all draft batches were already cleared.',
                )
              else
                ..._reviewBatches.map(
                  (batch) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _ReviewBatchCard(
                      batch: batch,
                      batchIndex: _reviewBatches.indexOf(batch),
                      isSelected: batch.id == _selectedReviewBatchId,
                      selectedRider: _selectedRider(batch.id),
                      suggestedRider: _suggestedRiders[batch.id],
                      onSelect: () => _selectReviewBatch(batch),
                      onPickRider: () => _pickRiderForBatch(batch),
                      onEdit: () => _openBatchEditor(batch),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: ElevatedButton(
            onPressed: _allBatchesAssigned && !_isConfirming && !_isDiscardingDrafts
                ? _confirmAssignments
                : null,
            child: _isConfirming || _isDiscardingDrafts
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Confirm & Assign'),
          ),
        ),
      ],
    );
  }

  Widget _buildSuccessStep() {
    return Column(
      children: [
        const SizedBox(height: 72),
        Container(
          width: 94,
          height: 94,
          decoration: const BoxDecoration(
            color: AppColors.tealTint,
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.check_rounded,
            size: 48,
            color: AppColors.teal,
          ),
        ),
        const SizedBox(height: 24),
        Text(
          '${_successAssignments.length} batches created successfully!',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Riders have been notified',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 28),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: _successAssignments.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final assignment = _successAssignments[index];
              return SurfaceCard(
                child: Row(
                  children: [
                    const Icon(Icons.check_rounded, color: AppColors.teal),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        assignment.displayCode,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Text(
                      '${assignment.stopCount} stops',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    InfoPill(
                      label: assignment.riderName,
                      backgroundColor: AppColors.surfaceAlt,
                      foregroundColor: AppColors.textPrimary,
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Column(
            children: [
              ElevatedButton(
                onPressed: () => context.go('/admin/orders?tab=batches'),
                child: const Text('View Batches'),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => context.go('/admin'),
                child: const Text('Back to Dashboard'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _GeneratePreviewCard extends StatelessWidget {
  const _GeneratePreviewCard({
    required this.previewSummary,
    required this.totalCapacity,
    required this.status,
  });

  final BatchPreviewSummary previewSummary;
  final int totalCapacity;
  final _CapacityStatus status;

  @override
  Widget build(BuildContext context) {
    final colors = switch (status) {
      _CapacityStatus.available => (AppColors.tealTint, AppColors.teal),
      _CapacityStatus.atCapacity => (AppColors.amberTint, AppColors.amber),
      _CapacityStatus.overCapacity => (AppColors.primaryTint, AppColors.primary),
      _CapacityStatus.unknown => (AppColors.surfaceAlt, AppColors.textSecondary),
    };
    final statusLabel = switch (status) {
      _CapacityStatus.available => 'Available',
      _CapacityStatus.atCapacity => 'At capacity',
      _CapacityStatus.overCapacity => 'Over capacity!',
      _CapacityStatus.unknown => 'Unavailable',
    };

    return SurfaceCard(
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Schedulable Stops',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${previewSummary.pickupCount} pickups • ${previewSummary.deliveryCount} deliveries',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '${previewSummary.stopCount}',
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1),
          const SizedBox(height: 12),
          Row(
            children: [
              Text(
                'Daily Capacity',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const Spacer(),
              Text(
                '$totalCapacity orders / day',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1),
          const SizedBox(height: 12),
          Row(
            children: [
              Text(
                'Status',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const Spacer(),
              InfoPill(
                label: statusLabel,
                backgroundColor: colors.$1,
                foregroundColor: colors.$2,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MapListToggle extends StatelessWidget {
  const _MapListToggle({
    required this.showMapView,
    required this.onChanged,
  });

  final bool showMapView;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Expanded(
            child: _ToggleOption(
              label: 'Map View',
              selected: showMapView,
              onTap: () => onChanged(true),
            ),
          ),
          Expanded(
            child: _ToggleOption(
              label: 'List View',
              selected: !showMapView,
              onTap: () => onChanged(false),
            ),
          ),
        ],
      ),
    );
  }
}

class _ToggleOption extends StatelessWidget {
  const _ToggleOption({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: selected ? AppColors.surface : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          boxShadow: selected
              ? const [
                  BoxShadow(
                    color: AppColors.shadow,
                    blurRadius: 10,
                    offset: Offset(0, 3),
                  ),
                ]
              : const [],
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: selected ? AppColors.textPrimary : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _ReviewMapPreview extends StatelessWidget {
  const _ReviewMapPreview({
    required this.batch,
    required this.detail,
    required this.isLoading,
  });

  final BatchSummary? batch;
  final BatchDetail? detail;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    return _buildSelectedPreview(context); /*
      height: 230,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF16263B), Color(0xFF29547E)],
        ),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: Opacity(
              opacity: 0.16,
              child: CustomPaint(painter: _ReviewMapPainter()),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.map_outlined, color: Colors.white),
                    const SizedBox(width: 8),
                    Text(
                      'Batch distribution preview',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: batches.asMap().entries.map((entry) {
                    final batch = entry.value;
                    final accent = _batchAccent(entry.key);
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: accent.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircleAvatar(
                            radius: 12,
                            backgroundColor: accent,
                            child: Text(
                              '${entry.key + 1}',
                              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${batch.stopCount} orders • ${formatStatusLabel(batch.hub)}',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ],
      ),
    ); */
  }

  Widget _buildSelectedPreview(BuildContext context) {
    final batch = this.batch;
    final detail = this.detail;
    if (batch == null) {
      return const EmptyStateCard(
        icon: Icons.map_outlined,
        title: 'Select a batch',
        message: 'Tap a generated batch below to preview its stops on the map.',
      );
    }

    final totalStops = detail?.stops.length ?? batch.stopCount;
    final pickupCount =
        detail?.stops.where((stop) => stop.type == 'pickup').length ??
        batch.pickupCount;
    final deliveryCount =
        detail?.stops.where((stop) => stop.type == 'delivery').length ??
        batch.deliveryCount;

    return SurfaceCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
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
                            'Batch stop preview',
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            batch.displayCode,
                            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    InfoPill(
                      label: formatStatusLabel(batch.hub),
                      backgroundColor: AppColors.primaryTint,
                      foregroundColor: AppColors.primary,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _StopTypeCountPill(
                      label: '$totalStops ${_pluralize(totalStops, 'stop')}',
                      backgroundColor: AppColors.surfaceAlt,
                      foregroundColor: AppColors.textPrimary,
                    ),
                    if (pickupCount > 0)
                      _StopTypeCountPill(
                        label:
                            '$pickupCount ${_pluralize(pickupCount, 'pickup')}',
                        backgroundColor: AppColors.tealTint,
                        foregroundColor: AppColors.teal,
                      ),
                    if (deliveryCount > 0)
                      _StopTypeCountPill(
                        label:
                            '$deliveryCount ${_pluralize(deliveryCount, 'delivery')}',
                        backgroundColor: AppColors.primaryTint,
                        foregroundColor: AppColors.primary,
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'Tap a batch card below to update this route preview. Pickup stops are green and delivery stops are red.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Builder(
              builder: (context) {
                if (isLoading && detail == null) {
                  return const SizedBox(
                    height: 230,
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (detail == null) {
                  return const _ReviewMapFallback(
                    title: 'Preview unavailable',
                    message:
                        'We could not load this batch preview yet. Tap the batch again if needed.',
                  );
                }
                if (detail.stops.isEmpty) {
                  return const _ReviewMapFallback(
                    title: 'No stops available',
                    message:
                        'This draft batch has no stops to preview on the map yet.',
                  );
                }
                if (!MapsConfig.isConfigured) {
                  return _ReviewMapFallback(
                    title: 'Google Maps preview unavailable',
                    message:
                        'A map key is not configured in this environment, but the stop sequence is already ready.',
                    stops: detail.stops,
                  );
                }
                return _ReviewBatchGoogleMap(detail: detail);
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ReviewBatchCard extends StatelessWidget {
  const _ReviewBatchCard({
    required this.batch,
    required this.batchIndex,
    required this.isSelected,
    required this.selectedRider,
    required this.suggestedRider,
    required this.onSelect,
    required this.onPickRider,
    required this.onEdit,
  });

  final BatchSummary batch;
  final int batchIndex;
  final bool isSelected;
  final AdminRiderSummary? selectedRider;
  final _SuggestedRider? suggestedRider;
  final VoidCallback onSelect;
  final VoidCallback onPickRider;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    return _buildSelectableCard(context); /*
    final accent = batch.status.toLowerCase() == 'assigned'
        ? AppColors.amber
        : AppColors.primary;

    return SurfaceCard(
      padding: EdgeInsets.zero,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 4,
            height: 150,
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
              padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          batch.displayCode,
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      InfoPill(
                        label: formatStatusLabel(batch.hub),
                        backgroundColor: AppColors.primaryTint,
                        foregroundColor: AppColors.primary,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  RichText(
                    text: TextSpan(
                      children: [
                        TextSpan(
                          text: '${batch.stopCount}',
                          style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                            color: accent,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        TextSpan(
                          text: ' deliveries',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    suggestedRider == null
                        ? 'Suggested rider unavailable'
                        : 'Suggested: ${suggestedRider!.rider.fullName} (${suggestedRider!.matchPercentage}%)',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppColors.teal,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 48),
                          ),
                          onPressed: onPickRider,
                          child: Text(
                            selectedRider == null
                                ? 'Assign Rider'
                                : selectedRider!.fullName,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 48),
                        ),
                        onPressed: onEdit,
                        child: const Text('View and Edit'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ); */
  }

  Widget _buildSelectableCard(BuildContext context) {
    final accent = _batchAccent(batchIndex);

    return SurfaceCard(
      padding: EdgeInsets.zero,
      tint: isSelected ? accent.withValues(alpha: 0.08) : null,
      borderColor: isSelected ? accent.withValues(alpha: 0.45) : null,
      child: InkWell(
        onTap: onSelect,
        borderRadius: BorderRadius.circular(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 4,
              height: 186,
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
                padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            batch.displayCode,
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (isSelected)
                          Icon(
                            Icons.check_circle_rounded,
                            color: accent,
                            size: 20,
                          ),
                        const SizedBox(width: 8),
                        InfoPill(
                          label: formatStatusLabel(batch.hub),
                          backgroundColor: AppColors.primaryTint,
                          foregroundColor: AppColors.primary,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    RichText(
                      text: TextSpan(
                        children: [
                          TextSpan(
                            text: '${batch.stopCount}',
                            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                              color: accent,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          TextSpan(
                            text: ' ${_pluralize(batch.stopCount, 'stop')}',
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (batch.pickupCount > 0)
                          _StopTypeCountPill(
                            label:
                                '${batch.pickupCount} ${_pluralize(batch.pickupCount, 'pickup')}',
                            backgroundColor: AppColors.tealTint,
                            foregroundColor: AppColors.teal,
                          ),
                        if (batch.deliveryCount > 0)
                          _StopTypeCountPill(
                            label:
                                '${batch.deliveryCount} ${_pluralize(batch.deliveryCount, 'delivery')}',
                            backgroundColor: AppColors.primaryTint,
                            foregroundColor: AppColors.primary,
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      suggestedRider == null
                          ? 'Suggested rider unavailable'
                          : 'Suggested: ${suggestedRider!.rider.fullName} (${suggestedRider!.matchPercentage}%)',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: AppColors.teal,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 48),
                            ),
                            onPressed: onPickRider,
                            child: Text(
                              selectedRider == null
                                  ? 'Assign Rider'
                                  : selectedRider!.fullName,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        SizedBox(
                          width: 132,
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 48),
                            ),
                            onPressed: onEdit,
                            child: const Text('View and Edit'),
                          ),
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
    );
  }
}

class _StopTypeCountPill extends StatelessWidget {
  const _StopTypeCountPill({
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
  });

  final String label;
  final Color backgroundColor;
  final Color foregroundColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: foregroundColor,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _ReviewBatchGoogleMap extends StatefulWidget {
  const _ReviewBatchGoogleMap({required this.detail});

  final BatchDetail detail;

  @override
  State<_ReviewBatchGoogleMap> createState() => _ReviewBatchGoogleMapState();
}

class _ReviewBatchGoogleMapState extends State<_ReviewBatchGoogleMap> {
  GoogleMapController? _controller;
  Set<Marker> _markers = const {};
  Set<Polyline> _polylines = const {};
  bool _isPreparingMarkers = true;
  String? _loadedSignature;

  @override
  void initState() {
    super.initState();
    unawaited(_refreshMapArtifacts());
  }

  @override
  void didUpdateWidget(covariant _ReviewBatchGoogleMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_detailSignature(widget.detail) != _loadedSignature) {
      unawaited(_refreshMapArtifacts());
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => _fitCamera());
    }
  }

  Future<void> _refreshMapArtifacts() async {
    final signature = _detailSignature(widget.detail);
    if (mounted) {
      setState(() => _isPreparingMarkers = true);
    }

    final orderedStops = _orderedStops(widget.detail.stops);
    final markers = await Future.wait(
      orderedStops.asMap().entries.map((entry) async {
        final stop = entry.value;
        final sequence = entry.key + 1;
        final markerIcon = await _NumberedMarkerFactory.descriptorFor(
          sequence: sequence,
          isPickup: stop.type == 'pickup',
        );
        return Marker(
          markerId: MarkerId(stop.id),
          position: LatLng(stop.latitude, stop.longitude),
          icon: markerIcon,
          anchor: const Offset(0.5, 0.92),
          infoWindow: InfoWindow(
            title:
                '$sequence. ${stop.type == 'pickup' ? 'Pickup' : 'Delivery'}',
            snippet: stop.referenceCode ?? stop.address,
          ),
        );
      }),
    );

    final polylinePoints = orderedStops
        .map((stop) => LatLng(stop.latitude, stop.longitude))
        .toList(growable: false);
    final polylines = polylinePoints.length < 2
        ? const <Polyline>{}
        : {
            Polyline(
              polylineId: PolylineId('review-route-${widget.detail.id}'),
              points: polylinePoints,
              color: AppColors.primary,
              width: 4,
              startCap: Cap.roundCap,
              endCap: Cap.roundCap,
            ),
          };

    if (!mounted) {
      return;
    }

    setState(() {
      _loadedSignature = signature;
      _markers = markers.toSet();
      _polylines = polylines;
      _isPreparingMarkers = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _fitCamera());
  }

  Future<void> _fitCamera() async {
    final controller = _controller;
    final orderedStops = _orderedStops(widget.detail.stops);
    if (controller == null || orderedStops.isEmpty) {
      return;
    }

    final latitudes = orderedStops.map((stop) => stop.latitude).toList();
    final longitudes = orderedStops.map((stop) => stop.longitude).toList();
    final minLat = latitudes.reduce((left, right) => left < right ? left : right);
    final maxLat = latitudes.reduce((left, right) => left > right ? left : right);
    final minLng =
        longitudes.reduce((left, right) => left < right ? left : right);
    final maxLng =
        longitudes.reduce((left, right) => left > right ? left : right);

    try {
      if (orderedStops.length == 1 ||
          ((maxLat - minLat).abs() < 0.0008 &&
              (maxLng - minLng).abs() < 0.0008)) {
        final stop = orderedStops.first;
        await controller.animateCamera(
          CameraUpdate.newLatLngZoom(
            LatLng(stop.latitude, stop.longitude),
            13.4,
          ),
        );
        return;
      }

      await controller.animateCamera(
        CameraUpdate.newLatLngBounds(
          LatLngBounds(
            southwest: LatLng(minLat, minLng),
            northeast: LatLng(maxLat, maxLng),
          ),
          46,
        ),
      );
    } catch (_) {
      // Ignore camera-fit races while the preview map is still attaching.
    }
  }

  @override
  Widget build(BuildContext context) {
    final orderedStops = _orderedStops(widget.detail.stops);
    final initialTarget = orderedStops.isEmpty
        ? MapsConfig.metroManilaCenter
        : LatLng(orderedStops.first.latitude, orderedStops.first.longitude);

    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: SizedBox(
        height: 230,
        child: Stack(
          children: [
            GoogleMap(
              initialCameraPosition: CameraPosition(target: initialTarget, zoom: 11.8),
              style: _reviewMapStyle,
              markers: _markers,
              polylines: _polylines,
              myLocationButtonEnabled: false,
              mapToolbarEnabled: false,
              zoomControlsEnabled: false,
              compassEnabled: false,
              liteModeEnabled: true,
              scrollGesturesEnabled: false,
              rotateGesturesEnabled: false,
              tiltGesturesEnabled: false,
              zoomGesturesEnabled: false,
              onMapCreated: (controller) {
                _controller = controller;
                unawaited(_fitCamera());
              },
            ),
            Positioned(
              left: 12,
              right: 12,
              bottom: 12,
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: const [
                  _MapLegendPill(
                    color: AppColors.teal,
                    label: 'Pickup',
                  ),
                  _MapLegendPill(
                    color: AppColors.primary,
                    label: 'Delivery',
                  ),
                ],
              ),
            ),
            if (_isPreparingMarkers)
              const Positioned.fill(
                child: ColoredBox(
                  color: Color(0x33000000),
                  child: Center(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                      child: Padding(
                        padding: EdgeInsets.all(10),
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2.4),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MapLegendPill extends StatelessWidget {
  const _MapLegendPill({
    required this.color,
    required this.label,
  });

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.92),
        borderRadius: BorderRadius.circular(999),
        boxShadow: const [
          BoxShadow(
            color: AppColors.shadow,
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReviewMapFallback extends StatelessWidget {
  const _ReviewMapFallback({
    required this.title,
    required this.message,
    this.stops = const [],
  });

  final String title;
  final String message;
  final List<BatchStopDetail> stops;

  @override
  Widget build(BuildContext context) {
    final orderedStops = _orderedStops(stops);

    return Container(
      height: 230,
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1B2A43), Color(0xFF2F4E72)],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.map_outlined, color: Colors.white),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              message,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: Colors.white70, height: 1.35),
            ),
            const Spacer(),
            if (orderedStops.isNotEmpty)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: orderedStops.take(5).toList().asMap().entries.map((entry) {
                  final stop = entry.value;
                  final isPickup = stop.type == 'pickup';
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: (isPickup ? AppColors.teal : AppColors.primary)
                            .withValues(alpha: 0.75),
                      ),
                    ),
                    child: Text(
                      '${entry.key + 1}. ${isPickup ? 'Pickup' : 'Delivery'}',
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  );
                }).toList(),
              ),
          ],
        ),
      ),
    );
  }
}

class _NumberedMarkerFactory {
  const _NumberedMarkerFactory._();

  static final Map<String, Future<BitmapDescriptor>> _cache =
      <String, Future<BitmapDescriptor>>{};

  static Future<BitmapDescriptor> descriptorFor({
    required int sequence,
    required bool isPickup,
  }) {
    final cacheKey = '${isPickup ? 'pickup' : 'delivery'}:$sequence';
    return _cache.putIfAbsent(
      cacheKey,
      () => _createDescriptor(sequence: sequence, isPickup: isPickup),
    );
  }

  static Future<BitmapDescriptor> _createDescriptor({
    required int sequence,
    required bool isPickup,
  }) async {
    try {
      const width = 88.0;
      const height = 112.0;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      final fillColor = isPickup ? AppColors.teal : AppColors.primary;
      final shadowPaint = Paint()
        ..color = Colors.black.withValues(alpha: 0.22)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
      final circleCenter = const Offset(width / 2, 32);
      const circleRadius = 24.0;

      canvas.drawCircle(circleCenter.translate(0, 3), circleRadius, shadowPaint);

      final fillPaint = Paint()..color = fillColor;
      canvas.drawCircle(circleCenter, circleRadius, fillPaint);

      final tailPath = Path()
        ..moveTo(width / 2 - 12, 48)
        ..quadraticBezierTo(width / 2, 92, width / 2 + 12, 48)
        ..close();
      canvas.drawPath(tailPath, fillPaint);

      final borderPaint = Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3;
      canvas.drawCircle(circleCenter, circleRadius, borderPaint);
      canvas.drawPath(tailPath, borderPaint);

      final textPainter = TextPainter(
        text: TextSpan(
          text: '$sequence',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 24,
            fontWeight: FontWeight.w800,
          ),
        ),
        textDirection: ui.TextDirection.ltr,
      )..layout();

      textPainter.paint(
        canvas,
        Offset(
          circleCenter.dx - textPainter.width / 2,
          circleCenter.dy - textPainter.height / 2,
        ),
      );

      final picture = recorder.endRecording();
      final image = await picture.toImage(width.toInt(), height.toInt());
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) {
        return BitmapDescriptor.defaultMarkerWithHue(
          isPickup ? BitmapDescriptor.hueGreen : BitmapDescriptor.hueRed,
        );
      }

      return BitmapDescriptor.bytes(
        bytes.buffer.asUint8List(),
        width: 44,
        height: 56,
      );
    } catch (_) {
      return BitmapDescriptor.defaultMarkerWithHue(
        isPickup ? BitmapDescriptor.hueGreen : BitmapDescriptor.hueRed,
      );
    }
  }
}

class _ReviewRiderPickerSheet extends StatefulWidget {
  const _ReviewRiderPickerSheet({
    required this.batch,
    required this.riders,
    required this.initiallySelectedRiderId,
  });

  final BatchSummary batch;
  final List<AdminRiderSummary> riders;
  final String? initiallySelectedRiderId;

  @override
  State<_ReviewRiderPickerSheet> createState() =>
      _ReviewRiderPickerSheetState();
}

class _ReviewRiderPickerSheetState extends State<_ReviewRiderPickerSheet> {
  String? _selectedRiderId;

  @override
  void initState() {
    super.initState();
    _selectedRiderId = widget.initiallySelectedRiderId;
  }

  @override
  Widget build(BuildContext context) {
    final riders = [...widget.riders]
      ..sort((left, right) {
        final leftRank = left.status == 'available' ? 0 : 1;
        final rightRank = right.status == 'available' ? 0 : 1;
        if (leftRank != rightRank) {
          return leftRank - rightRank;
        }
        return left.fullName.compareTo(right.fullName);
      });

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Assign Rider',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            Text(
              'Choose a rider for ${widget.batch.displayCode}.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: riders.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final rider = riders[index];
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
                        color: selected ? AppColors.primaryTint : AppColors.surface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: selected ? AppColors.primary : AppColors.border,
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
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.copyWith(color: AppColors.textSecondary),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  rider.currentBatchId == null
                                      ? 'No active batch'
                                      : rider.currentBatchId!,
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelSmall
                                      ?.copyWith(color: AppColors.textTertiary),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            selected
                                ? Icons.radio_button_checked_rounded
                                : Icons.radio_button_off_rounded,
                            color: selected
                                ? AppColors.primary
                                : AppColors.textTertiary,
                          ),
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
                      final rider = riders.firstWhere(
                        (item) => item.id == _selectedRiderId,
                      );
                      Navigator.of(context).pop(rider);
                    },
              child: const Text('Use Rider'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ConfirmAssignmentsSheet extends StatelessWidget {
  const _ConfirmAssignmentsSheet({required this.assignments});

  final List<_AssignmentPreview> assignments;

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
              'Confirm Batch Assignment',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 6),
            Text(
              'Riders will be notified immediately after confirmation.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: assignments.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final assignment = assignments[index];
                  return SurfaceCard(
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                assignment.displayCode,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                assignment.riderName,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(color: AppColors.textSecondary),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '${assignment.stopCount} stops',
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(context).pop(true),
                    child: const Text('Confirm'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SuggestedRider {
  const _SuggestedRider({
    required this.rider,
    required this.matchPercentage,
  });

  final AdminRiderSummary rider;
  final int matchPercentage;
}

class _AssignmentPreview {
  const _AssignmentPreview({
    required this.batchId,
    required this.displayCode,
    required this.riderName,
    required this.stopCount,
  });

  final String batchId;
  final String displayCode;
  final String riderName;
  final int stopCount;
}

class _SuccessAssignment {
  const _SuccessAssignment({
    required this.batchId,
    required this.displayCode,
    required this.riderName,
    required this.stopCount,
  });

  final String batchId;
  final String displayCode;
  final String riderName;
  final int stopCount;
}

enum _CapacityStatus { available, atCapacity, overCapacity, unknown }

List<BatchStopDetail> _orderedStops(List<BatchStopDetail> stops) {
  final ordered = [...stops];
  ordered.sort((left, right) {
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
  return ordered;
}

String _detailSignature(BatchDetail detail) {
  return _orderedStops(detail.stops)
      .map(
        (stop) =>
            '${stop.id}:${stop.type}:${stop.routeSequenceIndex ?? -1}:${stop.latitude.toStringAsFixed(5)}:${stop.longitude.toStringAsFixed(5)}',
      )
      .join('|');
}

String _pluralize(int count, String singular) {
  return count == 1 ? singular : '${singular}s';
}

const String _reviewMapStyle = '''
[
  {
    "elementType": "geometry",
    "stylers": [{"color": "#1d2c4d"}]
  },
  {
    "elementType": "labels.text.fill",
    "stylers": [{"color": "#8ec3b9"}]
  },
  {
    "elementType": "labels.text.stroke",
    "stylers": [{"color": "#1a3646"}]
  },
  {
    "featureType": "administrative.country",
    "elementType": "geometry.stroke",
    "stylers": [{"color": "#4b6878"}]
  },
  {
    "featureType": "administrative.land_parcel",
    "elementType": "labels.text.fill",
    "stylers": [{"color": "#64779e"}]
  },
  {
    "featureType": "administrative.province",
    "elementType": "geometry.stroke",
    "stylers": [{"color": "#4b6878"}]
  },
  {
    "featureType": "landscape.man_made",
    "elementType": "geometry.stroke",
    "stylers": [{"color": "#334e87"}]
  },
  {
    "featureType": "landscape.natural",
    "elementType": "geometry",
    "stylers": [{"color": "#023e58"}]
  },
  {
    "featureType": "poi",
    "elementType": "geometry",
    "stylers": [{"color": "#283d6a"}]
  },
  {
    "featureType": "poi",
    "elementType": "labels.text.fill",
    "stylers": [{"color": "#6f9ba5"}]
  },
  {
    "featureType": "poi",
    "elementType": "labels.text.stroke",
    "stylers": [{"color": "#1d2c4d"}]
  },
  {
    "featureType": "poi.park",
    "elementType": "geometry.fill",
    "stylers": [{"color": "#023e58"}]
  },
  {
    "featureType": "poi.park",
    "elementType": "labels.text.fill",
    "stylers": [{"color": "#3C7680"}]
  },
  {
    "featureType": "road",
    "elementType": "geometry",
    "stylers": [{"color": "#304a7d"}]
  },
  {
    "featureType": "road",
    "elementType": "labels.text.fill",
    "stylers": [{"color": "#98a5be"}]
  },
  {
    "featureType": "road",
    "elementType": "labels.text.stroke",
    "stylers": [{"color": "#1d2c4d"}]
  },
  {
    "featureType": "road.highway",
    "elementType": "geometry",
    "stylers": [{"color": "#2c6675"}]
  },
  {
    "featureType": "road.highway",
    "elementType": "geometry.stroke",
    "stylers": [{"color": "#255763"}]
  },
  {
    "featureType": "road.highway",
    "elementType": "labels.text.fill",
    "stylers": [{"color": "#b0d5ce"}]
  },
  {
    "featureType": "road.highway",
    "elementType": "labels.text.stroke",
    "stylers": [{"color": "#023e58"}]
  },
  {
    "featureType": "transit",
    "elementType": "labels.text.fill",
    "stylers": [{"color": "#98a5be"}]
  },
  {
    "featureType": "transit",
    "elementType": "labels.text.stroke",
    "stylers": [{"color": "#1d2c4d"}]
  },
  {
    "featureType": "transit.line",
    "elementType": "geometry.fill",
    "stylers": [{"color": "#283d6a"}]
  },
  {
    "featureType": "transit.station",
    "elementType": "geometry",
    "stylers": [{"color": "#3a4762"}]
  },
  {
    "featureType": "water",
    "elementType": "geometry",
    "stylers": [{"color": "#0e1626"}]
  },
  {
    "featureType": "water",
    "elementType": "labels.text.fill",
    "stylers": [{"color": "#4e6d70"}]
  }
]
''';

Color _batchAccent(int index) {
  switch (index % 4) {
    case 1:
      return AppColors.amber;
    case 2:
      return AppColors.teal;
    case 3:
      return AppColors.textSecondary;
    default:
      return AppColors.primary;
  }
}

String _dateKey(DateTime date) => date.toIso8601String().split('T').first;

// ---------------------------------------------------------------------------
// Manage Unassigned Stops sheet
// ---------------------------------------------------------------------------

class _ManageUnassignedStopsSheet extends ConsumerStatefulWidget {
  const _ManageUnassignedStopsSheet({
    required this.unassignedStops,
    required this.reviewBatches,
    required this.accessToken,
  });

  final List<BatchStopDetail> unassignedStops;
  final List<BatchSummary> reviewBatches;
  final String accessToken;

  @override
  ConsumerState<_ManageUnassignedStopsSheet> createState() =>
      _ManageUnassignedStopsSheetState();
}

class _ManageUnassignedStopsSheetState
    extends ConsumerState<_ManageUnassignedStopsSheet> {
  final Set<String> _assignedIds = {};
  final Map<String, String?> _pickedBatchId = {};
  final Set<String> _assigningIds = {};

  @override
  Widget build(BuildContext context) {
    final pending = widget.unassignedStops
        .where((s) => !_assignedIds.contains(s.id))
        .toList();

    return DraggableScrollableSheet(
      initialChildSize: 0.6,
      maxChildSize: 0.92,
      minChildSize: 0.4,
      expand: false,
      builder: (context, scrollController) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
              child: Text(
                'Unassigned Stops',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
              child: Text(
                'These stops were not clustered automatically. Assign each one to a batch.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: pending.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.check_circle_rounded,
                            color: AppColors.teal,
                            size: 40,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'All stops assigned',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ],
                      ),
                    )
                  : ListView.separated(
                      controller: scrollController,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      itemCount: pending.length,
                      separatorBuilder: (context2, i) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final stop = pending[index];
                        return _UnassignedStopRow(
                          stop: stop,
                          reviewBatches: widget.reviewBatches,
                          selectedBatchId: _pickedBatchId[stop.id],
                          isAssigning: _assigningIds.contains(stop.id),
                          onBatchSelected: (batchId) => setState(
                            () => _pickedBatchId[stop.id] = batchId,
                          ),
                          onAssign: () => _assign(stop),
                        );
                      },
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).pop(_assignedIds),
                child: const Text('Done'),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _assign(BatchStopDetail stop) async {
    final batchId = _pickedBatchId[stop.id];
    if (batchId == null) return;
    setState(() => _assigningIds.add(stop.id));
    try {
      await ref.read(backendRepositoryProvider).moveStop(
        widget.accessToken,
        stop.id,
        targetBatchId: batchId,
      );
      setState(() => _assignedIds.add(stop.id));
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Could not assign stop: ${error.toString().replaceFirst('Exception: ', '')}',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _assigningIds.remove(stop.id));
    }
  }
}

class _UnassignedStopRow extends StatelessWidget {
  const _UnassignedStopRow({
    required this.stop,
    required this.reviewBatches,
    required this.selectedBatchId,
    required this.isAssigning,
    required this.onBatchSelected,
    required this.onAssign,
  });

  final BatchStopDetail stop;
  final List<BatchSummary> reviewBatches;
  final String? selectedBatchId;
  final bool isAssigning;
  final ValueChanged<String?> onBatchSelected;
  final VoidCallback onAssign;

  @override
  Widget build(BuildContext context) {
    final isPickup = stop.type == 'pickup';
    final typeColor = isPickup ? AppColors.teal : AppColors.primary;
    final typeLabel = isPickup ? 'Pickup' : 'Delivery';
    final address = isPickup
        ? (stop.pickupAddress ?? stop.address)
        : (stop.dropoffAddress ?? stop.address);

    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              InfoPill(
                label: typeLabel,
                backgroundColor: typeColor.withValues(alpha: 0.12),
                foregroundColor: typeColor,
              ),
              const SizedBox(width: 8),
              if (stop.referenceCode != null)
                Expanded(
                  child: Text(
                    stop.referenceCode!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            address,
            style: Theme.of(context).textTheme.bodyMedium,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: selectedBatchId,
                    hint: const Text('Select batch'),
                    isExpanded: true,
                    items: reviewBatches.map((batch) {
                      return DropdownMenuItem<String>(
                        value: batch.id,
                        child: Text(
                          '${batch.displayCode} · ${batch.stopCount} stops',
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }).toList(),
                    onChanged: onBatchSelected,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                height: 36,
                child: ElevatedButton(
                  onPressed: selectedBatchId != null && !isAssigning ? onAssign : null,
                  child: isAssigning
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Assign'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
