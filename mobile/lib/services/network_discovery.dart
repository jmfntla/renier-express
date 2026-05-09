import 'dart:io';

import 'package:flutter/foundation.dart';

class NetworkDiscovery {
  static const int _port = 3000;
  static const Duration _probeTimeout = Duration(milliseconds: 400);

  /// Scans the device's local subnet for a server on port [_port] and returns
  /// the base URL of the first responding host, or null if none is found.
  static Future<String?> findBackend() async {
    if (kIsWeb) return null;

    final deviceIp = await _localWifiIp();
    if (deviceIp == null) return null;

    final parts = deviceIp.split('.');
    if (parts.length != 4) return null;
    final subnet = '${parts[0]}.${parts[1]}.${parts[2]}';

    _log('Scanning $subnet.0/24 for backend on port $_port…');

    final results = await Future.wait(
      List.generate(254, (i) => _probe('$subnet.${i + 1}')),
    );

    final found = results.whereType<String>().firstOrNull;
    if (found != null) {
      _log('Found backend at $found');
    } else {
      _log('No backend found on subnet $subnet.0/24');
    }
    return found;
  }

  static Future<String?> _probe(String host) async {
    try {
      final socket = await Socket.connect(
        host,
        _port,
        timeout: _probeTimeout,
      );
      socket.destroy();
      return 'http://$host:$_port';
    } catch (_) {
      return null;
    }
  }

  static Future<String?> _localWifiIp() async {
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      for (final iface in interfaces) {
        for (final addr in iface.addresses) {
          final ip = addr.address;
          // Skip Android emulator host-routing range and loopback
          if (!ip.startsWith('10.0.2.') && !ip.startsWith('127.')) {
            return ip;
          }
        }
      }
    } catch (_) {}
    return null;
  }

  static void _log(String message) {
    if (kDebugMode) debugPrint('[NetworkDiscovery] $message');
  }
}
