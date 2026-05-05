/**
 * Seed a clean sandbox for manual system testing.
 *
 * Usage from backend/:
 *   npm run seed:sandbox                        # seeds for today
 *   npm run seed:sandbox -- --date 2026-05-04   # seeds for a specific date
 *
 * What this creates:
 *   - 3 riders  (rider@, rider.north@, rider.south@renierexpress.local / rider123)
 *   - 4 members (member@, member.bulk@, member.west@, member.collector@renierexpress.local / member123)
 *   - ~32 confirmed orders across 3 geographic clusters + noise, all scheduled
 *     for the sandbox date — ready for batch generation via the admin UI
 *   - Writes DEV_DATE_OVERRIDE=<date> to .env.sandbox (see instructions below)
 *
 * To reseed cleanly: just re-run the script. All RE-SANDBOX- prefixed data is
 * deleted and rebuilt on every run.
 *
 * Date override for rider testing:
 *   Add  DEV_DATE_OVERRIDE=<sandbox-date>  to your backend/.env, then restart
 *   the backend. The rider "today" route will serve batches for that date.
 *   Remove the line (or leave it blank) to go back to the real date.
 */

import { createClient, SupabaseClient } from '@supabase/supabase-js';
import { writeFileSync } from 'fs';
import { join } from 'path';

const serverAuthOptions = {
  auth: {
    autoRefreshToken: false,
    detectSessionInUrl: false,
    persistSession: false,
  },
};

type UserRole = 'admin' | 'member' | 'rider';
type RegistrationStatus = 'pending' | 'approved' | 'rejected';
type HubId = 'bulacan' | 'makati';
type TimeWindow = 'morning' | 'afternoon' | 'evening';

interface SeedUser {
  email: string;
  password: string;
  fullName: string;
  contactNumber: string;
  role: UserRole;
  registrationStatus: RegistrationStatus;
  coverageZone?: string[];
  vehiclePlate?: string;
}

interface ProfileRow {
  id: string;
  email: string;
  full_name: string;
  contact_number: string;
  role: UserRole;
}

interface RiderProfileRow {
  id: string;
  profile_id: string;
}

interface OrderRow {
  id: string;
  reference_code: string;
}

interface SandboxOrder {
  referenceCode: string;
  senderEmail: string;
  recipientName: string;
  recipientContact: string;
  pickupAddress: string;
  pickupLat: number;
  pickupLng: number;
  dropoffAddress: string;
  dropoffLat: number;
  dropoffLng: number;
  sandboxDate: string;
  timeWindow: TimeWindow;
  itemDescription: string;
  assignedHub: HubId;
}

// ─── Users ──────────────────────────────────────────────────────────────────

// Accounts that exist ONLY in the sandbox seed (not in seed-demo-system.ts).
// These are deleted on every cleanup so stale accounts don't accumulate.
// Shared accounts (admin@, rider@, rider.north@, member@, member.bulk@) are
// intentionally excluded — they belong to the demo seed too.
const SANDBOX_EXCLUSIVE_EMAILS = [
  'rider.south@renierexpress.local',
  'member.west@renierexpress.local',
  'member.collector@renierexpress.local',
];

