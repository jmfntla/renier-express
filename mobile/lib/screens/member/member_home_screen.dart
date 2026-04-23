import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/app_models.dart';
import '../../providers/session_provider.dart';

class MemberHomeScreen extends ConsumerStatefulWidget {
  const MemberHomeScreen({super.key});

  @override
  ConsumerState<MemberHomeScreen> createState() => _MemberHomeScreenState();
}

class _MemberHomeScreenState extends ConsumerState<MemberHomeScreen> {
  late Future<List<BookingSummary>> _bookingsFuture;

  @override
  void initState() {
    super.initState();
    _bookingsFuture = _loadBookings();
  }

  Future<List<BookingSummary>> _loadBookings() {
    final session = ref.read(sessionProvider);
    final token = session?.accessToken;
    if (token == null || token.isEmpty) {
      return Future.value(const []);
    }

    return ref.read(backendRepositoryProvider).memberBookings(token);
  }

  Future<void> _refresh() async {
    final future = _loadBookings();
    setState(() => _bookingsFuture = future);
    await future;
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(sessionProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text('Member Home - ${user?.fullName ?? ''}'),
        actions: [
          IconButton(
            onPressed: _refresh,
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh bookings',
          ),
          TextButton(
            onPressed: () => ref.read(sessionProvider.notifier).logout(),
            child: const Text('Sign Out'),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await context.push('/member/bookings/new');
          if (mounted) {
            await _refresh();
          }
        },
        label: const Text('New Booking'),
        icon: const Icon(Icons.add),
      ),
      body: FutureBuilder<List<BookingSummary>>(
        future: _bookingsFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('Failed to load bookings: ${snapshot.error}'),
              ),
            );
          }

          final bookings = snapshot.data ?? const [];
          return ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                      Text('Sprint 2 member flow'),
                      SizedBox(height: 8),
                      Text(
                        'Bookings now come from the live backend while keeping the same member navigation contract.',
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (bookings.isEmpty)
                const Card(
                  child: ListTile(
                    title: Text('No bookings yet'),
                    subtitle: Text(
                      'Create a booking to start the delivery flow.',
                    ),
                  ),
                ),
              for (final booking in bookings)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Card(
                    child: ListTile(
                      title: Text(booking.referenceCode),
                      subtitle: Text(
                        '${booking.recipientName} - ${booking.status}',
                      ),
                      trailing: Text(booking.deliveryDate),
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
