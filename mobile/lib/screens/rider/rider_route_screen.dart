import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/app_models.dart';
import '../../providers/session_provider.dart';
import '../../widgets/app_ui.dart';

class RiderRouteScreen extends ConsumerStatefulWidget {
  const RiderRouteScreen({super.key});

  @override
  ConsumerState<RiderRouteScreen> createState() => _RiderRouteScreenState();
}

class _RiderRouteScreenState extends ConsumerState<RiderRouteScreen> {
  late Future<List<RouteStop>> _routeFuture;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _routeFuture = _load();
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 15),
      (_) => _refresh(),
    );
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<List<RouteStop>> _load() {
    final token = ref.read(sessionProvider)?.accessToken;
    if (token == null || token.isEmpty) {
      return Future.value(const []);
    }
    return ref.read(backendRepositoryProvider).riderTodayRoute(token);
  }

  Future<void> _refresh() async {
    final future = _load();
    if (!mounted) {
      return;
    }
    setState(() {
      _routeFuture = future;
    });
    await future;
  }

  Future<void> _openActions(RouteStop stop) async {
    await context.push(
      '/rider/execute/${stop.orderId}/${stop.stopId}',
      extra: stop,
    );
    if (mounted) {
      await _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppShell(
      child: FutureBuilder<List<RouteStop>>(
        future: _routeFuture,
        builder: (context, snapshot) {
          final stops = snapshot.data ?? const <RouteStop>[];
          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                CenteredTitleBar(
                  title: 'Today\'s Route',
                  leading: IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(
                      Icons.arrow_back_ios_new_rounded,
                      size: 18,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                  child: snapshot.connectionState == ConnectionState.waiting
                      ? const Padding(
                          padding: EdgeInsets.symmetric(vertical: 48),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      : snapshot.hasError
                      ? EmptyStateCard(
                          icon: Icons.error_outline_rounded,
                          title: 'Unable to load route',
                          message: '${snapshot.error}',
                        )
                      : stops.isEmpty
                      ? const EmptyStateCard(
                          icon: Icons.route_rounded,
                          title: 'No assigned route today',
                          message:
                              'Optimized rider batches will appear here once assigned.',
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Stops in sequence',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: 12),
                            ...stops.map(
                              (stop) => Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: SurfaceCard(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          CircleAvatar(
                                            radius: 16,
                                            child: Text('${stop.sequence}'),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  '${stop.type} - ${stop.contactName}',
                                                  style: Theme.of(
                                                    context,
                                                  ).textTheme.titleMedium,
                                                ),
                                                const SizedBox(height: 2),
                                                Text(stop.address),
                                              ],
                                            ),
                                          ),
                                          InfoPill(
                                            label: stop.status,
                                            backgroundColor: stop.isCompleted
                                                ? const Color(0xFFE8FFF2)
                                                : const Color(0xFFFFF4E8),
                                            foregroundColor: stop.isCompleted
                                                ? const Color(0xFF0E9F6E)
                                                : const Color(0xFFD97706),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 12),
                                      Text(
                                        'Batch ${stop.batchId} - ${stop.scheduledDate}',
                                        style: Theme.of(
                                          context,
                                        ).textTheme.bodySmall,
                                      ),
                                      const SizedBox(height: 12),
                                      Align(
                                        alignment: Alignment.centerRight,
                                        child: OutlinedButton(
                                          onPressed: () => _openActions(stop),
                                          child: const Text('Open Stop'),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
