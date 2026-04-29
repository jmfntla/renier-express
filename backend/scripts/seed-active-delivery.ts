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

  const order = await insertOrder(client, {
    referenceCode: `RE-SMOKE-${today.replace(/-/g, '')}-${runToken}`,
    senderId: member.id,
    date: today,
    hub,
  });

  const batch = await insertBatch(client, {
    date: today,
    hub,
    riderProfileId: rider.id,
  });

  const pickupStop = await insertStop(client, {
    orderId: order.id,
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
    isCompleted: true,
  });

  const deliveryStop = await insertStop(client, {
    orderId: order.id,
    batchId: batch.id,
    type: 'delivery',
    sequence: 1,
    date: today,
    hub,
    address: 'Ayala Center, Makati',
    latitude: 14.5515,
    longitude: 121.025,
    contactName: 'Smoke Test Recipient',
    contactNumber: '09171234567',
    isCompleted: false,
  });

  await insertHistory(client, order.id, [
    ['confirmed', 'Booking confirmed for mobile smoke test'],
    ['batched', 'Seeded into smoke-test batch'],
    ['assigned', 'Assigned to seeded rider'],
    ['out_for_delivery', 'Ready for POD smoke test'],
  ]);

  console.log('Active delivery seeded.');
  console.log(`Date: ${today}`);
  console.log(`Order: ${order.reference_code} (${order.id})`);
  console.log(`Batch: ${batch.id}`);
  console.log(`Pickup stop: ${pickupStop.id}`);
  console.log(`Delivery stop: ${deliveryStop.id}`);
  console.log('Login as rider@renierexpress.local / rider123 to test POD.');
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
  },
) {
  const { data, error } = await client
    .from('orders')
    .insert({
      reference_code: input.referenceCode,
      sender_id: input.senderId,
      recipient_name: 'Smoke Test Recipient',
      recipient_contact: '09171234567',
      pickup_address: '123 Quezon Ave, Quezon City',
      pickup_latitude: 14.6417,
      pickup_longitude: 121.0342,
      dropoff_address: 'Ayala Center, Makati',
      dropoff_latitude: 14.5515,
      dropoff_longitude: 121.025,
      preferred_pickup_date: input.date,
      preferred_delivery_date: input.date,
      time_window_preference: 'morning',
      item_description: 'Seeded smoke-test parcel',
      assigned_hub: input.hub,
      current_status: 'out_for_delivery',
      failed_attempt_count: 0,
    })
    .select('id,reference_code')
    .single<OrderRow>();
  if (error || !data) throw error ?? new Error('insert order failed');
  return data;
}

async function insertBatch(
  client: SupabaseClient,
  input: { date: string; hub: HubId; riderProfileId: string },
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
      stop_count: 2,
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
