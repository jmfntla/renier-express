import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/session_provider.dart';

class AdminHomeScreen extends ConsumerWidget {
  const AdminHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final batches = ref.watch(demoRepositoryProvider).batches();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin Home'),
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
                  Text('Admin workflow'),
                  SizedBox(height: 8),
                  Text('Pending-member approval, batch generation, and route confirmation live here in the Sprint 1 shell.'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          for (final batch in batches)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Card(
                child: ListTile(
                  title: Text(batch.id),
                  subtitle: Text('${batch.hub} · ${batch.stopCount} stops'),
                  trailing: Text(batch.status),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
