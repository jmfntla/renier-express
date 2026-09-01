import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/session_provider.dart';

/// Invisible widget mounted in the rider shell that retries deliveries queued
/// while offline.
///
/// Riders lose signal constantly — basements, lifts, warehouses — and the app
/// previously had no write path for that: a failed proof of delivery lost the
/// photo and signature outright. Captures are now persisted at the moment they
/// are taken, and this drains the queue as soon as the network is back.
class PodOutboxDrainer extends ConsumerStatefulWidget {
  const PodOutboxDrainer({super.key});

  static const retryInterval = Duration(seconds: 45);

  @override
  ConsumerState<PodOutboxDrainer> createState() => _PodOutboxDrainerState();
}

class _PodOutboxDrainerState extends ConsumerState<PodOutboxDrainer> {
  Timer? _timer;
  bool _draining = false;

  @override
  void initState() {
    super.initState();
    // Try immediately on mount: the common case is the app being reopened once
    // the rider is back in coverage.
    unawaited(_drain());
    _timer = Timer.periodic(
      PodOutboxDrainer.retryInterval,
      (_) => unawaited(_drain()),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _drain() async {
    if (_draining) {
      return;
    }

    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return;
    }

    _draining = true;
    try {
      final outbox = ref.read(podOutboxProvider);
      if ((await outbox.pending()).isEmpty) {
        return;
      }

      final sent = await outbox.drain(
        accessToken: token,
        repository: ref.read(backendRepositoryProvider),
        uploadService: ref.read(uploadServiceProvider),
      );

      if (sent > 0 && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              sent == 1
                  ? 'A delivery saved offline has been submitted.'
                  : '$sent deliveries saved offline have been submitted.',
            ),
          ),
        );
      }
    } catch (_) {
      // Still offline, or the server is unreachable. The queue is untouched
      // and the next tick tries again.
    } finally {
      _draining = false;
    }
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
