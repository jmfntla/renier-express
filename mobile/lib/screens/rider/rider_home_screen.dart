import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/app_models.dart';
import '../../providers/session_provider.dart';

class RiderHomeScreen extends ConsumerStatefulWidget {
  const RiderHomeScreen({super.key});

  @override
  ConsumerState<RiderHomeScreen> createState() => _RiderHomeScreenState();
}

class _RiderHomeScreenState extends ConsumerState<RiderHomeScreen> {
  late Future<List<RouteStop>> _routeStopsFuture;

  @override
  void initState() {
    super.initState();
    _routeStopsFuture = _loadRouteStops();
  }

  Future<List<RouteStop>> _loadRouteStops() {
    final session = ref.read(sessionProvider);
    final token = session?.accessToken;
    if (token == null || token.isEmpty) {
      return Future.value(const []);
    }

    return ref.read(backendRepositoryProvider).riderTodayRoute(token);
  }

  Future<void> _refresh() async {
    final future = _loadRouteStops();
    setState(() => _routeStopsFuture = future);
    await future;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Rider Home'),
        actions: [
          IconButton(
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh route',
          ),
          TextButton(
            onPressed: () => ref.read(sessionProvider.notifier).logout(),
            child: const Text('Sign Out'),
          ),
        ],
      ),
      body: FutureBuilder<List<RouteStop>>(
        future: _routeStopsFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('Failed to load route: ${snapshot.error}'),
              ),
            );
          }

          final routeStops = snapshot.data ?? const [];
          return ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      Text('Daily route'),
                      SizedBox(height: 8),
                      Text(
                        'This route list now comes from the backend rider route endpoint.',
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (routeStops.isEmpty)
                const Card(
                  child: ListTile(
                    title: Text('No route assigned today'),
                    subtitle: Text(
                      'Assign and optimize a batch to see ordered stops here.',
                    ),
                  ),
                ),
              for (final stop in routeStops)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Card(
                    child: ListTile(
                      leading: CircleAvatar(child: Text('${stop.sequence}')),
                      title: Text('${stop.type} - ${stop.contactName}'),
                      subtitle: Text('${stop.address}\n${stop.scheduledDate}'),
                      isThreeLine: true,
                      trailing: Text(stop.status),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
