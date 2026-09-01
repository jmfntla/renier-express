import 'dart:async';

import 'package:flutter/widgets.dart';

/// How often list and dashboard screens re-fetch while they are on screen.
///
/// This replaces the Supabase Realtime subscriptions the app used before the
/// move to plain Postgres. Nothing publishes row changes to the client any
/// more, so screens poll instead. Keep this comfortably above the backend's
/// per-minute rate limit budget for a single user.
const Duration kLiveDataRefreshInterval = Duration(seconds: 60);

/// How often live rider tracking re-fetches while a delivery is out for
/// delivery. Matched to `RiderLocationBroadcaster.broadcastInterval` so the
/// customer sees a new fix roughly as fast as the rider reports one.
const Duration kLiveTrackingRefreshInterval = Duration(seconds: 30);

/// Drives a periodic background refresh for a screen.
///
/// Mix into a [State] (including Riverpod's `ConsumerState`), implement
/// [onLiveRefresh], and call [startLiveRefresh] from `initState`. Ticks that
/// arrive while a refresh is still running are dropped rather than queued, and
/// a failed refresh is swallowed: a background poll must never throw an error
/// over the view the user is currently reading.
mixin LiveRefreshMixin<T extends StatefulWidget> on State<T> {
  Timer? _liveRefreshTimer;
  bool _liveRefreshInFlight = false;

  /// Override to poll at a different cadence.
  Duration get liveRefreshInterval => kLiveDataRefreshInterval;

  /// Re-fetch this screen's data. Called on every tick.
  Future<void> onLiveRefresh();

  void startLiveRefresh() {
    _liveRefreshTimer?.cancel();
    _liveRefreshTimer = Timer.periodic(
      liveRefreshInterval,
      (_) => unawaited(_liveRefreshTick()),
    );
  }

  void stopLiveRefresh() {
    _liveRefreshTimer?.cancel();
    _liveRefreshTimer = null;
  }

  Future<void> _liveRefreshTick() async {
    if (_liveRefreshInFlight || !mounted) {
      return;
    }
    _liveRefreshInFlight = true;
    try {
      await onLiveRefresh();
    } catch (_) {
      // Connectivity gaps are expected; the next tick tries again.
    } finally {
      _liveRefreshInFlight = false;
    }
  }

  @override
  void dispose() {
    stopLiveRefresh();
    super.dispose();
  }
}
