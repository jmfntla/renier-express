import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:go_router/go_router.dart';

import '../../config/design_tokens.dart';
import '../../config/maps_config.dart';
import '../../config/test_keys.dart';
import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../services/notification_routes.dart';
import '../../utils/date_display.dart';
import '../../utils/error_messages.dart';
import '../../utils/launcher_utils.dart';
import '../../utils/philippine_time.dart';
import '../../utils/simulated_clock.dart';
import '../../utils/status_palette.dart';
import '../../widgets/app_ui.dart';
import '../../widgets/live_refresh.dart';
import '../../widgets/map_fullscreen_page.dart';

bool canCancelBooking(UserRole? role, String status) {
  if (role == UserRole.member) {
    return const {'order_placed', 'confirmed'}.contains(status);
  }
  return const {
    'order_placed',
    'confirmed',
    'batched',
    'assigned',
  }.contains(status);
}

class BookingDetailScreen extends ConsumerStatefulWidget {
  const BookingDetailScreen({required this.bookingId, super.key});

  final String bookingId;

  @override
  ConsumerState<BookingDetailScreen> createState() =>
      _BookingDetailScreenState();
}

class _BookingDetailScreenState extends ConsumerState<BookingDetailScreen>
    with LiveRefreshMixin {
  late Future<BookingDetail> _detailFuture;
  bool _isCancelling = false;
  bool _isRescheduling = false;
  BookingDetail? _latestDetail;
  RiderLocationSnapshot? _latestRiderLocation;
  DeliveryTracking? _tracking;
  bool _isTrackingLoading = false;
  bool _isRefreshingDetail = false;
  bool _isRefreshingTracking = false;
  String? _trackingError;

  @override
  void initState() {
    super.initState();
    _detailFuture = _load();
    startLiveRefresh();
  }

  /// Live tracking has to keep pace with the rider, who reports a fix every
  /// [RiderLocationBroadcaster.broadcastInterval]. Everything else on this
  /// screen changes at human speed, so it rides the same tick.
  @override
  Duration get liveRefreshInterval => kLiveTrackingRefreshInterval;

  @override
  Future<void> onLiveRefresh() async {
    if (_isTerminalForCurrentDetail()) {
      // Delivered/cancelled bookings never change again — stop polling.
      stopLiveRefresh();
      return;
    }
    await _refreshLiveDeliveryState(silent: true);
  }

  Future<BookingDetail> _load({bool forceRefresh = false}) async {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      throw Exception('Missing access token');
    }

    final detail = await ref
        .read(backendRepositoryProvider)
        .bookingDetail(token, widget.bookingId, forceRefresh: forceRefresh);

    if (!mounted) {
      return detail;
    }

    _latestDetail = detail;
    _clearTrackingIfUnavailable(detail);
    if (_shouldPollTracking(detail)) {
      unawaited(_refreshTracking());
    }
    return detail;
  }

  Future<void> _refresh() async {
    final future = _load(forceRefresh: true);
    setState(() {
      _detailFuture = future;
    });
    await future;
  }

  Future<void> _refreshDetailSilently() async {
    if (_isRefreshingDetail) {
      return;
    }

    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return;
    }

    _isRefreshingDetail = true;
    try {
      final detail = await ref
          .read(backendRepositoryProvider)
          .bookingDetail(token, widget.bookingId, forceRefresh: true);
      if (!mounted) {
        return;
      }

      _latestDetail = detail;
      _clearTrackingIfUnavailable(detail);
      setState(() {
        _detailFuture = Future<BookingDetail>.value(detail);
      });
    } catch (_) {
      // Silent polling should never interrupt the detail screen.
    } finally {
      _isRefreshingDetail = false;
    }
  }

  /// [silent] is used by the background poll: it skips the progress bar and
  /// leaves the last good fix on screen if a single request fails, so a
  /// 30-second refresh cycle does not flicker or flash errors at the user.
  Future<void> _refreshTracking({bool silent = false}) async {
    final detail = _latestDetail;
    if (detail == null ||
        !_shouldPollTracking(detail) ||
        _isRefreshingTracking) {
      return;
    }

    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return;
    }

    _isRefreshingTracking = true;
    if (mounted && !silent) {
      setState(() {
        _isTrackingLoading = true;
        _trackingError = null;
      });
    }

    try {
      final tracking = await ref
          .read(backendRepositoryProvider)
          .bookingTracking(token, widget.bookingId);
      if (!mounted) {
        return;
      }
      setState(() {
        _tracking = tracking;
        _latestRiderLocation = tracking?.location;
        _isTrackingLoading = false;
        _trackingError = null;
      });
    } catch (error) {
      if (!mounted || silent) {
        return;
      }
      setState(() {
        _trackingError = describeError(ref, error);
        _isTrackingLoading = false;
      });
    } finally {
      _isRefreshingTracking = false;
    }
  }

  Future<void> _refreshLiveDeliveryState({bool silent = false}) async {
    await _refreshDetailSilently();
    final detail = _latestDetail;
    if (detail != null && _shouldPollTracking(detail)) {
      await _refreshTracking(silent: silent);
    }
  }

  void _clearTrackingIfUnavailable(BookingDetail detail) {
    if (!_shouldPollTracking(detail) &&
        (_latestRiderLocation != null ||
            _trackingError != null ||
            _isTrackingLoading)) {
      setState(() {
        _latestRiderLocation = null;
        _tracking = null;
        _trackingError = null;
        _isTrackingLoading = false;
      });
    }
  }

  bool _isTerminalStatus(BookingDetail detail) {
    const terminal = {'delivered', 'cancelled', 'returned_to_sender'};
    return terminal.contains(detail.status);
  }

  bool _isTerminalForCurrentDetail() {
    final detail = _latestDetail;
    return detail == null ? false : _isTerminalStatus(detail);
  }

  /// Cancelling is irreversible — there is no un-cancel anywhere in the app,
  /// only a fresh booking — so it asks first, the way the fully reversible
  /// sign-out already does (F60). The booking is named in the message so a
  /// mis-tap is visible before anything is sent.
  Future<void> _cancelBooking(BookingDetail detail) async {
    final confirmed = await showAppConfirmationDialog(
      context: context,
      title: 'Cancel Booking',
      message:
          'Cancel ${detail.referenceCode} to ${detail.recipientName}? This '
          'cannot be undone - the delivery would have to be booked again.',
      confirmLabel: 'Cancel Booking',
      cancelLabel: 'Keep Booking',
      destructive: true,
    );
    if (!confirmed || !mounted) {
      return;
    }

    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return;
    }

    setState(() => _isCancelling = true);
    try {
      await ref.read(backendRepositoryProvider).cancelBooking(token, detail.id);
      if (!mounted) {
        return;
      }
      showSuccessSnackBar(context, 'Booking cancelled.');
      await _refresh();
    } catch (error) {
      if (!mounted) {
        return;
      }
      showErrorSnackBar(context, describeError(ref, error));
    } finally {
      if (mounted) {
        setState(() => _isCancelling = false);
      }
    }
  }

  String _date(String raw) {
    return formatPhilippineRaw(raw, 'MMM d');
  }

  /// The `YYYY-MM-DD` key both ends of the API compare dates on.
  String _dateKey(String raw) => raw.length >= 10 ? raw.substring(0, 10) : raw;

  /// Whether the parcel has already been collected. `failed_attempt` is
  /// reschedulable and sits *after* pickup, so it belongs here: its pickup leg
  /// is history and rescheduling must not move it.
  bool _pickupHasHappened(BookingDetail detail) => const {
    'picked_up',
    'in_transit',
    'arrived_at_hub',
    'out_for_delivery',
    'delivered',
    'failed_attempt',
    'returned_to_sender',
  }.contains(detail.status);

  /// Mirrors `BookingService.rescheduleBooking`: an outstanding pickup keeps
  /// its own date unless that date no longer works — stranded in the past, or
  /// after the new delivery date. Computed here only to tell the member what
  /// is about to happen; the server remains the one that decides.
  String _projectedPickupDate(BookingDetail detail, String newDeliveryDate) {
    final pickup = _dateKey(detail.pickupDate);
    if (_pickupHasHappened(detail)) {
      return pickup;
    }
    final today = philippineDateKey(philippineToday());
    var projected = pickup;
    if (projected.compareTo(today) < 0) {
      projected = today;
    }
    if (projected.compareTo(newDeliveryDate) > 0) {
      projected = newDeliveryDate;
    }
    return projected;
  }

  Future<void> _rescheduleBooking(BookingDetail detail) async {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return;
    }

    final now = SimulatedClock.now();
    final today = DateTime(now.year, now.month, now.day);
    final current = DateTime.tryParse(detail.deliveryDate);
    final initial = current != null && current.isAfter(today)
        ? current
        : today.add(const Duration(days: 1));

    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: today,
      lastDate: today.add(const Duration(days: 60)),
      helpText: 'Select new delivery date',
    );
    if (picked == null || !mounted) {
      return;
    }

    final newDate =
        '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';

    // Rescheduling moves the delivery leg, and the pickup only when it no
    // longer fits. The picker header cannot say that (it is one clipped line),
    // so spell out both dates before anything is sent.
    final currentPickup = _dateKey(detail.pickupDate);
    final projectedPickup = _projectedPickupDate(detail, newDate);
    final String pickupNote;
    if (projectedPickup != currentPickup) {
      pickupNote =
          'The pickup on ${_date(currentPickup)} no longer fits, so it moves to ${_date(projectedPickup)}.';
    } else if (_pickupHasHappened(detail)) {
      pickupNote =
          'The parcel is already picked up, so nothing changes for the pickup.';
    } else {
      pickupNote = 'Pickup stays on ${_date(currentPickup)}.';
    }

    final confirmed = await showAppConfirmationDialog(
      context: context,
      title: 'Reschedule delivery',
      message: 'Delivery moves to ${_date(newDate)}. $pickupNote',
      confirmLabel: 'Reschedule',
    );
    if (!confirmed || !mounted) {
      return;
    }

    setState(() => _isRescheduling = true);
    try {
      await ref
          .read(backendRepositoryProvider)
          .rescheduleBooking(token, detail.id, newDate: newDate);
      await _refresh();
      if (!mounted) {
        return;
      }
      // Report what the server actually did, not what was asked for.
      final updated = _latestDetail;
      final deliveryLabel = _date(_dateKey(updated?.deliveryDate ?? newDate));
      final pickupAfter = _dateKey(updated?.pickupDate ?? currentPickup);
      showSuccessSnackBar(
        context,
        pickupAfter == currentPickup
            ? 'Delivery rescheduled to $deliveryLabel.'
            : 'Delivery rescheduled to $deliveryLabel, pickup moved to ${_date(pickupAfter)}.',
      );
    } catch (error) {
      if (!mounted) {
        return;
      }
      showErrorSnackBar(context, describeError(ref, error));
    } finally {
      if (mounted) {
        setState(() => _isRescheduling = false);
      }
    }
  }

  Future<void> _submitRating(
    BookingDetail detail,
    int stars,
    String? comment,
  ) async {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return;
    }
    try {
      await ref
          .read(backendRepositoryProvider)
          .rateBooking(token, detail.id, stars: stars, comment: comment);
      if (!mounted) {
        return;
      }
      showSuccessSnackBar(context, 'Thanks for rating your delivery!');
      await _refresh();
    } catch (error) {
      if (!mounted) {
        return;
      }
      showErrorSnackBar(context, describeError(ref, error));
    }
  }

  // Pushed bookings have a previous page; notification go entries do not.
  // Never pop the last page, which would leave the root navigator empty.
  bool _canReturnToPreviousScreen() => context.canPop();

  void _handleBack() {
    if (_canReturnToPreviousScreen()) {
      context.pop();
    } else {
      context.go(homeRouteFor(ref.read(sessionProvider)));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppShell(
      child: FutureBuilder<BookingDetail>(
        future: _detailFuture,
        builder: (context, snapshot) {
          final detail = snapshot.data ?? _latestDetail;
          return Column(
            children: [
              CenteredTitleBar(
                title: 'Booking Details',
                leading: TestKeys.semantics(
                  TestKeys.bookingDetailBack,
                  IconButton(
                    key: TestKeys.bookingDetailBack,
                    onPressed: _handleBack,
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
                            snapshot.connectionState ==
                                    ConnectionState.waiting &&
                                detail == null
                            ? const Padding(
                                padding: EdgeInsets.symmetric(vertical: 48),
                                child: Center(
                                  child: CircularProgressIndicator(),
                                ),
                              )
                            : snapshot.hasError && detail == null
                            ? TestKeys.semantics(
                                TestKeys.bookingDetailError,
                                EmptyStateCard(
                                  key: TestKeys.bookingDetailError,
                                  icon: Icons.error_outline_outlined,
                                  title: 'Unable to load booking',
                                  message: describeError(ref, snapshot.error),
                                ),
                              )
                            : detail == null
                            ? TestKeys.semantics(
                                TestKeys.bookingDetailNotFound,
                                const EmptyStateCard(
                                  key: TestKeys.bookingDetailNotFound,
                                  icon: Icons.inventory_2_outlined,
                                  title: 'Booking not found',
                                  message:
                                      'The selected booking could not be loaded.',
                                ),
                              )
                            : Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  TestKeys.semantics(
                                    TestKeys.bookingDetailStatus,
                                    Semantics(
                                      header: true,
                                      child: Text(
                                        formatStatusLabel(detail.status),
                                        key: TestKeys.bookingDetailStatus,
                                        // The status reads in its own tone,
                                        // the way its pill does elsewhere.
                                        style: Theme.of(context)
                                            .textTheme
                                            .headlineSmall
                                            ?.copyWith(
                                              color: statusStyleFor(
                                                detail.status,
                                              ).foreground,
                                            ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 16),
                                  if (detail.estimatedDeliveryMinutes != null &&
                                      detail.status == 'out_for_delivery') ...[
                                    _FullWidthCard(
                                      child: _EtaCard(detail: detail),
                                    ),
                                    const SizedBox(height: 16),
                                  ],
                                  if (_tracking?.rider != null) ...[
                                    _FullWidthCard(
                                      child: _RiderCard(
                                        rider: _tracking!.rider!,
                                      ),
                                    ),
                                    const SizedBox(height: 16),
                                  ],
                                  // Rescheduling is the reversible action, so
                                  // it is the filled primary; cancelling is
                                  // irreversible and sits below it as the
                                  // lower-emphasis outlined control (F60).
                                  if (_canReschedule(detail.status)) ...[
                                    const SizedBox(height: 16),
                                    SizedBox(
                                      width: double.infinity,
                                      child: TestKeys.semantics(
                                        TestKeys.bookingDetailReschedule,
                                        ElevatedButton.icon(
                                          key: TestKeys.bookingDetailReschedule,
                                          onPressed: _isRescheduling
                                              ? null
                                              : () =>
                                                    _rescheduleBooking(detail),
                                          icon: const Icon(
                                            Icons.event_repeat_outlined,
                                            size: 18,
                                          ),
                                          label: Text(
                                            _isRescheduling
                                                ? 'Rescheduling...'
                                                : 'Reschedule Delivery',
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                  if (_canCancel(detail.status)) ...[
                                    const SizedBox(height: 16),
                                    SizedBox(
                                      width: double.infinity,
                                      child: TestKeys.semantics(
                                        TestKeys.bookingCancel,
                                        OutlinedButton(
                                          key: TestKeys.bookingCancel,
                                          onPressed: _isCancelling
                                              ? null
                                              : () => _cancelBooking(detail),
                                          child: Text(
                                            _isCancelling
                                                ? 'Cancelling...'
                                                : 'Cancel Booking',
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 16),
                                  _FullWidthCard(
                                    child: _SummaryCard(detail: detail),
                                  ),
                                  const SizedBox(height: 16),
                                  _FullWidthCard(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const SectionHeader(
                                          title: 'Route Info',
                                        ),
                                        const SizedBox(height: 12),
                                        // Reads as a route, sender first, and
                                        // names the recipient rather than
                                        // asserting a delivery that has not
                                        // happened yet.
                                        if ((detail.pickupContactName ?? '')
                                            .trim()
                                            .isNotEmpty)
                                          _InfoLine(
                                            label: 'Sender',
                                            value: detail.pickupContactName!,
                                          ),
                                        if ((detail.pickupContactNumber ?? '')
                                            .trim()
                                            .isNotEmpty)
                                          _InfoLine(
                                            label: 'Sender contact',
                                            value: detail.pickupContactNumber!,
                                          ),
                                        _InfoLine(
                                          label: 'Pickup address',
                                          value: detail.pickupAddress,
                                        ),
                                        _InfoLine(
                                          label: 'Recipient',
                                          value: detail.recipientName,
                                        ),
                                        if (detail.recipientContact
                                            .trim()
                                            .isNotEmpty)
                                          _InfoLine(
                                            label: 'Recipient Contact',
                                            value: detail.recipientContact,
                                          ),
                                        _InfoLine(
                                          label: 'Dropoff address',
                                          value: detail.dropoffAddress,
                                        ),
                                        _InfoLine(
                                          label: 'Item description',
                                          value: detail.itemDescription,
                                        ),
                                        // Only rendered when the sender
                                        // actually declared something. An
                                        // empty handling block would read as
                                        // "nothing special about this parcel",
                                        // which is a claim nobody made.
                                        if (detail.handling.isDeclared)
                                          _HandlingSummary(
                                            handling: detail.handling,
                                          ),
                                      ],
                                    ),
                                  ),
                                  if (_shouldShowTrackingCard(detail)) ...[
                                    const SizedBox(height: 16),
                                    _FullWidthCard(
                                      child: _LiveTrackingSection(
                                        detail: detail,
                                        latestLocation: _latestRiderLocation,
                                        isLoading: _isTrackingLoading,
                                        errorMessage: _trackingError,
                                        onRefresh: _refreshLiveDeliveryState,
                                        formatTimestamp: _formatTimestamp,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 16),
                                  _FullWidthCard(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const SectionHeader(
                                          title: 'Status History',
                                        ),
                                        const SizedBox(height: 12),
                                        if (detail.history.isEmpty)
                                          const Text('No status history yet.')
                                        else
                                          ...detail.history.reversed.map(
                                            (entry) => Padding(
                                              padding: const EdgeInsets.only(
                                                bottom: 12,
                                              ),
                                              child: _HistoryRow(
                                                entry: entry,
                                                displayLabel:
                                                    _resolveHistoryLabel(
                                                      entry,
                                                      detail.history,
                                                    ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  if (detail.pod != null) ...[
                                    const SizedBox(height: 16),
                                    _FullWidthCard(
                                      child: TestKeys.semantics(
                                        TestKeys.bookingDetailPodSection,
                                        _PodSection(
                                          key: TestKeys.bookingDetailPodSection,
                                          pod: detail.pod!,
                                          capturedAt: _formatTimestamp(
                                            detail.pod!.capturedAt,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                  if (detail.pickupProof != null) ...[
                                    const SizedBox(height: 16),
                                    _FullWidthCard(
                                      child: _PickupProofSection(
                                        proof: detail.pickupProof!,
                                        capturedAt: _formatTimestamp(
                                          detail.pickupProof!.capturedAt,
                                        ),
                                      ),
                                    ),
                                  ],
                                  if (detail.rating != null) ...[
                                    const SizedBox(height: 16),
                                    _FullWidthCard(
                                      child: _SubmittedRatingCard(
                                        rating: detail.rating!,
                                      ),
                                    ),
                                  ] else if (detail.canRate) ...[
                                    const SizedBox(height: 16),
                                    _FullWidthCard(
                                      child: _RateDeliveryCard(
                                        onSubmit: (stars, comment) =>
                                            _submitRating(
                                              detail,
                                              stars,
                                              comment,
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
        },
      ),
    );
  }

  bool _canCancel(String status) {
    return canCancelBooking(ref.read(sessionProvider)?.role, status);
  }

  bool _canReschedule(String status) {
    final role = ref.read(sessionProvider)?.role;
    if (role != UserRole.member && role != UserRole.admin) {
      return false;
    }
    return const {
      'confirmed',
      'batched',
      'assigned',
      'failed_attempt',
    }.contains(status);
  }

  bool _canViewTracking() {
    final role = ref.read(sessionProvider)?.role;
    return role == UserRole.member || role == UserRole.admin;
  }

  bool _shouldShowTrackingCard(BookingDetail detail) {
    return _canViewTracking() && detail.status == 'out_for_delivery';
  }

  bool _shouldPollTracking(BookingDetail detail) {
    return _shouldShowTrackingCard(detail) && detail.hasAssignedRider;
  }

  String _formatTimestamp(String raw) {
    final parsed = parsePhilippineDisplayDateTime(raw);
    if (parsed == null) {
      return raw;
    }
    final day = DateUtils.dateOnly(parsed);
    final today = philippineToday();
    final String? relativeDay = day == today
        ? 'Today'
        : day == addPhilippineDays(today, -1)
        ? 'Yesterday'
        : null;
    return relativeDay == null
        ? formatPhilippineRaw(raw, 'MMM d, h:mm a')
        : '$relativeDay, ${formatPhilippineRaw(raw, 'h:mm a')}';
  }
}

class _FullWidthCard extends StatelessWidget {
  const _FullWidthCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: SurfaceCard(child: child),
    );
  }
}

class _EtaCard extends StatelessWidget {
  const _EtaCard({required this.detail});

  final BookingDetail detail;

  @override
  Widget build(BuildContext context) {
    final minutes = (detail.estimatedDeliveryMinutes ?? 0).round();
    final computedAt = DateTime.tryParse(detail.etaComputedAt ?? '');
    final arrival = computedAt
        ?.add(
          Duration(
            milliseconds:
                ((detail.estimatedDeliveryMinutes ?? 0) *
                        Duration.millisecondsPerMinute)
                    .round(),
          ),
        )
        .toLocal();
    final now = SimulatedClock.now().toLocal();
    final isToday =
        arrival != null &&
        arrival.year == now.year &&
        arrival.month == now.month &&
        arrival.day == now.day;
    final estimate = arrival == null
        ? '~$minutes min'
        : 'Arrives around ${isToday ? formatTime(arrival) : formatDateTime(arrival)}';
    return Row(
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: const BoxDecoration(
            color: AppColors.accentTint,
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.timer_outlined, color: AppColors.accent),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Estimated delivery time',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 2),
              Text(
                estimate,
                style: Theme.of(
                  context,
                ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.detail});

  final BookingDetail detail;

  @override
  Widget build(BuildContext context) {
    final payment = detail.paymentStatus == null
        ? 'Not yet recorded'
        : formatStatusLabel(detail.paymentStatus!);
    final cashOnDelivery = detail.paymentOnDelivery ? 'Yes' : 'No';
    // The recipient always owes the flat delivery fee — `normalizePaymentOnDelivery`
    // sets `totalCollectionAmount = deliveryFeeAmount` when payment on delivery
    // is off — and cash on delivery only adds the item amount on top. Printing
    // the two parts beside the total is what stops "Cash on Delivery: No" next
    // to a non-zero amount from reading as a contradiction (F62), and uses the
    // same wording the booking form does.
    final totalDue = detail.totalCollectionAmount ?? 0;
    final codAmount = detail.paymentOnDelivery ? (detail.codAmount ?? 0) : 0.0;
    final deliveryFee =
        detail.deliveryFeeAmount ??
        (totalDue > codAmount ? totalDue - codAmount : 0.0);
    final recipientDue = totalDue > 0 ? _formatPhp(totalDue) : 'None';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                detail.referenceCode,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          detail.recipientName,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        if ((detail.pickupContactName ?? '').trim().isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            'Sender: ${detail.pickupContactName}',
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
          ),
        ],
        const SizedBox(height: 16),
        Wrap(
          spacing: 18,
          runSpacing: 12,
          children: [
            _CompactMeta(label: 'Pickup', value: _date(detail.pickupDate)),
            _CompactMeta(label: 'Delivery', value: _date(detail.deliveryDate)),
            _CompactMeta(label: 'Cash on Delivery', value: cashOnDelivery),
            _CompactMeta(label: 'Payment', value: payment),
            _CompactMeta(
              label: 'Flat delivery fee',
              value: _formatPhp(deliveryFee),
            ),
            if (detail.paymentOnDelivery)
              _CompactMeta(
                label: 'Item amount to collect',
                value: _formatPhp(codAmount),
              ),
            _CompactMeta(label: 'Recipient total due', value: recipientDue),
          ],
        ),
      ],
    );
  }

  String _date(String raw) {
    return formatPhilippineRaw(raw, 'MMM d');
  }

  String _formatPhp(double amount) => 'PHP ${amount.toStringAsFixed(2)}';
}

class _CompactMeta extends StatelessWidget {
  const _CompactMeta({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 104),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _LiveTrackingSection extends StatelessWidget {
  const _LiveTrackingSection({
    required this.detail,
    required this.latestLocation,
    required this.isLoading,
    required this.errorMessage,
    required this.onRefresh,
    required this.formatTimestamp,
  });

  final BookingDetail detail;
  final RiderLocationSnapshot? latestLocation;
  final bool isLoading;
  final String? errorMessage;
  final Future<void> Function() onRefresh;
  final String Function(String raw) formatTimestamp;

  @override
  Widget build(BuildContext context) {
    final destination = LatLng(detail.dropoffLatitude, detail.dropoffLongitude);
    final canShowMap =
        MapsConfig.isConfigured &&
        _hasValidCoordinates(detail.dropoffLatitude, detail.dropoffLongitude) &&
        latestLocation != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: 'Live Tracking',
          actionLabel: 'Refresh',
          onActionTap: () => unawaited(onRefresh()),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            InfoPill(
              label: latestLocation == null ? 'Waiting for GPS' : 'GPS Active',
              backgroundColor: latestLocation == null
                  ? AppColors.primaryTint
                  : AppColors.accentTint,
              foregroundColor: latestLocation == null
                  ? AppColors.primary
                  : AppColors.accent,
              icon: latestLocation == null
                  ? Icons.sensors_outlined
                  : Icons.location_searching_outlined,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                latestLocation == null
                    ? 'Waiting for the rider location.'
                    : 'Last updated ${formatTimestamp(latestLocation!.recordedAt)}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
        if (isLoading) ...[
          const SizedBox(height: 12),
          const LinearProgressIndicator(minHeight: 4),
        ],
        if (errorMessage != null && errorMessage!.trim().isNotEmpty) ...[
          const SizedBox(height: 12),
          _TrackingNotice(
            icon: Icons.error_outline_outlined,
            message: errorMessage!,
          ),
        ],
        const SizedBox(height: 14),
        SizedBox(
          height: 220,
          child: canShowMap
              ? _TrackingMapPreview(
                  riderLocation: latestLocation!,
                  destination: destination,
                )
              : const _TrackingMapFallback(),
        ),
        const SizedBox(height: 14),
        _InfoLine(label: 'Dropoff destination', value: detail.dropoffAddress),
      ],
    );
  }
}

class _TrackingMapPreview extends StatefulWidget {
  const _TrackingMapPreview({
    required this.riderLocation,
    required this.destination,
  });

  final RiderLocationSnapshot riderLocation;
  final LatLng destination;

  @override
  State<_TrackingMapPreview> createState() => _TrackingMapPreviewState();
}

class _TrackingMapPreviewState extends State<_TrackingMapPreview> {
  GoogleMapController? _controller;
  CameraPosition? _currentCameraPosition;

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Set<Marker> get _markers {
    final riderLatLng = LatLng(
      widget.riderLocation.latitude,
      widget.riderLocation.longitude,
    );
    return {
      Marker(
        markerId: const MarkerId('rider'),
        position: riderLatLng,
        infoWindow: const InfoWindow(title: 'Rider'),
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
      ),
      Marker(
        markerId: const MarkerId('destination'),
        position: widget.destination,
        infoWindow: const InfoWindow(title: 'Dropoff'),
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed),
      ),
    };
  }

  void _openFullscreen() {
    final riderLatLng = LatLng(
      widget.riderLocation.latitude,
      widget.riderLocation.longitude,
    );
    final center = LatLng(
      (riderLatLng.latitude + widget.destination.latitude) / 2,
      (riderLatLng.longitude + widget.destination.longitude) / 2,
    );
    final camera =
        _currentCameraPosition ?? CameraPosition(target: center, zoom: 12.5);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MapFullscreenPage(
          title: 'Live Tracking',
          markers: _markers,
          initialCamera: camera,
          mapsTarget: widget.destination,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final riderLatLng = LatLng(
      widget.riderLocation.latitude,
      widget.riderLocation.longitude,
    );
    final center = LatLng(
      (riderLatLng.latitude + widget.destination.latitude) / 2,
      (riderLatLng.longitude + widget.destination.longitude) / 2,
    );

    return ClipRRect(
      borderRadius: const BorderRadius.all(AppRadii.md),
      child: Stack(
        children: [
          GoogleMap(
            initialCameraPosition: CameraPosition(target: center, zoom: 12.5),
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
                  TestKeys.bookingDetailMapFullscreen,
                  MapControlButton(
                    key: TestKeys.bookingDetailMapFullscreen,
                    icon: Icons.fullscreen_outlined,
                    onTap: _openFullscreen,
                    tooltip: 'Fullscreen',
                  ),
                ),
                const SizedBox(width: 6),
                TestKeys.semantics(
                  TestKeys.bookingDetailMapOpen,
                  MapControlButton(
                    key: TestKeys.bookingDetailMapOpen,
                    icon: Icons.open_in_new_rounded,
                    onTap: () => launchMapsLocation(
                      widget.destination.latitude,
                      widget.destination.longitude,
                    ),
                    tooltip: 'Open destination in Maps',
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
                  TestKeys.bookingDetailMapZoomIn,
                  MapControlButton(
                    key: TestKeys.bookingDetailMapZoomIn,
                    icon: Icons.add_rounded,
                    onTap: () =>
                        _controller?.animateCamera(CameraUpdate.zoomIn()),
                    tooltip: 'Zoom in',
                  ),
                ),
                const SizedBox(height: 6),
                TestKeys.semantics(
                  TestKeys.bookingDetailMapZoomOut,
                  MapControlButton(
                    key: TestKeys.bookingDetailMapZoomOut,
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
    );
  }
}

class _TrackingMapFallback extends StatelessWidget {
  const _TrackingMapFallback();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: const BorderRadius.all(AppRadii.md),
        border: Border.all(color: AppColors.borderStrong),
      ),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: AppColors.primaryTint,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.map_outlined,
                  color: AppColors.primary,
                  size: 30,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Map unavailable',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              Text(
                'Your delivery details are shown below.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TrackingNotice extends StatelessWidget {
  const _TrackingNotice({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.primaryTint,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppColors.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(message, style: Theme.of(context).textTheme.bodySmall),
          ),
        ],
      ),
    );
  }
}

class _PodSection extends StatelessWidget {
  const _PodSection({required this.pod, required this.capturedAt, super.key});

  final PodSummary pod;
  final String capturedAt;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Proof of Delivery'),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.accentTint,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.verified_outlined,
                color: AppColors.accent,
                size: 22,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Delivered successfully',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: AppColors.accent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      capturedAt,
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: AppColors.accent),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _ProofThumbnail(
              slot: 'delivery_photo',
              title: 'Delivery photo',
              url: pod.photoUrl,
              icon: Icons.local_shipping_outlined,
            ),
            const SizedBox(width: 10),
            _ProofThumbnail(
              slot: 'signature',
              title: 'Signature',
              url: pod.signatureUrl,
              icon: Icons.gesture_outlined,
              fit: BoxFit.contain,
              backgroundColor: Colors.white,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _InfoLine(
                    label: 'Payment status',
                    value: formatStatusLabel(pod.paymentStatus),
                  ),
                  if (pod.amountCollected != null)
                    _InfoLine(
                      label: 'Amount collected',
                      value: 'PHP ${pod.amountCollected!.toStringAsFixed(2)}',
                    ),
                  _InfoLine(
                    label: 'Remarks',
                    value: pod.remarks ?? 'No remarks',
                  ),
                ],
              ),
            ),
          ],
        ),
        if (pod.hasLocation) ...[
          const SizedBox(height: 14),
          Text(
            'Delivery location',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          _PodLocationPreview(
            latitude: pod.latitude!,
            longitude: pod.longitude!,
          ),
        ],
      ],
    );
  }
}

class _PodLocationPreview extends StatefulWidget {
  const _PodLocationPreview({required this.latitude, required this.longitude});

  final double latitude;
  final double longitude;

  @override
  State<_PodLocationPreview> createState() => _PodLocationPreviewState();
}

class _PodLocationPreviewState extends State<_PodLocationPreview> {
  GoogleMapController? _controller;

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final target = LatLng(widget.latitude, widget.longitude);
    final marker = Marker(
      markerId: const MarkerId('pod'),
      position: target,
      infoWindow: const InfoWindow(title: 'Delivered here'),
      icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (MapsConfig.isConfigured)
          ClipRRect(
            borderRadius: const BorderRadius.all(AppRadii.md),
            child: SizedBox(
              height: 150,
              child: Stack(
                children: [
                  GoogleMap(
                    initialCameraPosition: CameraPosition(
                      target: target,
                      zoom: 15.5,
                    ),
                    markers: {marker},
                    myLocationButtonEnabled: false,
                    zoomControlsEnabled: false,
                    mapToolbarEnabled: false,
                    liteModeEnabled: true,
                    onMapCreated: (c) => _controller = c,
                  ),
                  Positioned(
                    top: 8,
                    right: 8,
                    child: TestKeys.semantics(
                      TestKeys.bookingDetailPodOpenMaps,
                      MapControlButton(
                        key: TestKeys.bookingDetailPodOpenMaps,
                        icon: Icons.open_in_new_rounded,
                        onTap: () => launchMapsLocation(
                          widget.latitude,
                          widget.longitude,
                        ),
                        tooltip: 'Open in Maps',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (MapsConfig.isConfigured) const SizedBox(height: 8),
        Row(
          children: [
            const Icon(
              Icons.location_on_outlined,
              size: 16,
              color: AppColors.textTertiary,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'Delivery location',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            TestKeys.semantics(
              TestKeys.bookingDetailPodOpenLink,
              TextButton.icon(
                key: TestKeys.bookingDetailPodOpenLink,
                onPressed: () =>
                    launchMapsLocation(widget.latitude, widget.longitude),
                icon: const Icon(Icons.directions_outlined, size: 16),
                label: const Text('Open in Maps'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SubmittedRatingCard extends StatelessWidget {
  const _SubmittedRatingCard({required this.rating});

  final BookingRating rating;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Your Rating'),
        const SizedBox(height: 12),
        Row(
          children: [
            for (var i = 1; i <= 5; i++)
              Icon(
                i <= rating.stars
                    ? Icons.star_rounded
                    : Icons.star_outline_rounded,
                color: AppColors.amber,
                size: 28,
              ),
          ],
        ),
        if ((rating.comment ?? '').trim().isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(rating.comment!, style: Theme.of(context).textTheme.bodyMedium),
        ],
      ],
    );
  }
}

class _RateDeliveryCard extends StatefulWidget {
  const _RateDeliveryCard({required this.onSubmit});

  final Future<void> Function(int stars, String? comment) onSubmit;

  @override
  State<_RateDeliveryCard> createState() => _RateDeliveryCardState();
}

class _RateDeliveryCardState extends State<_RateDeliveryCard> {
  int _stars = 0;
  final TextEditingController _commentController = TextEditingController();
  bool _isSubmitting = false;

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_stars == 0 || _isSubmitting) {
      return;
    }
    setState(() => _isSubmitting = true);
    try {
      await widget.onSubmit(_stars, _commentController.text);
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Rate your delivery'),
        const SizedBox(height: 6),
        Text(
          'How was your experience with this delivery?',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        Text('Rating *', style: Theme.of(context).textTheme.bodyMedium),
        Text('* Required', style: Theme.of(context).textTheme.bodySmall),
        Row(
          children: [
            for (var i = 1; i <= 5; i++)
              TestKeys.semantics(
                TestKeys.bookingDetailRatingStar(i),
                IconButton(
                  key: TestKeys.bookingDetailRatingStar(i),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 44,
                    minHeight: 44,
                  ),
                  onPressed: _isSubmitting
                      ? null
                      : () => setState(() => _stars = i),
                  icon: Icon(
                    i <= _stars
                        ? Icons.star_rounded
                        : Icons.star_outline_rounded,
                    color: AppColors.amber,
                    size: 34,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        TestKeys.semantics(
          TestKeys.bookingDetailRatingComment,
          TextField(
            key: TestKeys.bookingDetailRatingComment,
            controller: _commentController,
            enabled: !_isSubmitting,
            minLines: 2,
            maxLines: 4,
            maxLength: 500,
            decoration: const InputDecoration(
              labelText: 'Comment (optional)',
              border: OutlineInputBorder(),
            ),
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          width: double.infinity,
          child: TestKeys.semantics(
            TestKeys.bookingDetailRatingSubmit,
            ElevatedButton(
              key: TestKeys.bookingDetailRatingSubmit,
              onPressed: (_stars == 0 || _isSubmitting) ? null : _submit,
              child: Text(_isSubmitting ? 'Submitting...' : 'Submit Rating'),
            ),
          ),
        ),
      ],
    );
  }
}

class _PickupProofSection extends StatelessWidget {
  const _PickupProofSection({required this.proof, required this.capturedAt});

  final PickupProofSummary proof;
  final String capturedAt;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Proof of Pickup'),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _ProofThumbnail(
              slot: 'pickup_photo',
              title: 'Pickup photo',
              url: proof.photoUrl,
              icon: Icons.inventory_2_outlined,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _InfoLine(label: 'Captured at', value: capturedAt),
                  _InfoLine(
                    label: 'Remarks',
                    value: proof.remarks ?? 'No remarks',
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ProofThumbnail extends StatelessWidget {
  const _ProofThumbnail({
    required this.slot,
    required this.title,
    required this.icon,
    this.url,
    this.fit = BoxFit.cover,
    this.backgroundColor = AppColors.accentTint,
  });

  final String slot;
  final String title;
  final String? url;
  final IconData icon;
  final BoxFit fit;
  final Color backgroundColor;

  void _open(BuildContext context) {
    final imageUrl = url;
    if (imageUrl == null || imageUrl.isEmpty) {
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _ProofFullscreenPage(
          title: title,
          url: imageUrl,
          imageBackgroundColor: backgroundColor,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasUrl = url != null && url!.isNotEmpty;
    return Semantics(
      button: hasUrl,
      label: hasUrl ? 'Open $title full screen' : '$title unavailable',
      child: TestKeys.semantics(
        TestKeys.bookingDetailPhotoOpen(slot),
        InkWell(
          key: TestKeys.bookingDetailPhotoOpen(slot),
          borderRadius: BorderRadius.circular(10),
          onTap: hasUrl ? () => _open(context) : null,
          child: Container(
            width: 78,
            height: 78,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: backgroundColor,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.border),
            ),
            child: !hasUrl
                ? Icon(icon, color: AppColors.accent)
                : Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.network(
                        url!,
                        fit: fit,
                        errorBuilder: (context, error, stackTrace) => Icon(
                          Icons.broken_image_outlined,
                          color: AppColors.accent,
                        ),
                      ),
                      Positioned(
                        right: 4,
                        bottom: 4,
                        child: Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.56),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: const Icon(
                            Icons.fullscreen_outlined,
                            color: Colors.white,
                            size: 14,
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

class _ProofFullscreenPage extends StatelessWidget {
  const _ProofFullscreenPage({
    required this.title,
    required this.url,
    required this.imageBackgroundColor,
  });

  final String title;
  final String url;
  final Color imageBackgroundColor;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        leading: TestKeys.semantics(
          TestKeys.bookingDetailRatingClose,
          IconButton(
            key: TestKeys.bookingDetailRatingClose,
            icon: const Icon(Icons.close_rounded),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
        title: Text(title),
      ),
      body: SafeArea(
        child: Center(
          child: InteractiveViewer(
            minScale: 0.75,
            maxScale: 5,
            child: ColoredBox(
              color: imageBackgroundColor,
              child: Image.network(
                url,
                fit: BoxFit.contain,
                errorBuilder: (context, error, stackTrace) => const Padding(
                  padding: EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.broken_image_outlined,
                        color: Colors.white70,
                        size: 44,
                      ),
                      SizedBox(height: 10),
                      Text(
                        'Unable to load image',
                        style: TextStyle(color: Colors.white70),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.label, required this.value});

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
          Text(
            value,
            style: Theme.of(context).textTheme.titleMedium,
            softWrap: true,
          ),
        ],
      ),
    );
  }
}

/// The declared size, weight and handling flags for the parcel.
///
/// The flags come first and carry an icon as well as a colour: they are the
/// part a rider acts on, and "Fragile" has to survive a screen in sunlight.
class _HandlingSummary extends StatelessWidget {
  const _HandlingSummary({required this.handling});

  final ItemHandling handling;

  @override
  Widget build(BuildContext context) {
    final dimensions = handling.dimensionsLabel;
    final weight = handling.weightLabel;
    final size = [?dimensions, ?weight].join('  -  ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (handling.hasAnyFlag) ...[
          Text('Handling', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (handling.isFragile)
                const _HandlingBadge(
                  label: 'Fragile',
                  icon: Icons.warning_amber_outlined,
                ),
              if (handling.isPerishable)
                const _HandlingBadge(
                  label: 'Perishable',
                  icon: Icons.icecream_outlined,
                ),
              if (handling.keepUpright)
                const _HandlingBadge(
                  label: 'Keep upright',
                  icon: Icons.arrow_upward_rounded,
                ),
            ],
          ),
          const SizedBox(height: 10),
        ],
        if (size.isNotEmpty) _InfoLine(label: 'Size and weight', value: size),
        if (handling.notes != null)
          _InfoLine(label: 'Handling notes', value: handling.notes!),
      ],
    );
  }
}

class _HandlingBadge extends StatelessWidget {
  const _HandlingBadge({required this.label, required this.icon});

  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    // A declared handling flag is a caution, not a failure: the warning tone
    // says "carry this differently" without claiming anything went wrong.
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppStatusColors.warningTint,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppStatusColors.warning),
          const SizedBox(width: 5),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: AppStatusColors.warning,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _HistoryRow extends StatelessWidget {
  const _HistoryRow({required this.entry, required this.displayLabel});

  final BookingHistoryEntry entry;
  final String displayLabel;

  @override
  Widget build(BuildContext context) {
    final parsed = DateTime.tryParse(entry.createdAt);
    final createdAt = parsed == null
        ? entry.createdAt
        : formatPhilippineRaw(entry.createdAt, 'MMM d, h:mm a');
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Container(
              key: ValueKey('booking.detail.timeline_dot.${entry.id}'),
              width: 9,
              height: 9,
              margin: const EdgeInsets.only(top: 6),
              // Every dot used to be teal, so a cancellation read as a
              // success (F63). Same mapping as the header pill, now shared
              // app-wide by statusStyleFor.
              decoration: BoxDecoration(
                color: statusStyleFor(entry.toStatus).foreground,
                shape: BoxShape.circle,
              ),
            ),
          ],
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

bool _hasValidCoordinates(double latitude, double longitude) {
  return latitude.abs() > 0.0001 || longitude.abs() > 0.0001;
}

String _resolveHistoryLabel(
  BookingHistoryEntry entry,
  List<BookingHistoryEntry> history,
) {
  if (entry.toStatus == 'batched' || entry.toStatus == 'assigned') {
    // Sort chronologically and use object identity to find this entry's position.
    final sorted = [...history]
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final idx = sorted.indexWhere((e) => identical(e, entry));
    final beforeThis = idx > 0
        ? sorted.sublist(0, idx)
        : <BookingHistoryEntry>[];
    final isDeliveryPhase = beforeThis.any((e) => e.toStatus == 'picked_up');
    final phase = isDeliveryPhase ? 'delivery' : 'pickup';
    final label = entry.toStatus == 'batched' ? 'Batched' : 'Assigned';
    return '$label ($phase)';
  }
  return formatStatusLabel(entry.toStatus);
}

/// Who is bringing the delivery.
///
/// The tracking card previously showed a moving marker belonging to nobody:
/// the API returned only a rider UUID, so the customer could not tell who was
/// coming, recognise them at the door, or call about a missed handoff.
class _RiderCard extends StatelessWidget {
  const _RiderCard({required this.rider});

  final TrackedRider rider;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final contact = rider.contactNumber;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 24,
            backgroundColor: AppColors.background,
            backgroundImage: rider.photoUrl == null
                ? null
                : NetworkImage(rider.photoUrl!),
            child: rider.photoUrl == null
                ? Text(
                    rider.firstName.isEmpty
                        ? '?'
                        : rider.firstName.characters.first.toUpperCase(),
                    style: theme.textTheme.titleMedium,
                  )
                : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  rider.fullName.isEmpty ? 'Your rider' : rider.fullName,
                  style: theme.textTheme.titleSmall,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  [
                    if (rider.ratingCount > 0 && rider.ratingAverage != null)
                      '${rider.ratingAverage!.toStringAsFixed(1)} stars '
                          '(${rider.ratingCount})',
                    if (rider.vehiclePlate != null &&
                        rider.vehiclePlate!.isNotEmpty)
                      rider.vehiclePlate!,
                  ].join('  ·  '),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          if (contact != null && contact.isNotEmpty)
            TestKeys.semantics(
              TestKeys.bookingDetailCallRider,
              TextButton.icon(
                key: TestKeys.bookingDetailCallRider,
                onPressed: () => unawaited(launchCall(contact)),
                icon: const Icon(Icons.phone_outlined, size: 20),
                label: const Text('Call rider'),
              ),
            ),
        ],
      ),
    );
  }
}
