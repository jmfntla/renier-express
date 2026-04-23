import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../providers/session_provider.dart';

class MemberHomeScreen extends ConsumerWidget {
  const MemberHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bookings = ref.watch(demoRepositoryProvider).memberBookings();
    final user = ref.watch(sessionProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text('Member Home · ${user?.fullName ?? ''}'),
        actions: [
          TextButton(
            onPressed: () => ref.read(sessionProvider.notifier).logout(),
            child: const Text('Sign Out'),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.go('/member/bookings/new'),
        label: const Text('New Booking'),
        icon: const Icon(Icons.add),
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
                  Text('Sprint 1 thin slice'),
                  SizedBox(height: 8),
                  Text('Create booking, view booking list, and follow status changes through the delivery lifecycle.'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          for (final booking in bookings)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Card(
                child: ListTile(
                  title: Text(booking.referenceCode),
                  subtitle: Text('${booking.recipientName} · ${booking.status}'),
                  trailing: Text(booking.deliveryDate),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