const seedUsers: SeedUser[] = [
  {
    email: 'admin@renierexpress.local',
    password: 'admin123',
    fullName: 'Admin User',
    contactNumber: '09170000001',
    role: 'admin',
    registrationStatus: 'approved',
  },
  {
    email: 'rider@renierexpress.local',
    password: 'rider123',
    fullName: 'Rider User',
    contactNumber: '09170000002',
    role: 'rider',
    registrationStatus: 'approved',
    coverageZone: [
      'Metro Manila Central',
      'Manila',
      'Quezon City',
      'Pasig',
      'Mandaluyong',
      'San Juan',
      'Marikina',
    ],
    vehiclePlate: 'ABC-1234',
  },
  {
    email: 'rider.north@renierexpress.local',
    password: 'rider123',
    fullName: 'North Rider',
    contactNumber: '09170000004',
    role: 'rider',
    registrationStatus: 'approved',
    coverageZone: ['Bulacan', 'North Metro Manila'],
    vehiclePlate: 'NTH-2208',
  },
  {
    email: 'rider.south@renierexpress.local',
    password: 'rider123',
    fullName: 'South Rider',
    contactNumber: '09170000009',
    role: 'rider',
    registrationStatus: 'approved',
    coverageZone: [
      'Muntinlupa',
      'Paranaque',
      'Las Pinas',
      'Cavite',
      'Imus',
      'Bacoor',
      'Dasmarinas',
    ],
    vehiclePlate: 'STH-4499',
  },
  {
    email: 'member@renierexpress.local',
    password: 'member123',
    fullName: 'Member User',
    contactNumber: '09170000003',
    role: 'member',
    registrationStatus: 'approved',
  },
  {
    email: 'member.bulk@renierexpress.local',
    password: 'member123',
    fullName: 'Bulk Sender Co.',
    contactNumber: '09170000005',
    role: 'member',
    registrationStatus: 'approved',
  },
  {
    email: 'member.west@renierexpress.local',
    password: 'member123',
    fullName: 'West Member',
    contactNumber: '09170000010',
    role: 'member',
    registrationStatus: 'approved',
  },
  {
    email: 'member.collector@renierexpress.local',
    password: 'member123',
    fullName: 'Collector Member',
    contactNumber: '09170000011',
    role: 'member',
    registrationStatus: 'approved',
  },
];

// ─── Coordinate helpers ──────────────────────────────────────────────────────

// Returns a deterministic offset so the seed is reproducible across runs.
// `slot` is just a 0-based index within a cluster to spread the stops out.
function jitter(base: number, slot: number, spread: number): number {
  const offsets = [-0.004, -0.003, -0.002, -0.001, 0, 0.001, 0.002, 0.003, 0.004, 0.005,
                   -0.005, -0.0035, 0.0025, -0.0015, 0.0045];
  return Math.round((base + offsets[slot % offsets.length] * (spread / 0.005)) * 100000) / 100000;
}

// ─── Order definitions ───────────────────────────────────────────────────────
//
// Three tight clusters (all stops within ~2–3 km of each other — well within
// DBSCAN eps_km=3) plus a handful of noise stops scattered too far apart to
// form a cluster on their own.
//
// All orders use sandboxDate for both pickup and delivery (same-day, test mode).
// This keeps the seed simple: one batch generate call for one date covers
// everything.

