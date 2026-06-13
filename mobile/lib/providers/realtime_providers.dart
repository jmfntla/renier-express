import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'session_provider.dart';

/// Emits a void event whenever any row in `orders` visible to the current
/// user changes (insert, update, or delete). RLS ensures the client only
/// receives events for rows it is authorized to see.
final ordersChangesProvider = StreamProvider.autoDispose<void>((ref) {
  return _tableChangesStream(ref, table: 'orders');
});

/// Emits on changes to `order_status_history`.
final orderStatusHistoryChangesProvider = StreamProvider.autoDispose<void>((
  ref,
) {
  return _tableChangesStream(ref, table: 'order_status_history');
});

/// Emits on changes to `stops`.
final stopsChangesProvider = StreamProvider.autoDispose<void>((ref) {
  return _tableChangesStream(ref, table: 'stops');
});

/// Emits on changes to `batches`.
final batchesChangesProvider = StreamProvider.autoDispose<void>((ref) {
  return _tableChangesStream(ref, table: 'batches');
});

/// Emits on changes to `notifications`.
final notificationsChangesProvider = StreamProvider.autoDispose<void>((ref) {
  return _tableChangesStream(ref, table: 'notifications');
});

/// Emits on changes to `proof_of_delivery`.
final proofOfDeliveryChangesProvider = StreamProvider.autoDispose<void>((ref) {
  return _tableChangesStream(ref, table: 'proof_of_delivery');
});

/// Emits on changes to `proof_of_pickup`.
final proofOfPickupChangesProvider = StreamProvider.autoDispose<void>((ref) {
  return _tableChangesStream(ref, table: 'proof_of_pickup');
});

/// Emits on changes to `rider_locations`.
final riderLocationsChangesProvider = StreamProvider.autoDispose<void>((ref) {
  return _tableChangesStream(ref, table: 'rider_locations');
});

Stream<void> _tableChangesStream(Ref ref, {required String table}) {
  // Re-subscribe whenever the session changes (login/logout).
  ref.watch(sessionProvider);

  final controller = StreamController<void>.broadcast();
  final client = Supabase.instance.client;

  // Use a per-table channel so we can re-subscribe per provider.
  final channel = client.channel('public:$table');

  channel
      .onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: table,
        callback: (_) {
          if (!controller.isClosed) {
            controller.add(null);
          }
        },
      )
      .subscribe();

  ref.onDispose(() {
    unawaited(client.removeChannel(channel));
    controller.close();
  });

  return controller.stream;
}
