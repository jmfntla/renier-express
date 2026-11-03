import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../config/design_tokens.dart';
import '../../config/maps_config.dart';
import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../utils/error_messages.dart';
import '../../utils/launcher_utils.dart';
import '../../utils/philippine_time.dart';
import '../../utils/sms_templates.dart';
import '../../utils/status_palette.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/map_fullscreen_page.dart';

class DeliveryExecutionScreen extends ConsumerStatefulWidget {
  const DeliveryExecutionScreen({
    required this.orderId,
    required this.stopId,
    super.key,
    this.routeStop,
  });

  final String orderId;
  final String stopId;
  final RouteStop? routeStop;

  @override
  ConsumerState<DeliveryExecutionScreen> createState() =>
      _DeliveryExecutionScreenState();
}

class _DeliveryExecutionScreenState
    extends ConsumerState<DeliveryExecutionScreen> {
  final _remarksController = TextEditingController();
  late Future<BookingDetail> _detailFuture;
  List<RouteStop> _batchStops = const [];
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _detailFuture = _load();
    _loadBatchStops();
  }

  Future<void> _loadBatchStops() async {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) return;
    try {
      final allStops = await ref
          .read(backendRepositoryProvider)
          .riderTodayRoute(token);
      if (!mounted) return;
      final batchId = widget.routeStop?.batchId;
      setState(() {
        _batchStops = batchId == null
            ? allStops
            : allStops.where((s) => s.batchId == batchId).toList();
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _remarksController.dispose();
    super.dispose();
  }

  Future<BookingDetail> _load({bool forceRefresh = false}) {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return Future.error('You need to sign in again.');
    }
    return ref
        .read(backendRepositoryProvider)
        .bookingDetail(token, widget.orderId, forceRefresh: forceRefresh);
  }

  Future<void> _refresh() async {
    final future = _load(forceRefresh: true);
    if (!mounted) {
      return;
    }
    setState(() {
      _detailFuture = future;
    });
    await future;
  }

  Future<void> _handleAction(BookingDetail detail, String action) async {
    if (action == 'submit_pop') {
      final didComplete = await context.push<bool>(
        '/rider/pickup-proof/${detail.id}/${widget.stopId}',
        extra: widget.routeStop,
      );
      if (!mounted) return;
      if (didComplete == true) {
        Navigator.of(context).pop(true);
        return;
      }
      await _refresh();
      return;
    }

    if (action == 'submit_pod') {
      final didComplete = await context.push<bool>(
        '/rider/pod/${detail.id}/${widget.stopId}',
        extra: widget.routeStop,
      );
      if (!mounted) return;
      if (didComplete == true) {
        Navigator.of(context).pop(true);
        return;
      }
      await _refresh();
      return;
    }

    final confirmed = await showAppConfirmationDialog(
      context: context,
      title: _confirmationTitle(action),
      message: _confirmationMessage(action),
      confirmLabel: _labelForAction(action),
    );
    if (!confirmed || !mounted) {
      return;
    }

    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      await ref
          .read(backendRepositoryProvider)
          .updateOrderStatus(
            token,
            detail.id,
            toStatus: action,
            remarks: _remarksController.text,
          );

      if (!mounted) {
        return;
      }

      showSuccessSnackBar(
        context,
        'Updated ${detail.referenceCode} to ${formatStatusLabel(action)}.',
      );
      _remarksController.clear();

      if (action == 'picked_up' || action == 'arrived_at_hub') {
        Navigator.of(context).pop(true);
        return;
      }

      await _refresh();
    } catch (error) {
      if (!mounted) {
        return;
      }
      showErrorSnackBar(context, describeError(ref, error));
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  String _confirmationTitle(String action) {
    switch (action) {
      case 'out_for_pickup':
        return 'Mark out for pickup?';
      case 'picked_up':
        return 'Mark pickup complete?';
      case 'in_transit':
        return 'Mark in transit?';
      case 'arrived_at_hub':
        return 'Mark as arrived at hub?';
      case 'out_for_delivery':
        return 'Start final delivery leg?';
      case 'failed_attempt':
        return 'Mark delivery failed?';
      case 'rescheduled':
        return 'Reschedule this delivery?';
      default:
        return 'Update delivery status?';
    }
  }

  String _confirmationMessage(String action) {
    switch (action) {
      case 'out_for_pickup':
        return 'This notifies the sender that you are on the way to pick up the parcel. Please have it ready.';
      case 'picked_up':
        return 'This confirms the package has been picked up from the sender and will automatically mark it as in transit.';
      case 'arrived_at_hub':
        return 'This confirms the package has been delivered to the assigned hub.';
      case 'out_for_delivery':
        return 'This updates the stop to out for delivery and prepares the POD step.';
      case 'failed_attempt':
        return 'Use this when delivery could not be completed at the destination.';
      case 'rescheduled':
        return 'Use this after a failed attempt to send the delivery back into the schedule.';
      default:
        return 'This status update will be saved immediately.';
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppShell(
      child: FutureBuilder<BookingDetail>(
        future: _detailFuture,
        builder: (context, snapshot) {
          final detail = snapshot.data;
          return Column(
            children: [
              CenteredTitleBar(
                title: _screenTitle(),
                leading: TestKeys.semantics(
                  TestKeys.riderExecBack,
                  IconButton(
                    key: TestKeys.riderExecBack,
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 18,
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
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                        child:
                            snapshot.connectionState == ConnectionState.waiting
                            ? const Padding(
                                padding: EdgeInsets.symmetric(vertical: 48),
                                child: Center(
                                  child: CircularProgressIndicator(),
                                ),
                              )
                            : snapshot.hasError
                            ? TestKeys.semantics(
                                TestKeys.riderExecError,
                                EmptyStateCard(
                                  key: TestKeys.riderExecError,
                                  icon: Icons.error_outline_rounded,
                                  title: 'Unable to load stop',
                                  message: describeError(ref, snapshot.error),
                                ),
                              )
                            : detail == null
                            ? TestKeys.semantics(
                                TestKeys.riderExecNotFound,
                                const EmptyStateCard(
                                  key: TestKeys.riderExecNotFound,
                                  icon: Icons.route_rounded,
                                  title: 'Stop not found',
                                  message:
                                      'The selected stop could not be loaded.',
                                ),
                              )
                            : _buildContent(context, detail),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildContent(BuildContext context, BookingDetail detail) {
    final sequenceBlock = _sequenceBlockReason();
    final primaryAction = _primaryAction(detail.status, _currentStopType);
    final secondaryAction = _secondaryAction(detail.status, _currentStopType);
    final pickupLatLng =
        _hasValidCoordinates(detail.pickupLatitude, detail.pickupLongitude)
        ? LatLng(detail.pickupLatitude, detail.pickupLongitude)
        : null;
    final deliveryLatLng =
        _hasValidCoordinates(detail.dropoffLatitude, detail.dropoffLongitude)
        ? LatLng(detail.dropoffLatitude, detail.dropoffLongitude)
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          detail.referenceCode,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: AppColors.textTertiary,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        _RouteHeroMap(
          pickupLatLng: pickupLatLng,
          deliveryLatLng: deliveryLatLng,
          isDeliveryStop: _currentStopType == 'DELIVERY',
          sequence: widget.routeStop?.sequence,
        ),
        const SizedBox(height: 16),
        Center(
          child: Column(
            children: [
              Text(
                'Order status',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: AppColors.textTertiary),
              ),
              const SizedBox(height: 4),
              InfoPill(
                label: formatStatusLabel(detail.status),
                backgroundColor: statusStyleFor(detail.status).background,
                foregroundColor: statusStyleFor(detail.status).foreground,
                icon: statusStyleFor(detail.status).icon,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        // Scoped to this stop, not to the order. Leading with "Delivered To"
        // stated a delivery on a screen titled "Pickup 1" for a parcel that
        // had not been collected yet.
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SectionHeader(title: 'This ${_stopKind.title} Stop'),
              const SizedBox(height: 10),
              _ExecutionInfoLine(
                label: _stopKind.contactRole,
                value: _stopContactName(detail),
              ),
              if (_stopContactNumber(detail).isNotEmpty)
                _ExecutionInfoLine(
                  label: '${_stopKind.contactRole} contact',
                  value: _stopContactNumber(detail),
                ),
              _ExecutionInfoLine(
                label: _stopKind.counterpartRole,
                value: _counterpartName(detail),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        TestKeys.semantics(
          TestKeys.riderStopInfo('Pickup'),
          _StopInfoCard(
            key: TestKeys.riderStopInfo('Pickup'),
            title: 'Pickup',
            address: detail.pickupAddress,
            personLabel: 'Sender',
            personName: detail.pickupContactName ?? 'Pickup contact',
            contactNumber: detail.pickupContactNumber,
            actionLabel: 'Pickup stop',
            scheduleLabel: 'Pickup date',
            scheduleValue: _formatCalendarDate(detail.pickupDate),
            tint: _currentStopType == 'PICKUP'
                ? AppColors.primaryTint
                : Colors.white,
            accent: AppColors.primary,
            latitude: pickupLatLng?.latitude,
            longitude: pickupLatLng?.longitude,
            riderName: ref.read(sessionProvider)?.fullName ?? 'Your rider',
            referenceCode: detail.referenceCode,
          ),
        ),
        const SizedBox(height: 12),
        TestKeys.semantics(
          TestKeys.riderStopInfo('Delivery'),
          _StopInfoCard(
            key: TestKeys.riderStopInfo('Delivery'),
            title: 'Delivery',
            address: detail.dropoffAddress,
            personLabel: 'Recipient',
            personName: detail.deliveryContactName ?? detail.recipientName,
            contactNumber:
                detail.deliveryContactNumber ?? detail.recipientContact,
            actionLabel: 'Delivery stop',
            scheduleLabel: 'Delivery date',
            scheduleValue: _formatCalendarDate(detail.deliveryDate),
            tint: _currentStopType == 'DELIVERY'
                ? const Color(0xFFFFF1F2)
                : Colors.white,
            accent: const Color(0xFFD9465A),
            latitude: deliveryLatLng?.latitude,
            longitude: deliveryLatLng?.longitude,
            riderName: ref.read(sessionProvider)?.fullName ?? 'Your rider',
            referenceCode: detail.referenceCode,
            senderName: detail.pickupContactName ?? detail.orderedByName,
            codAmount: (detail.totalCollectionAmount ?? 0) > 0
                ? detail.totalCollectionAmount
                : null,
          ),
        ),
        const SizedBox(height: 12),
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionHeader(title: 'Item'),
              const SizedBox(height: 10),
              Text(
                detail.itemDescription,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              // The handling flags sit directly under the description and
              // above everything else on this card: they change how the rider
              // picks the parcel up, so they have to be read before the
              // parcel is in the bag, not after.
              if (detail.handling.hasAnyFlag) ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final flag in detail.handling.flagLabels)
                      _HandlingBadge(label: flag),
                  ],
                ),
              ],
              if (detail.handling.hasDimensions ||
                  detail.handling.weightKg != null) ...[
                const SizedBox(height: 8),
                Text(
                  [
                    ?detail.handling.dimensionsLabel,
                    ?detail.handling.weightLabel,
                  ].join('  -  '),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
              if (detail.handling.notes != null) ...[
                const SizedBox(height: 6),
                Text(
                  detail.handling.notes!,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.textPrimary,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ],
              const SizedBox(height: 6),
              Text(
                'Delivery preference: ${_deliveryPreference(detail)}',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        if ((detail.totalCollectionAmount ?? 0) > 0) ...[
          const SizedBox(height: 12),
          SurfaceCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionHeader(title: 'Cash to Collect'),
                const SizedBox(height: 10),
                _ExecutionInfoLine(
                  label: 'Item amount',
                  value: _formatPhp(detail.codAmount ?? 0),
                ),
                _ExecutionInfoLine(
                  label: 'Delivery fee',
                  value: _formatPhp(detail.deliveryFeeAmount ?? 0),
                ),
                _ExecutionInfoLine(
                  label: 'Total due from recipient',
                  value: _formatPhp(detail.totalCollectionAmount ?? 0),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionHeader(title: 'Reference Code'),
              const SizedBox(height: 10),
              Text(
                detail.referenceCode,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionHeader(title: 'Status History'),
              const SizedBox(height: 12),
              if (detail.history.isEmpty)
                const Text('No status history yet.')
              else
                ...detail.history.reversed.map(
                  (entry) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _StatusHistoryRow(
                      entry: entry,
                      displayLabel: _resolveHistoryLabel(entry, detail.history),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionHeader(title: 'Update Status'),
              const SizedBox(height: 12),
              if (sequenceBlock != null) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.amberTint,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.amber),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.lock_outline_rounded,
                        size: 18,
                        color: AppColors.amber,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          sequenceBlock,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: AppColors.amber),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              TestKeys.semantics(
                TestKeys.riderRemarks,
                TextField(
                  key: TestKeys.riderRemarks,
                  controller: _remarksController,
                  maxLines: 3,
                  decoration: InputDecoration(
                    hintText: _currentStopType == 'DELIVERY'
                        ? 'Add a rider note for this delivery stop'
                        : 'Add a pickup or transit note',
                  ),
                ),
              ),
              const SizedBox(height: 14),
              if (primaryAction != null)
                SizedBox(
                  width: double.infinity,
                  child: TestKeys.semantics(
                    TestKeys.riderPrimaryAction,
                    ElevatedButton(
                      key: TestKeys.riderPrimaryAction,
                      onPressed: _isSubmitting || sequenceBlock != null
                          ? null
                          : () => _handleAction(detail, primaryAction),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryAction == 'submit_pod'
                            ? AppColors.accent
                            : AppColors.primary,
                        minimumSize: const Size.fromHeight(50),
                      ),
                      child: Text(
                        _isSubmitting
                            ? 'Saving...'
                            : _labelForAction(primaryAction),
                      ),
                    ),
                  ),
                )
              else
                _IdleStopNotice(
                  reason: _idleReason(detail.status)!,
                  kind: _stopKind,
                  orderStatus: detail.status,
                ),
              if (secondaryAction != null) ...[
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: TestKeys.semantics(
                    TestKeys.riderSecondaryAction,
                    OutlinedButton(
                      key: TestKeys.riderSecondaryAction,
                      onPressed: _isSubmitting || sequenceBlock != null
                          ? null
                          : () => _handleAction(detail, secondaryAction),
                      child: Text(_labelForAction(secondaryAction)),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  String get _currentStopType => widget.routeStop?.type ?? 'DELIVERY';

  StopKind get _stopKind => StopKind.parse(_currentStopType);

  /// Who the rider meets at *this* stop: the sender on a pickup stop, the
  /// recipient on a delivery stop.
  String _stopContactName(BookingDetail detail) {
    final fromStop = widget.routeStop?.contactName.trim();
    if (fromStop != null && fromStop.isNotEmpty) {
      return fromStop;
    }
    final fallback = _stopKind.isPickup
        ? (detail.pickupContactName ?? detail.orderedByName)
        : (detail.deliveryContactName ?? detail.recipientName);
    return (fallback ?? '').trim().isEmpty ? '-' : fallback!.trim();
  }

  String _stopContactNumber(BookingDetail detail) {
    final fromStop = widget.routeStop?.contactNumber?.trim();
    if (fromStop != null && fromStop.isNotEmpty) {
      return fromStop;
    }
    final fallback = _stopKind.isPickup
        ? detail.pickupContactNumber
        : (detail.deliveryContactNumber ?? detail.recipientContact);
    return (fallback ?? '').trim();
  }

  /// The other end of the order, shown as context.
  String _counterpartName(BookingDetail detail) {
    final fallback = _stopKind.isPickup
        ? (detail.deliveryContactName ?? detail.recipientName)
        : (detail.pickupContactName ?? detail.orderedByName);
    return (fallback ?? '').trim().isEmpty ? '-' : fallback!.trim();
  }

  String _screenTitle() {
    final sequence = widget.routeStop?.sequence;
    return sequence == null ? _stopKind.title : '${_stopKind.title} $sequence';
  }

  String _deliveryPreference(BookingDetail detail) {
    final window = detail.timeWindowPreference?.trim();
    if (window != null && window.isNotEmpty) {
      return formatStatusLabel(window);
    }
    return 'Standard';
  }

  String _formatCalendarDate(String raw) {
    return formatPhilippineRaw(raw, 'MMM d, yyyy');
  }

  String _formatPhp(double amount) => 'PHP ${amount.toStringAsFixed(2)}';

  bool _hasEarlierIncompleteStops() {
    final currentSequence = widget.routeStop?.sequence;
    if (currentSequence == null || _batchStops.isEmpty) return false;
    return _batchStops.any(
      (s) => s.sequence < currentSequence && !s.isCompleted,
    );
  }

  String? _sequenceBlockReason() {
    if (!_hasEarlierIncompleteStops()) return null;
    return 'Complete earlier stops in sequence first.';
  }

  // The action map lives in app_models.dart so the route card offers exactly
  // the action this screen will perform.
  String? _primaryAction(String status, String stopType) =>
      riderPrimaryAction(StopKind.parse(stopType), status);

  String? _secondaryAction(String status, String stopType) =>
      riderSecondaryAction(StopKind.parse(stopType), status);

  /// Why this stop has no action, for the cases where [_primaryAction] is
  /// null. A pickup stop whose order has already advanced past pickup used to
  /// land here reading "No further rider action is available right now",
  /// which is what made the Continue Pickup call to action a dead end (F40).
  RiderStopIdleReason? _idleReason(String status) => riderStopIdleReason(
    kind: _stopKind,
    orderStatus: status,
    isStopCompleted: widget.routeStop?.isCompleted ?? false,
  );

  String _labelForAction(String action) => riderActionLabel(action);
}

/// Stands in for the action button when a stop has none, saying which of the
/// four idle situations this is instead of one flat sentence for all of them.
class _IdleStopNotice extends StatelessWidget {
  const _IdleStopNotice({
    required this.reason,
    required this.kind,
    required this.orderStatus,
  });

  final RiderStopIdleReason reason;
  final StopKind kind;
  final String orderStatus;

  /// Settled work reads teal, waiting reads amber, and a closed order is
  /// neutral -- the same tones the rest of the rider screens use for those
  /// three states.
  (Color, Color, IconData) get _tone {
    switch (reason) {
      case RiderStopIdleReason.stopCompleted:
      case RiderStopIdleReason.legOvertaken:
        return (
          AppColors.accent,
          AppColors.accentTint,
          Icons.check_circle_outline_rounded,
        );
      case RiderStopIdleReason.orderClosed:
        return (
          AppColors.textSecondary,
          AppColors.surfaceAlt,
          Icons.inventory_2_outlined,
        );
      case RiderStopIdleReason.notYetReached:
        return (AppColors.amber, AppColors.amberTint, Icons.schedule_rounded);
    }
  }

  @override
  Widget build(BuildContext context) {
    final (foreground, background, icon) = _tone;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: foreground),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: foreground),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              riderStopIdleMessage(reason, kind, orderStatus),
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: foreground),
            ),
          ),
        ],
      ),
    );
  }
}

class _RouteHeroMap extends StatefulWidget {
  const _RouteHeroMap({
    required this.pickupLatLng,
    required this.deliveryLatLng,
    required this.isDeliveryStop,
    this.sequence,
  });

  final LatLng? pickupLatLng;
  final LatLng? deliveryLatLng;
  final bool isDeliveryStop;
  final int? sequence;

  @override
  State<_RouteHeroMap> createState() => _RouteHeroMapState();
}

class _RouteHeroMapState extends State<_RouteHeroMap> {
  GoogleMapController? _controller;
  CameraPosition? _currentCameraPosition;

  LatLng get _anchor => widget.isDeliveryStop
      ? (widget.deliveryLatLng ?? widget.pickupLatLng!)
      : (widget.pickupLatLng ?? widget.deliveryLatLng!);

  Set<Marker> get _markers => {
    if (widget.pickupLatLng != null)
      Marker(
        markerId: const MarkerId('pickup'),
        position: widget.pickupLatLng!,
        infoWindow: const InfoWindow(title: 'Pickup'),
        icon: BitmapDescriptor.defaultMarkerWithHue(
          widget.isDeliveryStop
              ? BitmapDescriptor.hueRose
              : BitmapDescriptor.hueRed,
        ),
      ),
    if (widget.deliveryLatLng != null)
      Marker(
        markerId: const MarkerId('delivery'),
        position: widget.deliveryLatLng!,
        infoWindow: const InfoWindow(title: 'Delivery'),
        icon: BitmapDescriptor.defaultMarkerWithHue(
          widget.isDeliveryStop
              ? BitmapDescriptor.hueRed
              : BitmapDescriptor.hueAzure,
        ),
      ),
  };

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  void _openFullscreen() {
    final camera =
        _currentCameraPosition ?? CameraPosition(target: _anchor, zoom: 12.2);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MapFullscreenPage(
          title: widget.isDeliveryStop ? 'Delivery Stop' : 'Pickup Stop',
          markers: _markers,
          initialCamera: camera,
          mapsTarget: _anchor,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!MapsConfig.isConfigured ||
        (widget.pickupLatLng == null && widget.deliveryLatLng == null)) {
      return _RouteHeroFallback(sequence: widget.sequence);
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        height: 250,
        child: Stack(
          children: [
            GoogleMap(
              initialCameraPosition: CameraPosition(
                target: _anchor,
                zoom: 12.2,
              ),
              markers: _markers,
              myLocationButtonEnabled: false,
              zoomControlsEnabled: false,
              mapToolbarEnabled: false,
              onCameraMove: (pos) => _currentCameraPosition = pos,
              onMapCreated: (c) => _controller = c,
            ),
            Positioned(
              top: 8,
              right: 8,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TestKeys.semantics(
                    TestKeys.riderExecMapFullscreen,
                    MapControlButton(
                      key: TestKeys.riderExecMapFullscreen,
                      icon: Icons.fullscreen_rounded,
                      onTap: _openFullscreen,
                      tooltip: 'Fullscreen',
                    ),
                  ),
                  const SizedBox(width: 6),
                  TestKeys.semantics(
                    TestKeys.riderExecMapOpen,
                    MapControlButton(
                      key: TestKeys.riderExecMapOpen,
                      icon: Icons.open_in_new_rounded,
                      onTap: () => launchMapsLocation(
                        _anchor.latitude,
                        _anchor.longitude,
                      ),
                      tooltip: 'Open in Maps',
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              right: 8,
              bottom: 8,
              child: Column(
                children: [
                  TestKeys.semantics(
                    TestKeys.riderExecMapZoomIn,
                    MapControlButton(
                      key: TestKeys.riderExecMapZoomIn,
                      icon: Icons.add_rounded,
                      onTap: () =>
                          _controller?.animateCamera(CameraUpdate.zoomIn()),
                      tooltip: 'Zoom in',
                    ),
                  ),
                  const SizedBox(height: 6),
                  TestKeys.semantics(
                    TestKeys.riderExecMapZoomOut,
                    MapControlButton(
                      key: TestKeys.riderExecMapZoomOut,
                      icon: Icons.remove_rounded,
                      onTap: () =>
                          _controller?.animateCamera(CameraUpdate.zoomOut()),
                      tooltip: 'Zoom out',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExecutionInfoLine extends StatelessWidget {
  const _ExecutionInfoLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 4),
          Text(value, style: Theme.of(context).textTheme.titleMedium),
        ],
      ),
    );
  }
}

class _RouteHeroFallback extends StatelessWidget {
  const _RouteHeroFallback({this.sequence});

  final int? sequence;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 250,
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        gradient: const LinearGradient(
          colors: [Color(0xFF1F3559), Color(0xFF4B5E80)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      child: Stack(
        children: [
          Positioned.fill(child: CustomPaint(painter: _MapGridPainter())),
          const Positioned(
            left: 18,
            bottom: 36,
            child: Text(
              'Manila',
              style: TextStyle(
                color: Colors.white70,
                fontSize: 56,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Positioned(
            top: 28,
            left: 0,
            right: 0,
            child: Center(
              child: CircleAvatar(
                radius: 18,
                backgroundColor: const Color(0xFFD9465A),
                child: Text(
                  '${sequence ?? 1}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ),
          const Positioned(
            bottom: 70,
            right: 80,
            child: CircleAvatar(radius: 10, backgroundColor: Color(0xFF2C7DFF)),
          ),
        ],
      ),
    );
  }
}

class _MapGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.12)
      ..strokeWidth = 1;

    for (var row = 1; row < 6; row++) {
      final dy = size.height * row / 6;
      canvas.drawLine(Offset(0, dy), Offset(size.width, dy), paint);
    }
    for (var col = 1; col < 6; col++) {
      final dx = size.width * col / 6;
      canvas.drawLine(Offset(dx, 0), Offset(dx, size.height), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _StatusHistoryRow extends StatelessWidget {
  const _StatusHistoryRow({required this.entry, required this.displayLabel});

  final BookingHistoryEntry entry;
  final String displayLabel;

  @override
  Widget build(BuildContext context) {
    final createdAt = DateTime.tryParse(entry.createdAt) == null
        ? entry.createdAt
        : formatPhilippineRaw(entry.createdAt, 'MMM d, h:mm a');
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 10,
          height: 10,
          margin: const EdgeInsets.only(top: 6),
          decoration: const BoxDecoration(
            color: AppColors.accent,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                displayLabel,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 2),
              Text(createdAt, style: Theme.of(context).textTheme.bodySmall),
              if (entry.remarks != null &&
                  entry.remarks!.trim().isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(entry.remarks!),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _StopInfoCard extends StatelessWidget {
  const _StopInfoCard({
    super.key,
    required this.title,
    required this.address,
    required this.personLabel,
    required this.personName,
    required this.actionLabel,
    required this.scheduleLabel,
    required this.scheduleValue,
    required this.tint,
    required this.accent,
    required this.riderName,
    required this.referenceCode,
    this.contactNumber,
    this.latitude,
    this.longitude,
    this.senderName,
    this.codAmount,
  });

  final String title;
  final String address;
  final String personLabel;
  final String personName;
  final String? contactNumber;
  final String actionLabel;
  final String scheduleLabel;
  final String scheduleValue;
  final Color tint;
  final Color accent;
  final double? latitude;
  final double? longitude;
  final String riderName;
  final String referenceCode;
  final String? senderName;
  final double? codAmount;

  /// Opens the rider's own SMS app on a prefilled message. If the handset has
  /// nothing registered for `sms:`, say so — the old code swallowed that and
  /// the button just appeared dead.
  Future<void> _messageContact(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final opened = await launchSms(contactNumber!, body: _buildSmsBody());
    if (!opened) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('No messaging app is available on this device.'),
        ),
      );
    }
  }

  String _buildSmsBody() => buildRiderSmsBody(
    title: title,
    personName: personName,
    riderName: riderName,
    referenceCode: referenceCode,
    address: address,
    senderName: senderName,
    codAmount: codAmount,
  );

  @override
  Widget build(BuildContext context) {
    return SurfaceCard(
      tint: tint,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title.toUpperCase(),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.textTertiary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(address, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(
            '$scheduleLabel: $scheduleValue',
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 4),
          Text(
            '$personLabel: $personName${contactNumber == null || contactNumber!.trim().isEmpty ? '' : '  •  $contactNumber'}',
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 10),
          GestureDetector(
            onTap: () {
              if (latitude != null && longitude != null) {
                launchMapsLocation(latitude!, longitude!);
              } else {
                launchMapsAddress(address);
              }
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: accent),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    actionLabel,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: accent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(Icons.open_in_new_rounded, size: 16, color: accent),
                ],
              ),
            ),
          ),
          if (contactNumber != null && contactNumber!.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TestKeys.semantics(
                    TestKeys.riderExecCall(title.toLowerCase()),
                    OutlinedButton.icon(
                      key: TestKeys.riderExecCall(title.toLowerCase()),
                      onPressed: () => launchCall(contactNumber!),
                      icon: const Icon(Icons.phone_rounded, size: 16),
                      label: const Text('Call'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: accent,
                        side: BorderSide(color: accent.withValues(alpha: 0.5)),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TestKeys.semantics(
                    TestKeys.riderExecMessage(title.toLowerCase()),
                    OutlinedButton.icon(
                      key: TestKeys.riderExecMessage(title.toLowerCase()),
                      onPressed: () => _messageContact(context),
                      icon: const Icon(Icons.message_rounded, size: 16),
                      label: const Text('Message'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: accent,
                        side: BorderSide(color: accent.withValues(alpha: 0.5)),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

bool _hasValidCoordinates(double latitude, double longitude) {
  return latitude.abs() > 0.0001 || longitude.abs() > 0.0001;
}

String _resolveHistoryLabel(
  BookingHistoryEntry entry,
  List<BookingHistoryEntry> history,
) {
  if (entry.toStatus == 'batched' || entry.toStatus == 'assigned') {
    final sorted = [...history]
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final idx = sorted.indexWhere((e) => identical(e, entry));
    final beforeThis = idx > 0
        ? sorted.sublist(0, idx)
        : <BookingHistoryEntry>[];
    final isDeliveryPhase = beforeThis.any((e) => e.toStatus == 'picked_up');
    final phase = isDeliveryPhase ? 'Delivery' : 'Pickup';
    final label = entry.toStatus == 'batched' ? 'Batched' : 'Assigned';
    return '$label ($phase)';
  }
  return formatStatusLabel(entry.toStatus);
}

/// One declared handling flag on the rider's item card.
///
/// Carries an icon as well as a colour: a rider reads this outdoors, in
/// sunlight, at a glance, and colour alone is not a message.
class _HandlingBadge extends StatelessWidget {
  const _HandlingBadge({required this.label});

  final String label;

  static const _icons = {
    'Fragile': Icons.warning_amber_rounded,
    'Perishable': Icons.icecream_outlined,
    'Keep upright': Icons.arrow_upward_rounded,
  };

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppStatusColors.warningTint,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: AppStatusColors.warning.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            _icons[label] ?? Icons.info_outline_rounded,
            size: 15,
            color: AppStatusColors.warning,
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: AppStatusColors.warning,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
