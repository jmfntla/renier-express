/**
 * Create a ready-to-test active rider delivery in Supabase.
 *
 * Usage from backend/:
 *   npm run seed:active-delivery
 *
 * Prerequisite:
 *   npm run seed:supabase
 */

import { createClient, SupabaseClient } from '@supabase/supabase-js';

const serverAuthOptions = {
  auth: {
    autoRefreshToken: false,
    detectSessionInUrl: false,
    persistSession: false,
  },
};

type HubId = 'bulacan' | 'makati';
type OrderStatus =
  | 'confirmed'
  | 'batched'
  | 'assigned'
  | 'picked_up'
  | 'in_transit'
  | 'arrived_at_hub'
  | 'out_for_delivery';

interface ProfileRow {
  id: string;
  email: string;
  full_name: string;
  contact_number: string;
}

interface RiderProfileRow {
  id: string;
  profile_id: string;
}

interface OrderRow {
  id: string;
  reference_code: string;
}

interface BatchRow {
  id: string;
}

async function main() {
  const url = process.env.SUPABASE_URL;
  const key = process.env.SUPABASE_SERVICE_ROLE_KEY;
  if (!url || !key) {
    throw new Error(
      'SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY must be set in backend/.env',
    );
  }

  const client = createClient(url, key, serverAuthOptions);
  const today = new Date().toISOString().slice(0, 10);
  const runToken = Date.now().toString(36).toUpperCase();

  const member = await getProfile(client, 'member@renierexpress.local');
  const rider = await getRiderProfile(client);
  const hub: HubId = 'makati';
  await deletePreviousSmokeData(client);

  const statusFlowOrder = await insertOrder(client, {
    referenceCode: `RE-SMOKE-STATUS-${today.replace(/-/g, '')}-${runToken}`,
    senderId: member.id,
    date: today,
    hub,
    currentStatus: 'assigned',
    recipientName: 'Status Flow Recipient',
    recipientContact: '09170000001',
    pickupAddress: '123 Quezon Ave, Quezon City',
    pickupLatitude: 14.6417,
    pickupLongitude: 121.0342,
    dropoffAddress: '34 Libertad St, Mandaluyong City',
    dropoffLatitude: 14.5792,
    dropoffLongitude: 121.0359,
    itemDescription: 'Seeded status-flow parcel',
  });

  const podOrder = await insertOrder(client, {
    referenceCode: `RE-SMOKE-POD-${today.replace(/-/g, '')}-${runToken}`,
    senderId: member.id,
    date: today,
    hub,
    currentStatus: 'out_for_delivery',
    recipientName: 'POD Ready Recipient',
    recipientContact: '09170000002',
    pickupAddress: '675 EDSA, Makati City',
    pickupLatitude: 14.5547,
    pickupLongitude: 121.0244,
    dropoffAddress: 'Ayala Center, Makati',
    dropoffLatitude: 14.5515,
    dropoffLongitude: 121.025,
    itemDescription: 'Seeded POD smoke parcel',
  });

  const batch = await insertBatch(client, {
    date: today,
    hub,
    riderProfileId: rider.id,
    stopCount: 4,
  });

  const statusPickupStop = await insertStop(client, {
    orderId: statusFlowOrder.id,
    batchId: batch.id,
    type: 'pickup',
    sequence: 0,
    date: today,
    hub,
    address: '123 Quezon Ave, Quezon City',
    latitude: 14.6417,
    longitude: 121.0342,
    contactName: member.full_name,
    contactNumber: member.contact_number,
    isCompleted: false,
  });

  const statusDeliveryStop = await insertStop(client, {
    orderId: statusFlowOrder.id,
    batchId: batch.id,
    type: 'delivery',
    sequence: 1,
    date: today,
    hub,
    address: '34 Libertad St, Mandaluyong City',
    latitude: 14.5792,
    longitude: 121.0359,
    contactName: 'Status Flow Recipient',
    contactNumber: '09170000001',
    isCompleted: false,
  });

  const podPickupStop = await insertStop(client, {
    orderId: podOrder.id,
    batchId: batch.id,
    type: 'pickup',
    sequence: 2,
    date: today,
    hub,
    address: '675 EDSA, Makati City',
    latitude: 14.5547,
    longitude: 121.0244,
    contactName: member.full_name,
    contactNumber: member.contact_number,
    isCompleted: true,
  });

  const podDeliveryStop = await insertStop(client, {
    orderId: podOrder.id,
    batchId: batch.id,
    type: 'delivery',
    sequence: 3,
    date: today,
    hub,
    address: 'Ayala Center, Makati',
    latitude: 14.5515,
    longitude: 121.025,
    contactName: 'POD Ready Recipient',
    contactNumber: '09170000002',
    isCompleted: false,
  });

  await insertHistory(client, statusFlowOrder.id, [
    ['confirmed', 'Booking confirmed for mobile smoke test'],
    ['batched', 'Seeded into smoke-test batch'],
    ['assigned', 'Assigned to seeded rider'],
  ]);

  await insertHistory(client, podOrder.id, [
    ['confirmed', 'Booking confirmed for POD smoke test'],
    ['batched', 'Seeded into smoke-test batch'],
    ['assigned', 'Assigned to seeded rider'],
    ['picked_up', 'Seed advanced to pickup completed'],
    ['in_transit', 'Seed advanced to in transit'],
    ['arrived_at_hub', 'Seed advanced to hub arrival'],
    ['out_for_delivery', 'Ready for POD smoke test'],
  ]);

  console.log('Active rider test data seeded.');
  console.log(`Date: ${today}`);
  console.log(`Batch: ${batch.id}`);
  console.log(
    `Status flow order: ${statusFlowOrder.reference_code} (${statusFlowOrder.id})`,
  );
  console.log(`  Pickup stop: ${statusPickupStop.id}`);
  console.log(`  Delivery stop: ${statusDeliveryStop.id}`);
  console.log(
    `POD-ready order: ${podOrder.reference_code} (${podOrder.id})`,
  );
  console.log(`  Pickup stop: ${podPickupStop.id}`);
  console.log(`  Delivery stop: ${podDeliveryStop.id}`);
  console.log(
    'Login as rider@renierexpress.local / rider123, then tap Continue Delivery.',
  );
  console.log(
    'Expected: first stop opens status-flow execution, and a second stop is already ready for POD.',
  );
}