function buildOrders(sandboxDate: string): SandboxOrder[] {
  const senders = [
    'member@renierexpress.local',
    'member.bulk@renierexpress.local',
    'member.west@renierexpress.local',
    'member.collector@renierexpress.local',
  ];
  const timeWindows: TimeWindow[] = ['morning', 'afternoon', 'evening'];
  const tag = sandboxDate.replace(/-/g, '');

  const orders: SandboxOrder[] = [];
  let seq = 1;

  const push = (
    hub: HubId,
    cluster: string,
    pickupLat: number,
    pickupLng: number,
    dropoffLat: number,
    dropoffLng: number,
    pickupAddress: string,
    dropoffAddress: string,
    slot: number,
  ) => {
    const spread = 0.005;
    orders.push({
      referenceCode: `RE-SANDBOX-${tag}-${String(seq).padStart(3, '0')}`,
      senderEmail: senders[slot % senders.length],
      recipientName: `Sandbox Recipient ${seq}`,
      recipientContact: `0917${String(10000000 + seq).slice(1)}`,
      pickupAddress,
      pickupLat: jitter(pickupLat, slot, spread),
      pickupLng: jitter(pickupLng, slot + 3, spread),
      dropoffAddress,
      dropoffLat: jitter(dropoffLat, slot + 1, spread),
      dropoffLng: jitter(dropoffLng, slot + 5, spread),
      sandboxDate,
      timeWindow: timeWindows[slot % 3],
      itemDescription: `Sandbox parcel ${seq} — ${cluster} cluster`,
      assignedHub: hub,
    });
    seq++;
  };

  // ── Cluster A: Makati / Salcedo–Legazpi Village (~11 stops) ────────────────
  // Center: 14.5547, 121.0244  |  hub: makati
  // Stops are spread within ~500m–800m of each other → well within eps=3km
  const makatiPickups = [
    ['Salcedo Village, Makati', 14.5571, 121.0248],
    ['Legazpi Village, Makati', 14.5532, 121.0142],
    ['Greenbelt 5, Ayala Center, Makati', 14.5513, 121.0205],
    ['Century City Mall, Makati', 14.5568, 121.0137],
    ['Glorietta Mall, Makati', 14.5519, 121.0257],
    ['Ayala Avenue, Makati CBD', 14.5547, 121.0244],
  ] as const;
  const makatiDropoffs = [
    ['Rockwell Center, Makati', 14.5657, 121.0368],
    ['Circuit Makati, Poblacion', 14.5564, 121.0211],
    ['Power Plant Mall, Rockwell', 14.5668, 121.0382],
    ['Karrivin Plaza, Makati', 14.5580, 121.0210],
    ['SM Makati, Makati CBD', 14.5558, 121.0190],
    ['Landmark Makati', 14.5520, 121.0198],
  ] as const;
  for (let i = 0; i < 11; i++) {
    const pu = makatiPickups[i % makatiPickups.length];
    const do_ = makatiDropoffs[i % makatiDropoffs.length];
    push('makati', 'Makati', pu[1], pu[2], do_[1], do_[2], pu[0], do_[0], i);
  }

  // ── Cluster B: BGC / Fort Bonifacio (~10 stops) ────────────────────────────
  // Center: 14.5492, 121.0510  |  hub: makati
  const bgcPickups = [
    ['Bonifacio High Street, BGC', 14.5492, 121.0510],
    ['SM Aura Premier, BGC', 14.5468, 121.0543],
    ['One Bonifacio High Street, BGC', 14.5502, 121.0486],
    ['Burgos Circle, BGC', 14.5527, 121.0497],
    ['The Verve Residences, BGC', 14.5445, 121.0504],
  ] as const;
  const bgcDropoffs = [
    ['McKinley Hill, Taguig', 14.5335, 121.0506],
    ['Venice Grand Canal, McKinley', 14.5363, 121.0519],
    ['Market! Market!, BGC', 14.5501, 121.0460],
    ['Uptown Mall, BGC', 14.5537, 121.0528],
    ['Net Lima, BGC', 14.5472, 121.0521],
  ] as const;
  for (let i = 0; i < 10; i++) {
    const pu = bgcPickups[i % bgcPickups.length];
    const do_ = bgcDropoffs[i % bgcDropoffs.length];
    push('makati', 'BGC', pu[1], pu[2], do_[1], do_[2], pu[0], do_[0], i);
  }

  // ── Cluster C: Bulacan / Marilao–Bocaue corridor (~10 stops) ──────────────
  // Center: 14.7611, 120.9552  |  hub: bulacan
  const bulacanPickups = [
    ['SM City Marilao, Bulacan', 14.7611, 120.9552],
    ['Robinsons Starmills, Pampanga-Bulacan border', 14.7880, 120.9600],
    ['Bocaue Public Market, Bulacan', 14.7975, 120.9289],
    ['Balagtas Town Center, Bulacan', 14.8196, 120.9117],
    ['Guiguinto Junction, Bulacan', 14.8320, 120.8877],
  ] as const;
  const bulacanDropoffs = [
    ['Meycauayan City Hall, Bulacan', 14.7342, 120.9601],
    ['Valenzuela City Market', 14.7001, 120.9830],
    ['Polo, Valenzuela', 14.6893, 120.9710],
    ['Obando Fish Port, Bulacan', 14.7043, 120.9391],
    ['Plaridel Public Market, Bulacan', 14.8871, 120.8551],
  ] as const;
  for (let i = 0; i < 10; i++) {
    const pu = bulacanPickups[i % bulacanPickups.length];
    const do_ = bulacanDropoffs[i % bulacanDropoffs.length];
    push('bulacan', 'Bulacan', pu[1], pu[2], do_[1], do_[2], pu[0], do_[0], i);
  }

  // ── Noise: scattered stops that won't form a cluster ──────────────────────
  // Each is >10km from the nearest cluster center → noise in DBSCAN output
  const noiseStops: Array<[string, number, number, string, number, number, HubId]> = [
    ['Antipolo Cathedral, Antipolo', 14.6258, 121.1764, 'Robinsons Antipolo', 14.6238, 121.1814, 'makati'],
    ['Festival Mall, Alabang, Muntinlupa', 14.4199, 121.0401, 'Alabang Town Center', 14.4182, 121.0340, 'makati'],
    ['SM City Dasmarinas, Cavite', 14.3292, 120.9381, 'Imus City Hall, Cavite', 14.3499, 120.9358, 'makati'],
    ['Malolos City Hall, Bulacan', 14.8434, 120.8112, 'Calumpit Public Market, Bulacan', 14.9148, 120.7627, 'bulacan'],
  ];
  for (let i = 0; i < noiseStops.length; i++) {
    const [pu, puLat, puLng, do_, doLat, doLng, hub] = noiseStops[i];
    push(hub as HubId, 'noise', puLat, puLng, doLat, doLng, pu, do_, i);
  }

  return orders;
}

