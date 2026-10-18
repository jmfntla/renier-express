/// The app's notion of "now", which the backend is allowed to move.
///
/// Every screen used to read `DateTime.now()` straight from the handset, which
/// made the simulated clock in the staging control panel do nothing visible:
/// an admin could jump the server three days forward and still see today's
/// date in every filter, every date picker's default, and the rider's "today"
/// route — because none of those dates came from the server.
///
/// So the backend states the drift. While `SIMULATION_ENABLED` is on it sets
/// `X-Simulated-Clock-Offset-Ms` on every response, and [ApiClient] feeds it to
/// [adoptFromHeader]. Production never sends the header, the offset stays zero,
/// and [now] is exactly `DateTime.now()`.
///
/// The split matches the backend's: this is *business* time — dates, cutoffs,
/// expiries, "today". Infrastructure time (cache TTLs, local ids, retry
/// backoff, notification ids) keeps using `DateTime.now()` directly, because
/// jumping those forward breaks the mechanics rather than the scenario.
class SimulatedClock {
  const SimulatedClock._();

  static Duration _offset = Duration.zero;

  /// How far business time runs ahead of (or behind) the device clock.
  static Duration get offset => _offset;

  static bool get isSimulated => _offset != Duration.zero;

  /// Business time. Equals the device clock whenever the offset is zero.
  static DateTime now() =>
      _offset == Duration.zero ? DateTime.now() : DateTime.now().add(_offset);

  static void adopt(Duration offset) {
    _offset = offset;
  }

  static void reset() {
    _offset = Duration.zero;
  }

  /// Takes the drift from a response header.
  ///
  /// A null header means the backend is not running a simulation at all, which
  /// is not the same as a simulation whose offset happens to be zero — but both
  /// want the same answer here, so a missing header is read as no drift rather
  /// than being ignored. That way the offset does not survive a switch to a
  /// host where simulation is off.
  static void adoptFromHeader(String? raw) {
    final milliseconds = int.tryParse(raw?.trim() ?? '');
    adopt(Duration(milliseconds: milliseconds ?? 0));
  }

  /// `+3d 04:15` / `-02:30` / `null` when the clock is real. For a banner.
  static String? get label {
    if (_offset == Duration.zero) {
      return null;
    }
    final sign = _offset.isNegative ? '-' : '+';
    final total = _offset.abs();
    final hours = total.inHours.remainder(24).toString().padLeft(2, '0');
    final minutes = total.inMinutes.remainder(60).toString().padLeft(2, '0');
    final days = total.inDays;
    return days > 0
        ? '$sign${days}d $hours:$minutes'
        : '$sign$hours:$minutes';
  }
}