async function deletePreviousSmokeData(client: SupabaseClient) {
  const { data: smokeOrders, error } = await client
    .from('orders')
    .select('id,reference_code')
    .like('reference_code', 'RE-SMOKE-%')
    .returns<OrderRow[]>();
  if (error) throw error;
  if (!smokeOrders || smokeOrders.length == 0) {
    return;
  }

  const orderIds = smokeOrders.map((order) => order.id);
  const { data: smokeStops, error: stopError } = await client
    .from('stops')
    .select('batch_id')
    .in('order_id', orderIds)
    .returns<Array<{ batch_id: string | null }>>();
  if (stopError) throw stopError;

  const batchIds = Array.from(
    new Set(
      (smokeStops ?? [])
        .map((stop) => stop.batch_id)
        .filter((batchId): batchId is string => batchId != null),
    ),
  );

  const deleteOps = [
    client.from('order_status_history').delete().in('order_id', orderIds),
    client.from('proof_of_delivery').delete().in('order_id', orderIds),
    client.from('ai_training_data').delete().in('order_id', orderIds),
    client.from('stops').delete().in('order_id', orderIds),
    client.from('orders').delete().in('id', orderIds),
  ];

  for (const op of deleteOps) {
    const { error: deleteError } = await op;
    if (deleteError) throw deleteError;
  }

  if (batchIds.length > 0) {
    const { error: batchDeleteError } = await client
      .from('batches')
      .delete()
      .in('id', batchIds);
    if (batchDeleteError) throw batchDeleteError;
  }
}

async function getProfile(client: SupabaseClient, email: string) {
  const { data, error } = await client
    .from('profiles')
    .select('id,email,full_name,contact_number')
    .eq('email', email)
    .maybeSingle<ProfileRow>();
  if (error) throw error;
  if (!data) {
    throw new Error(`Missing seeded profile ${email}. Run npm run seed:supabase.`);
  }
  return data;
}