// ─── DB helpers ──────────────────────────────────────────────────────────────

async function ensureAuthUser(client: SupabaseClient, seed: SeedUser) {
  const existing = await findAuthUserByEmail(client, seed.email);
  if (existing) {
    const { data, error } = await client.auth.admin.updateUserById(existing.id, {
      password: seed.password,
      email_confirm: true,
      user_metadata: { sandbox_seed: true, role: seed.role },
    });
    if (error || !data.user) throw error ?? new Error(`Failed to update auth user ${seed.email}`);
    return data.user;
  }
  const { data, error } = await client.auth.admin.createUser({
    email: seed.email,
    password: seed.password,
    email_confirm: true,
    user_metadata: { sandbox_seed: true, role: seed.role },
  });
  if (error || !data.user) throw error ?? new Error(`Failed to create auth user ${seed.email}`);
  return data.user;
}

async function findAuthUserByEmail(client: SupabaseClient, email: string) {
  for (let page = 1; page <= 20; page++) {
    const { data, error } = await client.auth.admin.listUsers({ page, perPage: 1000 });
    if (error) throw error;
    const match = data.users.find((u) => u.email?.toLowerCase() === email.toLowerCase());
    if (match) return match;
    if (data.users.length < 1000) return undefined;
  }
  return undefined;
}

async function ensureUserProfile(client: SupabaseClient, seed: SeedUser): Promise<ProfileRow> {
  const authUser = await ensureAuthUser(client, seed);
  const row = {
    auth_id: authUser.id,
    role: seed.role,
    full_name: seed.fullName,
    contact_number: seed.contactNumber,
    email: seed.email,
    registration_status: seed.registrationStatus,
    is_active: true,
    rejection_reason: null,
  };

  const { data: byAuthId } = await client
    .from('profiles').select('id').eq('auth_id', authUser.id).maybeSingle<{ id: string }>();
  const existing = byAuthId ?? (await client
    .from('profiles').select('id').ilike('email', seed.email).limit(1).maybeSingle<{ id: string }>()).data;

  if (existing) {
    const { data, error } = await client
      .from('profiles').update(row).eq('id', existing.id)
      .select('id,email,full_name,contact_number,role').single<ProfileRow>();
    if (error || !data) throw error ?? new Error(`Failed to update profile ${seed.email}`);
    console.log(`[profile] updated  ${seed.email}`);
    return data;
  }

  const { data, error } = await client
    .from('profiles').insert(row)
    .select('id,email,full_name,contact_number,role').single<ProfileRow>();
  if (error || !data) throw error ?? new Error(`Failed to insert profile ${seed.email}`);
  console.log(`[profile] inserted ${seed.email}`);
  return data;
}

async function ensureRiderProfile(
  client: SupabaseClient,
  profileId: string,
  seed: SeedUser,
): Promise<RiderProfileRow> {
  const payload = {
    profile_id: profileId,
    coverage_zone: seed.coverageZone ?? [],
    is_available: true,
    vehicle_plate: seed.vehiclePlate ?? null,
    updated_at: new Date().toISOString(),
  };
  const { data: existing } = await client
    .from('rider_profiles').select('id,profile_id').eq('profile_id', profileId).maybeSingle<RiderProfileRow>();
  if (existing) {
    const { data, error } = await client
      .from('rider_profiles').update(payload).eq('id', existing.id)
      .select('id,profile_id').single<RiderProfileRow>();
    if (error || !data) throw error ?? new Error('Failed to update rider profile');
    return data;
  }
  const { data, error } = await client
    .from('rider_profiles').insert(payload).select('id,profile_id').single<RiderProfileRow>();
  if (error || !data) throw error ?? new Error('Failed to insert rider profile');
  return data;
}

