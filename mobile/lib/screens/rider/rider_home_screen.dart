import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/session_provider.dart';

class RiderHomeScreen extends ConsumerWidget {
  const RiderHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final routeStops = ref.watch(demoRepositoryProvider).routeStops();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Rider Home'),
        actions: [
          TextButton(
            onPressed: () => ref.read(sessionProvider.notifier).logout(),
            child: const Text('Sign Out'),
          ),
        ],
      ),
      body: ListView(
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
                  Text('This shell covers the ordered route list, failed attempt flow, and POD handoff for Sprint 1.'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          for (final stop in routeStops)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Card(
                child: ListTile(
                  leading: CircleAvatar(child: Text('${stop.sequence}')),
                  title: Text('${stop.type} · ${stop.contactName}'),
                  subtitle: Text(stop.address),
                  trailing: Text(stop.status),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
