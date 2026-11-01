import '../../config/test_keys.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../config/design_tokens.dart';
import '../../config/maps_config.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../utils/error_messages.dart';
import '../../utils/philippine_time.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/route_preview_map.dart';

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
  DateTime _selectedDate = philippineToday();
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
  int _maxStopsPerBatch = 0;
  int _minStopsPerBatch = 0;
  bool _isConsolidating = false;
  // Rider IDs explicitly confirmed as available by the admin before generation.
  List<String> _confirmedAvailableRiderIds = const [];
  // stopId → centroid (lat, lng) of the batch the stop was removed from.
  // Passed to the backend so DBSCAN penalises re-joining the same cluster.
  final Map<String, ({double lat, double lng})> _removedStopExclusions = {};

  static const List<String> _processingMessages = [
    'Filtering scheduled stops by hub...',
    'Grouping nearby stops into batches...',
    'Previewing route order...',
    'Finalizing...',
  ];

  int get _pendingStopCount => _previewSummary?.stopCount ?? 0;

  bool get _hasConstraintConflict =>
      _batchConstraintsConflict(_maxStopsPerBatch, _minStopsPerBatch);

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

  // A suggested rider does not commit a batch. Any unconfirmed draft can
  // resume in review so the admin can confirm or discard the saved work.
  bool _isUnconfirmedDraft(BatchSummary batch) => !batch.isConfirmed;

  Future<void> _loadPreview({bool forceRefresh = false}) async {
    final selectedDate = _selectedDate;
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
          selectedDate,
          forceRefresh: forceRefresh,
        ),
        repository.capacity(token, selectedDate, forceRefresh: forceRefresh),
        repository.adminRiders(token),
        repository.batches(
          token,
          date: _dateKey(selectedDate),
          forceRefresh: forceRefresh,
        ),
      ]);
      final previewSummary = results[0] as BatchPreviewSummary;
      final capacity = results[1] as CapacitySummary;
      final riders = (results[2] as List<AdminRiderSummary>)
          .where((rider) => rider.canReceiveBatches)
          .toList();

      if (!mounted || selectedDate != _selectedDate) {
        return;
      }
      final hasDrafts = (results[3] as List<BatchSummary>).any(
        _isUnconfirmedDraft,
      );
      if (hasDrafts) {
        await _loadReviewData(forceRefresh: forceRefresh);
      }
      if (!mounted || selectedDate != _selectedDate) {
        return;
      }
      setState(() {
        if (hasDrafts && _reviewBatches.isNotEmpty) {
          _step = _GenerateFlowStep.review;
        }
        _previewSummary = previewSummary;
        _capacity = capacity;
        // Only seed _riders if we haven't already done so from _loadReviewData.
        if (_riders.isEmpty) _riders = riders;
        _isPreviewLoading = false;
      });
    } catch (error) {
      if (!mounted || selectedDate != _selectedDate) {
        return;
      }
      setState(() {
        _previewError = describeError(ref, error);
        _isPreviewLoading = false;
      });
    }
  }

  Future<void> _pickDate() async {
    // Batching runs forward only: a stop on a past date is never batched, so a
    // backdated batch date can only produce an empty run. Same rule the member
    // reschedule picker and admin_create_order_screen's pickup date already
    // apply, and "today" is Philippine time, not the device's.
    final today = philippineToday();
    // The screen can outlive midnight in Manila, which would leave the stored
    // date behind firstDate and trip showDatePicker's own assertion.
    final initial = _selectedDate.isBefore(today) ? today : _selectedDate;
    final selected = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: today,
      lastDate: addPhilippineDays(today, 30),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(
            context,
          ).colorScheme.copyWith(primary: AppColors.primary),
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
    _processingTimer = Timer.periodic(const Duration(milliseconds: 700), (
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
        _processingProgress = (_processingProgress + 0.22)
            .clamp(0.18, 0.92)
            .toDouble();
      });
    });
  }

  Future<void> _startGeneration() async {
    if (_pendingStopCount <= 0 || _isPreviewLoading || _hasConstraintConflict) {
      return;
    }

    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return;
    }

    // Ask the admin to confirm which riders are available today before running
    // the clustering algorithm, so batches can be auto-assigned correctly.
    final confirmedIds = await showModalBottomSheet<List<String>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _RiderAvailabilitySheet(riders: _riders),
    );
    if (confirmedIds == null || !mounted) return;

    setState(() {
      _confirmedAvailableRiderIds = confirmedIds;
      _step = _GenerateFlowStep.processing;
      _processingIndex = 0;
      _processingProgress = 0.18;
      _cancelAfterProcessing = false;
      _removedStopExclusions.clear();
    });
    _startProcessingTicker();

    try {
      final repository = ref.read(backendRepositoryProvider);
      final result = await repository.generateBatches(
        token,
        date: _selectedDate,
        maxStopsPerBatch: _maxStopsPerBatch > 0 ? _maxStopsPerBatch : null,
        minStopsPerBatch: _minStopsPerBatch > 0 ? _minStopsPerBatch : null,
        availableRiderIds: _confirmedAvailableRiderIds.isNotEmpty
            ? _confirmedAvailableRiderIds
            : null,
      );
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
          ? describeError(ref, error)
          : '${describeError(ref, error)}\n\nDraft cleanup also failed. Re-open Generate Batches and try again before continuing.';
      final retry = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Batch generation failed'),
          content: Text(failureMessage),
          actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 22),
          actions: [
            SizedBox(
              width: double.infinity,
              child: TestKeys.semantics(
                TestKeys.adminFlowCancel,
                OutlinedButton(
                  key: TestKeys.adminFlowCancel,
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('Cancel'),
                ),
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: TestKeys.semantics(
                TestKeys.adminFlowRetry,
                ElevatedButton(
                  key: TestKeys.adminFlowRetry,
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('Try Again'),
                ),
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
    final selectedDate = _selectedDate;
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return;
    }

    final repository = ref.read(backendRepositoryProvider);
    final results = await Future.wait([
      repository.batches(
        token,
        date: _dateKey(selectedDate),
        forceRefresh: forceRefresh,
      ),
      repository.adminRiders(token, forceRefresh: forceRefresh),
    ]);

    final draftBatches =
        (results[0] as List<BatchSummary>).where(_isUnconfirmedDraft).toList()
          ..sort((left, right) => left.id.compareTo(right.id));
    final riders =
        (results[1] as List<AdminRiderSummary>)
            .where((rider) => rider.canReceiveBatches)
            .toList()
          ..sort((left, right) => left.fullName.compareTo(right.fullName));

    final suggestions = <String, _SuggestedRider>{};
    final selectedRiders = <String, String?>{..._selectedRiderIds};
    final draftBatchIds = draftBatches.map((batch) => batch.id).toSet();

    for (final batch in draftBatches) {
      final suggested =
          _suggestedFromAssignedRider(batch, riders) ??
          _suggestRider(batch, riders);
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

    if (!mounted || selectedDate != _selectedDate) {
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

  Future<void> _primeReviewBatchDetails(
    List<String> batchIds, {
    bool forceRefresh = false,
  }) async {
    if (batchIds.isEmpty) {
      return;
    }

    await Future.wait(
      batchIds.map(
        (batchId) =>
            _ensureReviewBatchDetail(batchId, forceRefresh: forceRefresh),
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
      final detail = await ref
          .read(backendRepositoryProvider)
          .batchDetail(token, batchId, forceRefresh: forceRefresh);
      if (!mounted) {
        return;
      }
      setState(() {
        _reviewBatchDetails = {..._reviewBatchDetails, batchId: detail};
      });
    } catch (error) {
      if (!mounted) {
        return;
      }
      if (_selectedReviewBatchId == batchId) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Could not load batch preview: ${describeError(ref, error)}',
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
    unawaited(_ensureReviewBatchDetail(batch.id));
  }

  _SuggestedRider? _suggestRider(
    BatchSummary batch,
    List<AdminRiderSummary> riders,
  ) {
    // Restrict auto-suggestions to riders the admin confirmed as available.
    final pool = _confirmedAvailableRiderIds.isNotEmpty
        ? riders
              .where((r) => _confirmedAvailableRiderIds.contains(r.id))
              .toList()
        : riders;

    if (pool.isEmpty) {
      return null;
    }

    final scored =
        pool.map((rider) => MapEntry(rider, _riderScore(batch, rider))).toList()
          ..sort((left, right) => right.value.compareTo(left.value));

    final best = scored.first;
    if (best.value <= 0) {
      return null;
    }

    final matchPercentage = (best.value * 100).round().clamp(58, 98);
    return _SuggestedRider(rider: best.key, matchPercentage: matchPercentage);
  }

  _SuggestedRider? _suggestedFromAssignedRider(
    BatchSummary batch,
    List<AdminRiderSummary> riders,
  ) {
    final assignedRiderId = batch.assignedRiderId;
    if (assignedRiderId == null || assignedRiderId.isEmpty) {
      return null;
    }

    for (final rider in riders) {
      if (rider.id == assignedRiderId) {
        final matchPercentage = rider.status == 'available'
            ? 98
            : rider.status == 'on_route'
            ? 92
            : 88;
        return _SuggestedRider(rider: rider, matchPercentage: matchPercentage);
      }
    }
    return null;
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

    final zones = rider.coverageZone
        .map((zone) => zone.toLowerCase())
        .join(' ');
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
      if (zones.contains('bulacan') || zones.contains('pampanga')) {
        return 0.30;
      }
      if (zones.contains('north') ||
          zones.contains('caloocan') ||
          zones.contains('valenzuela')) {
        return 0.18;
      }
      return 0;
    }
    // Northern Metro Manila (14.68 < lat ≤ 14.78)
    if (lat > 14.68) {
      if (zones.contains('north') ||
          zones.contains('caloocan') ||
          zones.contains('valenzuela') ||
          zones.contains('malabon') ||
          zones.contains('navotas') ||
          zones.contains('quezon')) {
        return 0.28;
      }
      if (zones.contains('manila')) {
        return 0.10;
      }
      return 0;
    }
    // Central Metro Manila (14.57 < lat ≤ 14.68)
    if (lat > 14.57) {
      if (zones.contains('pasig') ||
          zones.contains('mandaluyong') ||
          zones.contains('san juan') ||
          zones.contains('marikina') ||
          zones.contains('quezon')) {
        return 0.28;
      }
      if (zones.contains('north') ||
          zones.contains('manila') ||
          zones.contains('makati')) {
        return 0.12;
      }
      return 0;
    }
    // Southern Metro Manila (lat ≤ 14.57): Makati, BGC, Paranaque, Muntinlupa, Las Pinas
    if (zones.contains('paranaque') ||
        zones.contains('muntinlupa') ||
        zones.contains('las pinas') ||
        zones.contains('pasay') ||
        zones.contains('pateros')) {
      return 0.30;
    }
    if (zones.contains('makati') ||
        zones.contains('bgc') ||
        zones.contains('taguig') ||
        zones.contains('bonifacio')) {
      return 0.24;
    }
    if (zones.contains('south') || zones.contains('manila')) {
      return 0.12;
    }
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
    // Snapshot the current stop list so we can diff after the admin returns.
    final preEditStops =
        (_reviewBatchDetails[batch.id]?.stops ?? <BatchStopDetail>[]).toList();
    final centroidLat = batch.centroidLat;
    final centroidLng = batch.centroidLng;

    await context.push('/admin/batches/${batch.id}/edit');
    if (!mounted) return;
    await _loadReviewData(forceRefresh: true);
    if (!mounted) return;

    // Detect any stops that were removed during editing and register them as
    // orphans with the batch centroid as the regeneration exclusion hint.
    if (preEditStops.isNotEmpty && centroidLat != null && centroidLng != null) {
      try {
        final token = ref.read(sessionProvider)?.accessToken;
        if (token != null && token.isNotEmpty) {
          final postDetail = await ref
              .read(backendRepositoryProvider)
              .batchDetail(token, batch.id, forceRefresh: true);
          if (!mounted) return;
          final postIds = postDetail.stops.map((s) => s.id).toSet();
          final removed = preEditStops
              .where((s) => !postIds.contains(s.id))
              .toList();
          if (removed.isNotEmpty) {
            setState(() {
              for (final stop in removed) {
                _removedStopExclusions[stop.id] = (
                  lat: centroidLat,
                  lng: centroidLng,
                );
                if (!_unassignedStops.any((s) => s.id == stop.id)) {
                  _unassignedStops = [..._unassignedStops, stop];
                }
              }
            });
          }
        }
      } catch (_) {
        // Batch may have been fully deleted from the editor; the review data
        // reload above already handled that case.
      }
    }
  }

  Future<void> _openManageUnassignedSheet() async {
    if (_unassignedStops.isEmpty || _reviewBatches.isEmpty) return;
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) return;

    final assignedIds = await showModalBottomSheet<Set<String>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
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

  Future<void> _deleteDraftBatch(BatchSummary batch) async {
    final confirmed = await showAppConfirmationDialog(
      context: context,
      title: 'Remove batch?',
      message:
          '${batch.stopCount} stop${batch.stopCount == 1 ? '' : 's'} will become orphaned and must be handled before confirming.',
      confirmLabel: 'Remove',
      destructive: true,
    );
    if (!confirmed || !mounted) return;

    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) return;

    // Fetch the batch detail now (may already be cached) to capture orphaned stops.
    BatchDetail? detail = _reviewBatchDetails[batch.id];
    if (detail == null && token.isNotEmpty) {
      try {
        detail = await ref
            .read(backendRepositoryProvider)
            .batchDetail(token, batch.id);
      } catch (_) {
        // Proceed without stop-level detail; orphan tracking will be incomplete.
      }
    }
    if (!mounted) return;

    try {
      await ref.read(backendRepositoryProvider).deleteBatch(token, batch.id);
      if (!mounted) return;

      // Track every stop in the deleted batch as an orphan and register the
      // batch centroid as the exclusion hint so they avoid the same cluster area.
      if (detail != null) {
        final centroidLat = batch.centroidLat;
        final centroidLng = batch.centroidLng;
        setState(() {
          for (final stop in detail!.stops) {
            if (centroidLat != null && centroidLng != null) {
              _removedStopExclusions[stop.id] = (
                lat: centroidLat,
                lng: centroidLng,
              );
            }
            if (!_unassignedStops.any((s) => s.id == stop.id)) {
              _unassignedStops = [..._unassignedStops, stop];
            }
          }
        });
      }

      await _loadReviewData(forceRefresh: true);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(describeError(ref, error))));
    }
  }

  Future<void> _regenerateBatches() async {
    if (_reviewBatches.isEmpty) return;

    final constraints = await showModalBottomSheet<_BatchConstraints>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _RegenerateBatchesSheet(
        initialMaxStops: _maxStopsPerBatch,
        initialMinStops: _minStopsPerBatch,
      ),
    );
    if (constraints == null || !mounted) return;

    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) return;

    // Snapshot exclusions now — cleared from state after successful regeneration.
    final exclusionSnapshot = Map<String, ({double lat, double lng})>.from(
      _removedStopExclusions,
    );

    setState(() {
      _maxStopsPerBatch = constraints.maxStopsPerBatch;
      _minStopsPerBatch = constraints.minStopsPerBatch;
      _isConsolidating = true;
    });
    try {
      final repository = ref.read(backendRepositoryProvider);
      await repository.discardDraftBatches(token, date: _selectedDate);
      final result = await repository.generateBatches(
        token,
        date: _selectedDate,
        maxStopsPerBatch: constraints.maxStopsPerBatch > 0
            ? constraints.maxStopsPerBatch
            : null,
        minStopsPerBatch: constraints.minStopsPerBatch > 0
            ? constraints.minStopsPerBatch
            : null,
        excludedAssignments: exclusionSnapshot.isEmpty
            ? null
            : exclusionSnapshot.entries
                  .map(
                    (e) => (stopId: e.key, lat: e.value.lat, lng: e.value.lng),
                  )
                  .toList(),
        availableRiderIds: _confirmedAvailableRiderIds.isNotEmpty
            ? _confirmedAvailableRiderIds
            : null,
      );
      await _loadReviewData(forceRefresh: true);
      if (!mounted) return;
      setState(() {
        _unassignedStops = result.unassignedStops;
        _removedStopExclusions.clear();
      });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(describeError(ref, error))));
    } finally {
      if (mounted) setState(() => _isConsolidating = false);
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

      final batchesToProcess = _reviewBatches
          .where((batch) => (_selectedRiderIds[batch.id] ?? '').isNotEmpty)
          .toList();

      await Future.wait(
        batchesToProcess.map(
          (batch) => repository.updateBatch(
            token,
            batch.id,
            assignedRiderId: _selectedRiderIds[batch.id]!,
            isConfirmed: true,
          ),
        ),
      );

      await Future.wait(
        batchesToProcess.map(
          (batch) => repository.optimizeBatchRoute(token, batch.id),
        ),
      );

      final successAssignments = batchesToProcess.map((batch) {
        final rider = _selectedRider(batch.id);
        return _SuccessAssignment(
          batchId: batch.id,
          displayCode: batch.displayCode,
          riderName: rider?.fullName ?? 'Assigned',
          stopCount: batch.stopCount,
        );
      }).toList();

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
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(describeError(ref, error))));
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
      await ref
          .read(backendRepositoryProvider)
          .discardDraftBatches(token, date: _selectedDate);
      return true;
    } catch (error) {
      if (showErrors && mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(describeError(ref, error))));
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
          leading: TestKeys.semantics(
            TestKeys.adminFlowBack,
            IconButton(
              key: TestKeys.adminFlowBack,
              onPressed: _closeFlow,
              icon: const Icon(Icons.arrow_back_rounded, size: 20),
            ),
          ),
        ),
        Expanded(
          child: ListView(
            key: const PageStorageKey<String>('generate-batches-select-date'),
            padding: const EdgeInsets.fromLTRB(16, 28, 16, 24),
            children: [
              const SizedBox(height: 22),
              TestKeys.semantics(
                TestKeys.adminFlowPickDate,
                OutlinedButton(
                  key: TestKeys.adminFlowPickDate,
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
                        formatPhilippineCalendarDate(
                          _selectedDate,
                          'MMMM d, yyyy',
                        ),
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
              if (_isPreviewLoading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 32),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (_previewError != null)
                TestKeys.semantics(
                  TestKeys.adminFlowDateError,
                  EmptyStateCard(
                    key: TestKeys.adminFlowDateError,
                    icon: Icons.error_outline_rounded,
                    title: 'Unable to load date summary',
                    message: _previewError!,
                  ),
                )
              else
                _GeneratePreviewCard(
                  previewSummary: _previewSummary!,
                  totalCapacity: capacity?.totalCapacity ?? 0,
                  status: status,
                ),
              if (!_isPreviewLoading && _previewError == null) ...[
                const SizedBox(height: 16),
                SurfaceCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.tune_rounded,
                            size: 18,
                            color: AppColors.primary,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Batch Constraints',
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const Spacer(),
                          if (_maxStopsPerBatch > 0 || _minStopsPerBatch > 0)
                            TestKeys.semantics(
                              TestKeys.adminFlowReset,
                              TextButton(
                                key: TestKeys.adminFlowReset,
                                onPressed: () => setState(() {
                                  _maxStopsPerBatch = 0;
                                  _minStopsPerBatch = 0;
                                }),
                                style: TextButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  minimumSize: Size.zero,
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                child: const Text('Reset'),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Set the number of stops per batch before generating.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 14),
                      _BatchConstraintFields(
                        maxStops: _maxStopsPerBatch,
                        minStops: _minStopsPerBatch,
                        onMaxChanged: (v) =>
                            setState(() => _maxStopsPerBatch = v),
                        onMinChanged: (v) =>
                            setState(() => _minStopsPerBatch = v),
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
              TestKeys.semantics(
                TestKeys.adminFlowContinue,
                ElevatedButton(
                  key: TestKeys.adminFlowContinue,
                  onPressed:
                      _pendingStopCount > 0 &&
                          !_isPreviewLoading &&
                          !_hasConstraintConflict
                      ? _startGeneration
                      : null,
                  child: const Text('Continue'),
                ),
              ),
              const SizedBox(height: 12),
              TestKeys.semantics(
                TestKeys.adminFlowCancelStep,
                OutlinedButton(
                  key: TestKeys.adminFlowCancelStep,
                  onPressed: _closeFlow,
                  child: const Text('Cancel'),
                ),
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
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 10),
        Text(
          'Grouping pickup and delivery stops into batches...',
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(color: AppColors.textSecondary),
        ),
        const SizedBox(height: 28),
        const _DrivingMotorcycle(),
        const SizedBox(height: 22),
        Text(
          'This may take a moment',
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(color: AppColors.textTertiary),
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
      (sum, batch) =>
          sum + (batch.orderCount > 0 ? batch.orderCount : batch.stopCount),
    );

    return Column(
      children: [
        CenteredTitleBar(
          title: 'Review Batches',
          leading: TestKeys.semantics(
            TestKeys.adminFlowBackReview,
            IconButton(
              key: TestKeys.adminFlowBackReview,
              onPressed: _closeFlow,
              icon: const Icon(Icons.arrow_back_rounded, size: 20),
            ),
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
              _EconomicsSummaryCard(batches: _reviewBatches),
              const SizedBox(height: 14),
              _MapListToggle(
                showMapView: _showMapView,
                onChanged: (value) {
                  setState(() => _showMapView = value);
                },
              ),
              if (_unassignedStops.isNotEmpty) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                  decoration: BoxDecoration(
                    color: AppColors.primaryTint,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.primary.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.error_outline_rounded,
                            color: AppColors.primary,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '${_unassignedStops.length} stop${_unassignedStops.length == 1 ? '' : 's'} still need a batch',
                              style: Theme.of(context).textTheme.titleSmall
                                  ?.copyWith(
                                    color: AppColors.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Padding(
                        padding: const EdgeInsets.only(left: 30),
                        child: Text(
                          'You cannot confirm until all stops are placed. Assign them manually to an existing batch, or tap "Regenerate Batches..." to group the stops again.',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: AppColors.textPrimary),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          TestKeys.semantics(
                            TestKeys.adminFlowRegenerate,
                            TextButton.icon(
                              key: TestKeys.adminFlowRegenerate,
                              onPressed: !_isConsolidating && !_isConfirming
                                  ? _regenerateBatches
                                  : null,
                              icon: const Icon(Icons.refresh_rounded, size: 16),
                              label: const Text('Regenerate'),
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          TestKeys.semantics(
                            TestKeys.adminFlowAssignManually,
                            TextButton.icon(
                              key: TestKeys.adminFlowAssignManually,
                              onPressed: _reviewBatches.isNotEmpty
                                  ? () =>
                                        unawaited(_openManageUnassignedSheet())
                                  : null,
                              icon: const Icon(
                                Icons.swap_horiz_rounded,
                                size: 16,
                              ),
                              label: const Text('Assign Manually'),
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 18),
              if (_reviewBatches.isEmpty)
                TestKeys.semantics(
                  TestKeys.adminFlowReviewEmpty,
                  const EmptyStateCard(
                    key: TestKeys.adminFlowReviewEmpty,
                    icon: Icons.grid_view_rounded,
                    title: 'No draft batches to review',
                    message:
                        'The generated set is empty, or all draft batches were already cleared.',
                  ),
                )
              else
                ..._reviewBatches.map(
                  (batch) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: TestKeys.semantics(
                      TestKeys.adminFlowBatchCard(batch.id),
                      _ReviewBatchCard(
                        key: TestKeys.adminFlowBatchCard(batch.id),
                        batch: batch,
                        batchIndex: _reviewBatches.indexOf(batch),
                        isSelected: batch.id == _selectedReviewBatchId,
                        selectedRider: _selectedRider(batch.id),
                        suggestedRider: _suggestedRiders[batch.id],
                        previewChild:
                            _showMapView && batch.id == _selectedReviewBatchId
                            ? _ReviewMapPreview(
                                batch: batch,
                                detail: _reviewBatchDetails[batch.id],
                                isLoading: _loadingReviewBatchIds.contains(
                                  batch.id,
                                ),
                              )
                            : null,
                        onSelect: () => _selectReviewBatch(batch),
                        onPickRider: () => _pickRiderForBatch(batch),
                        onEdit: () => _openBatchEditor(batch),
                        onDelete: () => _deleteDraftBatch(batch),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          child: Column(
            children: [
              if (_reviewBatches.isNotEmpty) ...[
                TestKeys.semantics(
                  TestKeys.adminFlowRegenerateOpen,
                  OutlinedButton.icon(
                    key: TestKeys.adminFlowRegenerateOpen,
                    onPressed: _isConsolidating || _isConfirming
                        ? null
                        : _regenerateBatches,
                    icon: _isConsolidating
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Regenerate Batches...'),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              TestKeys.semantics(
                TestKeys.adminFlowConfirmAssign,
                ElevatedButton(
                  key: TestKeys.adminFlowConfirmAssign,
                  onPressed:
                      _allBatchesAssigned &&
                          _unassignedStops.isEmpty &&
                          !_isConfirming &&
                          !_isDiscardingDrafts &&
                          !_isConsolidating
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
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Text(
          'Riders have been notified',
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(color: AppColors.textSecondary),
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
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 2),
                      child: Icon(
                        Icons.check_rounded,
                        color: AppColors.teal,
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            assignment.displayCode,
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Text(
                                '${assignment.stopCount} stops',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(color: AppColors.textSecondary),
                              ),
                              const Spacer(),
                              InfoPill(
                                label: assignment.riderName,
                                backgroundColor: AppColors.surfaceAlt,
                                foregroundColor: AppColors.textPrimary,
                              ),
                            ],
                          ),
                        ],
                      ),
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
              TestKeys.semantics(
                TestKeys.adminFlowViewBatches,
                ElevatedButton(
                  key: TestKeys.adminFlowViewBatches,
                  onPressed: () => context.go('/admin/orders?tab=batches'),
                  child: const Text('View Batches'),
                ),
              ),
              const SizedBox(height: 12),
              TestKeys.semantics(
                TestKeys.adminFlowBackToDashboard,
                OutlinedButton(
                  key: TestKeys.adminFlowBackToDashboard,
                  onPressed: () => context.go('/admin'),
                  child: const Text('Back to Dashboard'),
                ),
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
      _CapacityStatus.overCapacity => (
        AppColors.primaryTint,
        AppColors.primary,
      ),
      _CapacityStatus.unknown => (
        AppColors.surfaceAlt,
        AppColors.textSecondary,
      ),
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
                '$totalCapacity stops / day',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1),
          const SizedBox(height: 12),
          Row(
            children: [
              Text('Status', style: Theme.of(context).textTheme.titleMedium),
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
  const _MapListToggle({required this.showMapView, required this.onChanged});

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
            child: TestKeys.semantics(
              TestKeys.adminFlowToggle('Map View'),
              _ToggleOption(
                key: TestKeys.adminFlowToggle('Map View'),
                label: 'Map View',
                selected: showMapView,
                onTap: () => onChanged(true),
              ),
            ),
          ),
          Expanded(
            child: TestKeys.semantics(
              TestKeys.adminFlowToggle('List View'),
              _ToggleOption(
                key: TestKeys.adminFlowToggle('List View'),
                label: 'List View',
                selected: !showMapView,
                onTap: () => onChanged(false),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ToggleOption extends StatelessWidget {
  const _ToggleOption({
    super.key,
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
      return TestKeys.semantics(
        TestKeys.adminFlowSelectBatchHint,
        const EmptyStateCard(
          key: TestKeys.adminFlowSelectBatchHint,
          icon: Icons.map_outlined,
          title: 'Select a batch',
          message:
              'Tap a generated batch below to preview its stops on the map.',
        ),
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
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            batch.displayCode,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: AppColors.textSecondary),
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
                  'Tap pin for reference; pickup green, delivery red',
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
                    title: 'Map preview unavailable',
                    message: 'Review the stop sequence below.',
                    stops: detail.stops,
                  );
                }
                return RoutePreviewMap(
                  mapId: 'review-${detail.id}',
                  hubId: detail.hub,
                  stops: _orderedStops(detail.stops)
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
                          snippet:
                              entry.value.referenceCode ?? entry.value.address,
                        ),
                      )
                      .toList(growable: false),
                );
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
    super.key,
    required this.batch,
    required this.batchIndex,
    required this.isSelected,
    required this.selectedRider,
    required this.suggestedRider,
    required this.previewChild,
    required this.onSelect,
    required this.onPickRider,
    required this.onEdit,
    required this.onDelete,
  });

  final BatchSummary batch;
  final int batchIndex;
  final bool isSelected;
  final AdminRiderSummary? selectedRider;
  final _SuggestedRider? suggestedRider;
  final Widget? previewChild;
  final VoidCallback onSelect;
  final VoidCallback onPickRider;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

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
                  StopCountSummary(
                    totalStops: batch.stopCount,
                    pickupCount: batch.pickupCount,
                    deliveryCount: batch.deliveryCount,
                    accentColor: accent,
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
                        child: TestKeys.semantics(TestKeys.adminFlowBatchPickRider(batch.id), OutlinedButton(key: TestKeys.adminFlowBatchPickRider(batch.id), 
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
                        ),),
                      ),
                      const SizedBox(width: 10),
                      TestKeys.semantics(TestKeys.adminFlowBatchEdit(batch.id), OutlinedButton(key: TestKeys.adminFlowBatchEdit(batch.id), 
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 48),
                        ),
                        onPressed: onEdit,
                        child: const Text('View and Edit'),
                      ),),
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
      tint: isSelected ? accent.withValues(alpha: 0.04) : null,
      borderColor: isSelected ? accent.withValues(alpha: 0.30) : null,
      child: InkWell(
        onTap: previewChild == null ? onSelect : null,
        borderRadius: BorderRadius.circular(16),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              batch.displayCode,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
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
                              style: Theme.of(context).textTheme.headlineMedium
                                  ?.copyWith(
                                    color: accent,
                                    fontWeight: FontWeight.w800,
                                  ),
                            ),
                            TextSpan(
                              text: ' ${_pluralize(batch.stopCount, 'stop')}',
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(color: AppColors.textSecondary),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _StopTypeCountPill(
                            label:
                                '${batch.pickupCount} ${_pluralize(batch.pickupCount, 'pickup')}',
                            backgroundColor: AppColors.tealTint,
                            foregroundColor: AppColors.teal,
                          ),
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
                      if (previewChild != null) ...[
                        const SizedBox(height: 14),
                        previewChild!,
                      ],
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TestKeys.semantics(
                              TestKeys.adminFlowBatchPickRider(batch.id),
                              OutlinedButton.icon(
                                key: TestKeys.adminFlowBatchPickRider(batch.id),
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 44),
                                  side: BorderSide(
                                    color: selectedRider != null
                                        ? AppColors.teal
                                        : AppColors.border,
                                  ),
                                  foregroundColor: selectedRider != null
                                      ? AppColors.teal
                                      : null,
                                ),
                                onPressed: onPickRider,
                                icon: Icon(
                                  selectedRider != null
                                      ? Icons.check_circle_outline_rounded
                                      : Icons.person_add_alt_1_rounded,
                                  size: 18,
                                ),
                                label: Text(
                                  selectedRider == null
                                      ? 'Assign Rider'
                                      : selectedRider!.fullName,
                                  overflow: TextOverflow.ellipsis,
                                  maxLines: 1,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          TestKeys.semantics(
                            TestKeys.adminFlowBatchEdit(batch.id),
                            FilledButton.icon(
                              key: TestKeys.adminFlowBatchEdit(batch.id),
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(0, 44),
                                backgroundColor: AppColors.primary,
                              ),
                              onPressed: onEdit,
                              icon: const Icon(
                                Icons.visibility_rounded,
                                size: 18,
                              ),
                              label: const Text('Edit'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          TestKeys.semantics(
                            TestKeys.adminFlowBatchRemove(batch.id),
                            IconButton(
                              key: TestKeys.adminFlowBatchRemove(batch.id),
                              onPressed: onDelete,
                              style: IconButton.styleFrom(
                                foregroundColor: AppColors.primary,
                                minimumSize: const Size(44, 44),
                              ),
                              icon: const Icon(
                                Icons.delete_outline_rounded,
                                size: 20,
                              ),
                              tooltip: 'Remove batch',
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
      ),
    );
  }
}

/// True when both bounds are explicit (0 means "Auto") and Min is not below
/// Max. Neither stepper rewrites the other any more, so the caller both shows
/// the warning and refuses to submit while this holds.
bool _batchConstraintsConflict(int maxStops, int minStops) =>
    maxStops > 0 && minStops > 0 && minStops >= maxStops;

/// The Max/Min stop steppers. The select-date step and the regenerate sheet
/// offer the same pair over different state, so they share one widget rather
/// than two copies that have to be corrected twice.
class _BatchConstraintFields extends StatelessWidget {
  const _BatchConstraintFields({
    required this.maxStops,
    required this.minStops,
    required this.onMaxChanged,
    required this.onMinChanged,
  });

  final int maxStops;
  final int minStops;
  final ValueChanged<int> onMaxChanged;
  final ValueChanged<int> onMinChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _ConstraintStepper(
          keyPrefix: 'batch_constraints.max',
          label: 'Max Stops per Batch',
          value: maxStops,
          // The other field is left alone. Silently rewriting Min to Max - 1
          // discarded a number the admin had typed in, and did it on the very
          // first press of Max's "+", where Max is still 1.
          onChanged: onMaxChanged,
          min: 0,
          max: 40,
          zeroLabel: 'Auto',
        ),
        const Divider(height: 22),
        _ConstraintStepper(
          keyPrefix: 'batch_constraints.min',
          label: 'Min Stops per Batch',
          subtitle: 'Merge smaller batches',
          value: minStops,
          onChanged: onMinChanged,
          min: 0,
          max: 39,
          zeroLabel: 'Auto',
          warningText: _batchConstraintsConflict(maxStops, minStops)
              ? 'Min must be less than Max'
              : null,
        ),
      ],
    );
  }
}

class _ConstraintStepper extends StatelessWidget {
  const _ConstraintStepper({
    required this.keyPrefix,
    required this.label,
    this.subtitle,
    required this.value,
    required this.onChanged,
    required this.min,
    required this.max,
    required this.zeroLabel,
    this.warningText,
  });

  final String keyPrefix;
  final String label;
  final String? subtitle;
  final int value;
  final ValueChanged<int> onChanged;
  final int min;
  final int max;
  final String zeroLabel;
  final String? warningText;

  // Keep a subtitle only when the label does not explain the control behavior.
  bool get _hasSubtitle => subtitle != null;

  @override
  Widget build(BuildContext context) {
    final displayValue = value == 0 ? zeroLabel : '$value';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (_hasSubtitle) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _StepperButton(
                  key: ValueKey('$keyPrefix.decrement'),
                  icon: Icons.remove_rounded,
                  onPressed: value > min ? () => onChanged(value - 1) : null,
                ),
                const SizedBox(width: 4),
                TestKeys.semantics(
                  TestKeys.batchConstraintValue(keyPrefix),
                  Container(
                    key: TestKeys.batchConstraintValue(keyPrefix),
                    width: 52,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    decoration: BoxDecoration(
                      color: value == 0
                          ? AppColors.surfaceAlt
                          : AppColors.primaryTint,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      displayValue,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: value == 0
                            ? AppColors.textSecondary
                            : AppColors.primary,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                _StepperButton(
                  key: ValueKey('$keyPrefix.increment'),
                  icon: Icons.add_rounded,
                  onPressed: value < max ? () => onChanged(value + 1) : null,
                ),
              ],
            ),
          ],
        ),
        if (warningText != null) ...[
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 13,
                color: AppColors.amber,
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  warningText!,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.amber,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _StepperButton extends StatelessWidget {
  const _StepperButton({required this.icon, this.onPressed, super.key});

  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final isEnabled = onPressed != null;
    final button = InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          // A no-op control has to look like one. surfaceAlt and background sit
          // two shades apart against a white card and the border was shared, so
          // the "-" at the "Auto" bound read as pressable next to its "+".
          color: isEnabled ? AppColors.surfaceAlt : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isEnabled ? AppColors.borderStrong : AppColors.border,
          ),
        ),
        child: Icon(
          icon,
          size: 18,
          color: isEnabled ? AppColors.textPrimary : AppColors.textTertiary,
        ),
      ),
    );

    final buttonKey = key;
    return buttonKey is ValueKey<String>
        ? TestKeys.semantics(buttonKey, button)
        : button;
  }
}

class _EconomicsSummaryCard extends StatelessWidget {
  const _EconomicsSummaryCard({required this.batches});

  final List<BatchSummary> batches;

  @override
  Widget build(BuildContext context) {
    if (batches.isEmpty) return const SizedBox.shrink();
    final totalStops = batches.fold<int>(0, (s, b) => s + b.stopCount);
    final avgStops = (totalStops / batches.length).toStringAsFixed(1);
    final minStops = batches
        .map((b) => b.stopCount)
        .reduce((a, b) => a < b ? a : b);
    final isEfficient = (totalStops / batches.length) >= 6;

    return SurfaceCard(
      tint: isEfficient ? AppColors.tealTint : AppColors.amberTint,
      borderColor: (isEfficient ? AppColors.teal : AppColors.amber).withValues(
        alpha: 0.22,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isEfficient
                    ? Icons.trending_up_rounded
                    : Icons.warning_amber_rounded,
                size: 18,
                color: isEfficient ? AppColors.teal : AppColors.amber,
              ),
              const SizedBox(width: 8),
              Text(
                isEfficient ? 'Batch Economics' : 'Low Stop Density',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: isEfficient ? AppColors.teal : AppColors.amber,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 16,
            runSpacing: 8,
            children: [
              _EconMetric(label: 'Batches', value: '${batches.length}'),
              _EconMetric(label: 'Total Stops', value: '$totalStops'),
              _EconMetric(label: 'Avg Stops', value: avgStops),
              _EconMetric(label: 'Min Stops', value: '$minStops'),
            ],
          ),
          if (!isEfficient) ...[
            const SizedBox(height: 10),
            Text(
              'Some batches have fewer than 6 stops. Consider using "Regenerate Batches..." to improve per-delivery economics.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.textPrimary),
            ),
          ],
        ],
      ),
    );
  }
}

class _EconMetric extends StatelessWidget {
  const _EconMetric({required this.label, required this.value});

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
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
        ),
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

class _BatchConstraints {
  const _BatchConstraints({
    required this.maxStopsPerBatch,
    required this.minStopsPerBatch,
  });

  final int maxStopsPerBatch;
  final int minStopsPerBatch;
}

class _RegenerateBatchesSheet extends StatefulWidget {
  const _RegenerateBatchesSheet({
    required this.initialMaxStops,
    required this.initialMinStops,
  });

  final int initialMaxStops;
  final int initialMinStops;

  @override
  State<_RegenerateBatchesSheet> createState() =>
      _RegenerateBatchesSheetState();
}

class _RegenerateBatchesSheetState extends State<_RegenerateBatchesSheet> {
  late int _maxStops;
  late int _minStops;

  bool get _hasConflict => _batchConstraintsConflict(_maxStops, _minStops);

  @override
  void initState() {
    super.initState();
    _maxStops = widget.initialMaxStops;
    _minStops = widget.initialMinStops;
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Regenerate Batches',
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            'Current drafts discarded on regeneration',
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 20),
          _BatchConstraintFields(
            maxStops: _maxStops,
            minStops: _minStops,
            onMaxChanged: (v) => setState(() => _maxStops = v),
            onMinChanged: (v) => setState(() => _minStops = v),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: TestKeys.semantics(
                  TestKeys.adminFlowRegenCancel,
                  OutlinedButton(
                    key: TestKeys.adminFlowRegenCancel,
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TestKeys.semantics(
                  TestKeys.adminFlowRegenConfirm,
                  ElevatedButton(
                    key: TestKeys.adminFlowRegenConfirm,
                    onPressed: _hasConflict
                        ? null
                        : () => Navigator.of(context).pop(
                            _BatchConstraints(
                              maxStopsPerBatch: _maxStops,
                              minStopsPerBatch: _minStops,
                            ),
                          ),
                    child: const Text('Regenerate'),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Rider availability confirmation sheet
// ─────────────────────────────────────────────────────────────────────────────

class _RiderAvailabilitySheet extends StatefulWidget {
  const _RiderAvailabilitySheet({required this.riders});

  final List<AdminRiderSummary> riders;

  @override
  State<_RiderAvailabilitySheet> createState() =>
      _RiderAvailabilitySheetState();
}

class _RiderAvailabilitySheetState extends State<_RiderAvailabilitySheet> {
  late Set<String> _selectedIds;

  @override
  void initState() {
    super.initState();
    // Pre-select riders whose system status is currently available.
    _selectedIds = widget.riders
        .where((r) => r.isAvailable)
        .map((r) => r.id)
        .toSet();
  }

  @override
  Widget build(BuildContext context) {
    final count = _selectedIds.length;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Confirm Rider Availability',
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            'Auto-assignment limited to selected riders',
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 14),
          if (widget.riders.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: TestKeys.semantics(
                TestKeys.adminFlowRidersEmpty,
                EmptyStateCard(
                  key: TestKeys.adminFlowRidersEmpty,
                  icon: Icons.person_off_outlined,
                  title: 'No riders found',
                  message: 'Add rider accounts before generating batches.',
                ),
              ),
            )
          else
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.45,
              ),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: widget.riders.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final rider = widget.riders[index];
                  final isSelected = _selectedIds.contains(rider.id);
                  final statusColor = rider.status == 'available'
                      ? AppColors.teal
                      : rider.status == 'on_route'
                      ? AppColors.amber
                      : AppColors.textTertiary;
                  final statusLabel = rider.status == 'available'
                      ? 'Available'
                      : rider.status == 'on_route'
                      ? 'On Route'
                      : 'Offline';
                  return TestKeys.semantics(
                    TestKeys.adminFlowRiderOption(rider.id),
                    CheckboxListTile(
                      key: TestKeys.adminFlowRiderOption(rider.id),
                      value: isSelected,
                      onChanged: (v) => setState(() {
                        if (v == true) {
                          _selectedIds.add(rider.id);
                        } else {
                          _selectedIds.remove(rider.id);
                        }
                      }),
                      title: Text(
                        rider.fullName,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        statusLabel,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: statusColor,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      activeColor: AppColors.primary,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.trailing,
                    ),
                  );
                },
              ),
            ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: TestKeys.semantics(
              TestKeys.adminFlowRiderPickSubmit,
              ElevatedButton(
                key: TestKeys.adminFlowRiderPickSubmit,
                onPressed: count > 0
                    ? () => Navigator.of(context).pop(_selectedIds.toList())
                    : null,
                child: Text(
                  count == 0
                      ? 'Select at least one rider to continue'
                      : 'Continue with $count rider${count == 1 ? '' : 's'}',
                ),
              ),
            ),
          ),
        ],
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
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Colors.white70,
                height: 1.35,
              ),
            ),
            const Spacer(),
            if (orderedStops.isNotEmpty)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: orderedStops.take(5).toList().asMap().entries.map((
                  entry,
                ) {
                  final stop = entry.value;
                  final isPickup = stop.type == 'pickup';
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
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
            Text('Assign Rider', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 6),
            Text(
              'Choose a rider for ${widget.batch.displayCode}.',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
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
                  return TestKeys.semantics(
                    TestKeys.adminFlowRiderOption(rider.id),
                    InkWell(
                      key: TestKeys.adminFlowRiderOption(rider.id),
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
                                  const SizedBox(height: 4),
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
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 16),
            TestKeys.semantics(
              TestKeys.adminFlowUseRider,
              ElevatedButton(
                key: TestKeys.adminFlowUseRider,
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
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                assignment.riderName,
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(color: AppColors.textSecondary),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '${assignment.stopCount} stops',
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(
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
                  child: TestKeys.semantics(
                    TestKeys.adminFlowDialogCancel,
                    OutlinedButton(
                      key: TestKeys.adminFlowDialogCancel,
                      onPressed: () => Navigator.of(context).pop(false),
                      child: const Text('Cancel'),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TestKeys.semantics(
                    TestKeys.adminFlowDialogConfirm,
                    ElevatedButton(
                      key: TestKeys.adminFlowDialogConfirm,
                      onPressed: () => Navigator.of(context).pop(true),
                      child: const Text('Confirm'),
                    ),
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
  const _SuggestedRider({required this.rider, required this.matchPercentage});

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

String _pluralize(int count, String singular) {
  final word = count == 1
      ? singular
      : (singular == 'delivery' ? 'deliveries' : '${singular}s');
  return word[0].toUpperCase() + word.substring(1);
}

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

String _dateKey(DateTime date) => philippineDateKey(date);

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
    final screenHeight = MediaQuery.sizeOf(context).height;
    final bottomPadding = MediaQuery.viewInsetsOf(context).bottom;

    final pending = widget.unassignedStops
        .where((s) => !_assignedIds.contains(s.id))
        .toList();

    return Container(
      height: screenHeight * 0.72,
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Drag handle
          Center(
            child: Container(
              width: 32,
              height: 4,
              margin: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
            child: Text(
              'Unassigned Stops (${pending.length})',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
            child: Text(
              'These stops have no batch yet. Assign each one to a batch.',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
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
                : SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                    child: Column(
                      children: [
                        for (
                          var index = 0;
                          index < pending.length;
                          index++
                        ) ...[
                          _UnassignedStopCard(
                            stop: pending[index],
                            reviewBatches: widget.reviewBatches,
                            selectedBatchId: _pickedBatchId[pending[index].id],
                            isAssigning: _assigningIds.contains(
                              pending[index].id,
                            ),
                            onBatchSelected: (batchId) => setState(
                              () => _pickedBatchId[pending[index].id] = batchId,
                            ),
                            onAssign: () => _assign(pending[index]),
                          ),
                          if (index != pending.length - 1)
                            const SizedBox(height: 10),
                        ],
                      ],
                    ),
                  ),
          ),
          const Divider(height: 1),
          Padding(
            padding: EdgeInsets.fromLTRB(20, 12, 20, bottomPadding + 24),
            child: SizedBox(
              width: double.infinity,
              child: TestKeys.semantics(
                TestKeys.adminFlowDone,
                ElevatedButton(
                  key: TestKeys.adminFlowDone,
                  onPressed: () => Navigator.of(context).pop(_assignedIds),
                  child: const Text('Done'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _assign(BatchStopDetail stop) async {
    final batchId = _pickedBatchId[stop.id];
    if (batchId == null) return;
    setState(() => _assigningIds.add(stop.id));
    try {
      await ref
          .read(backendRepositoryProvider)
          .moveStop(widget.accessToken, stop.id, targetBatchId: batchId);
      setState(() => _assignedIds.add(stop.id));
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Could not assign stop: ${describeError(ref, error)}',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _assigningIds.remove(stop.id));
    }
  }
}

// ignore: unused_element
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
    final displayCode =
        (stop.referenceCode != null && stop.referenceCode!.trim().isNotEmpty)
        ? stop.referenceCode!
        : stop.id;
    final displayAddress = address.trim().isNotEmpty
        ? address
        : 'Address unavailable';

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
              Expanded(
                child: Text(
                  displayCode,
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
            displayAddress,
            style: Theme.of(context).textTheme.bodyMedium,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          if (stop.contactName.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              stop.contactName,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
            ),
          ],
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
                child: TestKeys.semantics(
                  TestKeys.adminFlowAssignSubmit,
                  ElevatedButton(
                    key: TestKeys.adminFlowAssignSubmit,
                    onPressed: selectedBatchId != null && !isAssigning
                        ? onAssign
                        : null,
                    child: isAssigning
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Assign'),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _UnassignedStopCard extends StatelessWidget {
  const _UnassignedStopCard({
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
    final displayCode =
        (stop.referenceCode != null && stop.referenceCode!.trim().isNotEmpty)
        ? stop.referenceCode!
        : stop.id;
    final displayAddress = address.trim().isNotEmpty
        ? address
        : 'Address unavailable';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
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
              Expanded(
                child: Text(
                  displayCode,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(displayAddress, style: Theme.of(context).textTheme.bodyMedium),
          if (stop.contactName.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              stop.contactName,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
            ),
          ],
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: selectedBatchId,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Assign to batch',
              hintText: 'Select batch',
            ),
            items: reviewBatches.map((batch) {
              return DropdownMenuItem<String>(
                value: batch.id,
                child: Text(
                  '${batch.displayCode} - ${batch.stopCount} stops',
                  overflow: TextOverflow.ellipsis,
                ),
              );
            }).toList(),
            onChanged: onBatchSelected,
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: SizedBox(
              height: 38,
              child: TestKeys.semantics(
                TestKeys.adminFlowAssignConfirm(stop.id),
                ElevatedButton(
                  key: TestKeys.adminFlowAssignConfirm(stop.id),
                  onPressed: selectedBatchId != null && !isAssigning
                      ? onAssign
                      : null,
                  child: isAssigning
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Assign'),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DrivingMotorcycle extends StatefulWidget {
  const _DrivingMotorcycle();

  @override
  State<_DrivingMotorcycle> createState() => _DrivingMotorcycleState();
}

class _DrivingMotorcycleState extends State<_DrivingMotorcycle>
    with TickerProviderStateMixin {
  late final AnimationController _bobController;
  late final AnimationController _tiltController;
  late final AnimationController _dustController;
  late final Animation<double> _bobAnimation;
  late final Animation<double> _tiltAnimation;

  @override
  void initState() {
    super.initState();
    _bobController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    )..repeat(reverse: true);
    _bobAnimation = Tween<double>(
      begin: 0,
      end: -5,
    ).animate(CurvedAnimation(parent: _bobController, curve: Curves.easeInOut));

    _tiltController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    )..repeat(reverse: true);
    _tiltAnimation = Tween<double>(begin: -0.04, end: 0.04).animate(
      CurvedAnimation(parent: _tiltController, curve: Curves.easeInOut),
    );

    _dustController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    )..repeat();
  }

  @override
  void dispose() {
    _bobController.dispose();
    _tiltController.dispose();
    _dustController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 120,
      height: 80,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          AnimatedBuilder(
            animation: _dustController,
            builder: (context, _) {
              return Positioned(
                bottom: 8,
                left: 8,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: List.generate(3, (i) {
                    final delay = i * 0.3;
                    final t = (_dustController.value + delay) % 1.0;
                    return Padding(
                      padding: EdgeInsets.only(right: 4.0 + i * 2),
                      child: Opacity(
                        opacity: (1.0 - t) * 0.5,
                        child: Transform.translate(
                          offset: Offset(-t * 20, 0),
                          child: Container(
                            width: 6 + i * 2,
                            height: 6 + i * 2,
                            decoration: BoxDecoration(
                              color: AppColors.borderStrong,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              );
            },
          ),
          AnimatedBuilder(
            animation: Listenable.merge([_bobController, _tiltController]),
            builder: (context, child) {
              return Transform.translate(
                offset: Offset(0, _bobAnimation.value),
                child: Transform.rotate(
                  angle: _tiltAnimation.value,
                  child: child,
                ),
              );
            },
            child: const Icon(
              Icons.electric_moped_rounded,
              size: 56,
              color: AppColors.primary,
            ),
          ),
          Positioned(
            bottom: 4,
            child: Container(
              width: 50,
              height: 3,
              decoration: BoxDecoration(
                color: AppColors.borderStrong,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