async function deletePreviousSandboxData(client: SupabaseClient) {
  // ── Operational data (orders, stops, batches) ──────────────────────────────

  // 1. Find all sandbox orders.
  const { data: sandboxOrders } = await client
    .from('orders').select('id').like('reference_code', 'RE-SANDBOX-%')
    .returns<Array<{ id: string }>>();

  const orderIds = (sandboxOrders ?? []).map((o) => o.id);
  const batchIds = new Set<string>();

  // 2. Collect batch IDs referenced by sandbox stops.
  if (orderIds.length > 0) {
    const { data: sandboxStops } = await client
      .from('stops').select('batch_id').in('order_id', orderIds)
      .returns<Array<{ batch_id: string | null }>>();
    for (const stop of sandboxStops ?? []) {
      if (stop.batch_id) batchIds.add(stop.batch_id);
    }
  }

  // 3. Also pick up any DBSCAN-generated batches from sandbox orders that
  //    may have been assigned cluster_label values outside the 800–899 range
  //    (DBSCAN assigns 0, 1, 2 … automatically). We identify them by
  //    checking which batches have ALL their stops belonging to sandbox orders.
  //    In practice the batch_ids collected from stops above already covers this,
  //    but the cluster_label guard is kept as a secondary safety net.
  const { data: labelBatches } = await client
    .from('batches').select('id')
    .gte('cluster_label', 800).lte('cluster_label', 899)
    .returns<Array<{ id: string }>>();
  for (const batch of labelBatches ?? []) batchIds.add(batch.id);

  // 4. Before deleting batches, null-out batch_id on ALL stops that still
  //    reference those batches. This prevents the FK violation on stops_batch_id_fkey.
  if (batchIds.size > 0) {
    await must(
      client.from('stops').update({ batch_id: null }).in('batch_id', [...batchIds]),
    );
  }

  // 5. Now it is safe to delete sandbox stops, orders, and related records.
  if (orderIds.length > 0) {
    await must(client.from('proof_of_delivery').delete().in('order_id', orderIds));
    await must(client.from('ai_training_data').delete().in('order_id', orderIds));
    await must(client.from('order_status_history').delete().in('order_id', orderIds));
    await must(client.from('stops').delete().in('order_id', orderIds));
    await must(client.from('orders').delete().in('id', orderIds));
  }

  // 6. Batches are now unreferenced — safe to delete.
  if (batchIds.size > 0) {
    await must(client.from('batches').delete().in('id', [...batchIds]));
  }

  if (orderIds.length > 0 || batchIds.size > 0) {
    console.log(`[cleanup] deleted ${orderIds.length} sandbox orders and ${batchIds.size} sandbox batches`);
  }

  // ── Sandbox-exclusive user accounts ────────────────────────────────────────
  // Only removes accounts that don't exist in seed-demo-system.ts.
  // Shared accounts (admin@, rider@, rider.north@, member@, member.bulk@) are left alone.
  let profilesDeleted = 0;
  let authUsersDeleted = 0;

  for (const email of SANDBOX_EXCLUSIVE_EMAILS) {
    const { data: profile } = await client
      .from('profiles').select('id, auth_id')
      .ilike('email', email).limit(1)
      .maybeSingle<{ id: string; auth_id: string | null }>();

    if (!profile) continue;

    // Delete rider_profile if present
    await must(client.from('rider_profiles').delete().eq('profile_id', profile.id));
    // Delete notifications, device tokens
    await must(client.from('notifications').delete().eq('recipient_id', profile.id));
    await must(client.from('device_tokens').delete().eq('profile_id', profile.id));
    // Delete the profile row
    await must(client.from('profiles').delete().eq('id', profile.id));
    profilesDeleted++;

    // Delete Supabase auth user
    if (profile.auth_id) {
      const { error } = await client.auth.admin.deleteUser(profile.auth_id);
      if (error) throw new Error(`Failed to delete auth user ${email}: ${error.message}`);
      authUsersDeleted++;
    }
  }

  if (profilesDeleted > 0) {
    console.log(`[cleanup] deleted ${profilesDeleted} sandbox-exclusive profiles (${authUsersDeleted} auth users)`);
  }
}

