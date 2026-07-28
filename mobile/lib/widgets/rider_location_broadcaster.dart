import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../providers/session_provider.dart';

/// Invisible widget mounted in the rider shell that broadcasts the rider's
/// GPS position while any delivery in today's route is out for delivery.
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
      final stops = await repository.riderTodayRoute(token);
      final hasActiveDelivery = stops.any(
        (stop) =>
            stop.type == 'DELIVERY' &&
            !stop.isCompleted &&
            stop.orderStatus == 'out_for_delivery',
      );
      if (!hasActiveDelivery) {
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