async function getRiderProfile(client: SupabaseClient) {
  const { data, error } = await client
    .from('rider_profiles')
    .select('id,profile_id,profiles!inner(email)')
    .eq('profiles.email', 'rider@renierexpress.local')
    .maybeSingle<RiderProfileRow>();
  if (error) throw error;
  if (!data) {
    throw new Error(
      'Missing seeded rider profile. Run npm run seed:supabase first.',
    );
  }
  return data;
}

async function insertOrder(
  client: SupabaseClient,
  input: {
    referenceCode: string;
    senderId: string;
    date: string;
    hub: HubId;
    currentStatus: OrderStatus;
    recipientName: string;
    recipientContact: string;
    pickupAddress: string;
    pickupLatitude: number;
    pickupLongitude: number;
    dropoffAddress: string;
    dropoffLatitude: number;
    dropoffLongitude: number;
    itemDescription: string;
  },
) {
  const { data, error } = await client
    .from('orders')
    .insert({
      reference_code: input.referenceCode,
      sender_id: input.senderId,
      recipient_name: input.recipientName,
      recipient_contact: input.recipientContact,
      pickup_address: input.pickupAddress,
      pickup_latitude: input.pickupLatitude,
      pickup_longitude: input.pickupLongitude,
      dropoff_address: input.dropoffAddress,
      dropoff_latitude: input.dropoffLatitude,
      dropoff_longitude: input.dropoffLongitude,
      preferred_pickup_date: input.date,
      preferred_delivery_date: input.date,
      time_window_preference: 'morning',
      item_description: input.itemDescription,
      assigned_hub: input.hub,
      current_status: input.currentStatus,
      failed_attempt_count: 0,
    })
    .select('id,reference_code')
    .single<OrderRow>();
  if (error || !data) throw error ?? new Error('insert order failed');
  return data;
}

async function insertBatch(
  client: SupabaseClient,
  input: { date: string; hub: HubId; riderProfileId: string; stopCount: number },
) {
  const { data, error } = await client
    .from('batches')
    .insert({
      batch_date: input.date,
      assigned_hub: input.hub,
      assigned_rider_id: input.riderProfileId,
      cluster_label: 0,
      is_manually_created: true,
      is_confirmed: true,
      is_route_optimized: true,
      stop_count: input.stopCount,
    })
    .select('id')
    .single<BatchRow>();
  if (error || !data) throw error ?? new Error('insert batch failed');
  return data;
}

async function insertStop(
  client: SupabaseClient,
  input: {
    orderId: string;
    batchId: string;
    type: 'pickup' | 'delivery';
    sequence: number;
    date: string;
    hub: HubId;
    address: string;
    latitude: number;
    longitude: number;
    contactName: string;
    contactNumber: string;
    isCompleted: boolean;
  },
) {
  const completedAt = input.isCompleted ? new Date().toISOString() : null;
  const { data, error } = await client
    .from('stops')
    .insert({
      order_id: input.orderId,
      type: input.type,
      scheduled_date: input.date,
      address: input.address,
      latitude: input.latitude,
      longitude: input.longitude,
      contact_name: input.contactName,
      contact_number: input.contactNumber,
      batch_id: input.batchId,
      route_sequence_index: input.sequence,
      assigned_hub: input.hub,
      is_completed: input.isCompleted,
      completed_at: completedAt,
      time_window_preference: 'morning',
      is_priority: false,
    })
    .select('id')
    .single<{ id: string }>();
  if (error || !data) throw error ?? new Error('insert stop failed');
  return data;
}

async function insertHistory(
  client: SupabaseClient,
  orderId: string,
  transitions: Array<[OrderStatus, string]>,
) {
  let fromStatus: OrderStatus | null = null;
  for (const [toStatus, remarks] of transitions) {
    const { error } = await client.from('order_status_history').insert({
      order_id: orderId,
      from_status: fromStatus,
      to_status: toStatus,
      remarks,
    });
    if (error) throw error;
    fromStatus = toStatus;
  }
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