async function seedOrders(
  client: SupabaseClient,
  orders: SandboxOrder[],
  profilesByEmail: Map<string, ProfileRow>,
): Promise<Map<string, OrderRow>> {
  const rows = orders.map((order) => ({
    reference_code: order.referenceCode,
    sender_id: profilesByEmail.get(order.senderEmail)!.id,
    recipient_name: order.recipientName,
    recipient_contact: order.recipientContact,
    pickup_address: order.pickupAddress,
    pickup_latitude: order.pickupLat,
    pickup_longitude: order.pickupLng,
    dropoff_address: order.dropoffAddress,
    dropoff_latitude: order.dropoffLat,
    dropoff_longitude: order.dropoffLng,
    preferred_pickup_date: order.sandboxDate,
    preferred_delivery_date: order.sandboxDate,
    time_window_preference: order.timeWindow,
    item_description: order.itemDescription,
    assigned_hub: order.assignedHub,
    current_status: 'confirmed',
    failed_attempt_count: 0,
    payment_status: null,
  }));

  const { data, error } = await client
    .from('orders').insert(rows).select('id,reference_code').returns<OrderRow[]>();
  if (error) throw error;

  const map = new Map<string, OrderRow>();
  for (const row of data ?? []) map.set(row.reference_code, row);
  console.log(`[orders] inserted ${map.size} confirmed orders`);
  return map;
}

async function seedStops(
  client: SupabaseClient,
  orders: SandboxOrder[],
  ordersByRef: Map<string, OrderRow>,
  profilesByEmail: Map<string, ProfileRow>,
) {
  const rows = orders.flatMap((order) => {
    const sender = profilesByEmail.get(order.senderEmail)!;
    const orderRow = ordersByRef.get(order.referenceCode)!;
    return [
      {
        order_id: orderRow.id,
        type: 'pickup',
        scheduled_date: order.sandboxDate,
        address: order.pickupAddress,
        latitude: order.pickupLat,
        longitude: order.pickupLng,
        contact_name: sender.full_name,
        contact_number: sender.contact_number,
        batch_id: null,
        route_sequence_index: null,
        assigned_hub: order.assignedHub,
        is_completed: false,
        completed_at: null,
        rider_remarks: null,
        time_window_preference: order.timeWindow,
        is_priority: false,
      },
      {
        order_id: orderRow.id,
        type: 'delivery',
        scheduled_date: order.sandboxDate,
        address: order.dropoffAddress,
        latitude: order.dropoffLat,
        longitude: order.dropoffLng,
        contact_name: order.recipientName,
        contact_number: order.recipientContact,
        batch_id: null,
        route_sequence_index: null,
        assigned_hub: order.assignedHub,
        is_completed: false,
        completed_at: null,
        rider_remarks: null,
        time_window_preference: order.timeWindow,
        is_priority: false,
      },
    ];
  });

  const { data, error } = await client.from('stops').insert(rows).select('id');
  if (error) throw error;
  console.log(`[stops] inserted ${data?.length ?? 0} stops (pickup + delivery per order)`);
}

async function seedOrderHistory(
  client: SupabaseClient,
  orders: SandboxOrder[],
  ordersByRef: Map<string, OrderRow>,
  profilesByEmail: Map<string, ProfileRow>,
) {
  const rows = orders.map((order) => ({
    order_id: ordersByRef.get(order.referenceCode)!.id,
    from_status: null,
    to_status: 'confirmed',
    changed_by: profilesByEmail.get(order.senderEmail)!.id,
    remarks: 'Sandbox booking confirmed',
    created_at: new Date(`${order.sandboxDate}T07:00:00.000Z`).toISOString(),
  }));

  const { error } = await client.from('order_status_history').insert(rows);
  if (error) throw error;
  console.log(`[order_status_history] inserted ${rows.length}`);
}

async function must<T>(
  promise: PromiseLike<{ data: T | null; error: { message: string } | null }>,
) {
  const { error } = await promise;
  if (error) throw error;
}

