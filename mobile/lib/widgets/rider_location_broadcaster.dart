import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../models/app_models.dart';
import '../providers/session_provider.dart';

/// A batch date is a scheduling target, so late deliveries still need GPS.
/// Only open delivery stops activate tracking; pickup remains untracked.
bool hasActiveOutForDelivery(Iterable<RiderDeliveryItem> deliveries) =>
    deliveries.any(
      (stop) =>
          stop.stopType == 'delivery' &&
          !stop.isCompleted &&
          stop.status == 'out_for_delivery',
    );

/// Invisible widget mounted in the rider shell that broadcasts the rider's
/// GPS position while any assigned delivery is open and out for delivery.
///
/// Live tracking is scoped to the Out for Delivery status: outside of it no
/// position is sent (and the backend rejects stray reports as well).
class RiderLocationBroadcaster extends ConsumerStatefulWidget {
  const RiderLocationBroadcaster({super.key});

  static const broadcastInterval = Duration(seconds: 30);

  @override
  ConsumerState<RiderLocationBroadcaster> createState() =>
      _RiderLocationBroadcasterState();
}

class _RiderLocationBroadcasterState
    extends ConsumerState<RiderLocationBroadcaster> {
  Timer? _timer;
  bool _ticking = false;
  bool _permissionDenied = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(
      RiderLocationBroadcaster.broadcastInterval,
      (_) => _tick(),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _tick() async {
    if (_ticking || _permissionDenied) {
      return;
    }
    _ticking = true;
    try {
      final token = ref.read(sessionProvider)?.accessToken;
      if (token == null || token.isEmpty) {
        return;
      }

      final repository = ref.read(backendRepositoryProvider);
      // Refresh each tick instead of using the history's two-minute cache.
      final history = await repository.riderDeliveries(
        token,
        forceRefresh: true,
      );
      if (!hasActiveOutForDelivery(history.deliveries)) {
        return;
      }

      final position = await _currentPosition();
      if (position == null) {
        return;
      }

      await repository.recordRiderLocation(
        token,
        latitude: position.latitude,
        longitude: position.longitude,
        accuracy: position.accuracy,
        heading: position.heading,
        speed: position.speed,
      );
    } catch (_) {
      // Broadcasting is best-effort: connectivity gaps and backend gating
      // (status changed between checks) are expected and non-fatal.
    } finally {
      _ticking = false;
    }
  }

  Future<Position?> _currentPosition() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      return null;
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      _permissionDenied = true;
      return null;
    }

    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