// ─── Main ────────────────────────────────────────────────────────────────────

function parseArgs(): { sandboxDate: string; cleanOnly: boolean } {
  const cleanOnly = process.argv.includes('--clean-only');
  const idx = process.argv.indexOf('--date');
  if (idx !== -1 && process.argv[idx + 1]) {
    const raw = process.argv[idx + 1];
    if (!/^\d{4}-\d{2}-\d{2}$/.test(raw)) {
      throw new Error(`--date must be YYYY-MM-DD, got: ${raw}`);
    }
    return { sandboxDate: raw, cleanOnly };
  }
  return { sandboxDate: new Date().toISOString().slice(0, 10), cleanOnly };
}

async function main() {
  const url = process.env.SUPABASE_URL;
  const key = process.env.SUPABASE_SERVICE_ROLE_KEY;
  if (!url || !key) {
    throw new Error('SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY must be set in backend/.env');
  }

  const { sandboxDate, cleanOnly } = parseArgs();
  const client = createClient(url, key, serverAuthOptions);

  if (cleanOnly) {
    console.log('\nCleaning sandbox data...');
    await deletePreviousSandboxData(client);
    console.log('Sandbox data removed. DB is clean.\n');
    return;
  }

  console.log(`\nSandbox date: ${sandboxDate}`);

  await deletePreviousSandboxData(client);

  const profilesByEmail = new Map<string, ProfileRow>();
  for (const seed of seedUsers) {
    const profile = await ensureUserProfile(client, seed);
    profilesByEmail.set(seed.email, profile);
    if (seed.role === 'rider') {
      await ensureRiderProfile(client, profile.id, seed);
    }
  }

  const orders = buildOrders(sandboxDate);
  const ordersByRef = await seedOrders(client, orders, profilesByEmail);
  await seedStops(client, orders, ordersByRef, profilesByEmail);
  await seedOrderHistory(client, orders, ordersByRef, profilesByEmail);

  // Write a .env.sandbox hint file with the date override pre-filled
  const envSandboxPath = join(__dirname, '..', '.env.sandbox');
  writeFileSync(
    envSandboxPath,
    `# Generated by seed:sandbox — add this line to your .env then restart the backend\nDEV_DATE_OVERRIDE=${sandboxDate}\n`,
  );

  const makatiCount = orders.filter((o) => o.assignedHub === 'makati').length;
  const bulacanCount = orders.filter((o) => o.assignedHub === 'bulacan').length;

  console.log('\n─────────────────────────────────────────────────────────────');
  console.log('Sandbox seeded successfully.');
  console.log(`  Orders: ${orders.length} confirmed  (Makati hub: ${makatiCount}, Bulacan hub: ${bulacanCount})`);
  console.log(`  Expected DBSCAN clusters: 3 (Makati CBD, BGC, Bulacan) + noise`);
  console.log('');
  console.log('Logins:');
  console.log('  admin@renierexpress.local        / admin123');
  console.log('  rider@renierexpress.local        / rider123  (Makati)');
  console.log('  rider.north@renierexpress.local  / rider123  (Bulacan)');
  console.log('  rider.south@renierexpress.local  / rider123  (South MM)');
  console.log('  member@renierexpress.local       / member123');
  console.log('  member.bulk@renierexpress.local  / member123');
  console.log('  member.west@renierexpress.local  / member123');
  console.log('  member.collector@renierexpress.local / member123');
  console.log('');
  console.log('Batch generation:');
  console.log(`  POST /admin/batches/generate  { "date": "${sandboxDate}" }`);
  console.log(`  Or use the admin UI → Batch Management → Generate for ${sandboxDate}`);
  console.log('');
  console.log('Rider date override (for testing rider workflow on a future date):');
  console.log(`  1. Add this line to backend/.env:`);
  console.log(`       DEV_DATE_OVERRIDE=${sandboxDate}`);
  console.log(`  2. Restart the backend.`);
  console.log(`  (Hint file written to: .env.sandbox)`);
  console.log(`  To revert: remove or blank out DEV_DATE_OVERRIDE in .env.`);
  console.log('─────────────────────────────────────────────────────────────\n');
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
