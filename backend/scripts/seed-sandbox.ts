/**
 * Seed a clean sandbox for manual system testing.
 *
 * Usage from backend/:
 *   npm run seed:sandbox                        # seeds for today
 *   npm run seed:sandbox -- --date 2026-05-04   # seeds for a specific date
 *
 * What this creates:
 *   - 6 canonical riders (*@renierexpress.local / rider123)
 *   - 4 members (member@, member.bulk@, member.west@, member.collector@renierexpress.local / member123)
 *   - 72 confirmed orders across 6 rider territories with a realistic date mix
 *   - 96 current-day stops total, which yields at least 15 generated stops per rider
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
  pickupDate: string;
  deliveryDate: string;
  timeWindow: TimeWindow;
  itemDescription: string;
  assignedHub: HubId;
}

interface SeedPoint {
  address: string;
  lat: number;
  lng: number;
}

interface SeedArea {
  code: string;
  label: string;
  hub: HubId;
  pickups: SeedPoint[];
  dropoffs: SeedPoint[];
}

// ─── Users ──────────────────────────────────────────────────────────────────

// Accounts that exist ONLY in the sandbox seed (not in seed-demo-system.ts).
// These are deleted on every cleanup so stale accounts don't accumulate.
// Shared baseline accounts and canonical riders are intentionally excluded.
const SANDBOX_EXCLUSIVE_EMAILS = [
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
    email: 'rider.north-luzon@renierexpress.local',
    password: 'rider123',
    fullName: 'North Luzon Rider',
    contactNumber: '09170000005',
    role: 'rider',
    registrationStatus: 'approved',
    coverageZone: [
      'North Luzon',
      'Bulacan',
      'Pampanga',
      'Malolos',
      'Meycauayan',
      'San Jose del Monte',
      'Baliwag',
      'San Fernando',
      'Angeles',
    ],
    vehiclePlate: 'NLZ-1101',
  },
  {
    email: 'rider.north@renierexpress.local',
    password: 'rider123',
    fullName: 'North Metro Rider',
    contactNumber: '09170000004',
    role: 'rider',
    registrationStatus: 'approved',
    coverageZone: [
      'North Metro Manila',
      'Caloocan',
      'Valenzuela',
      'Malabon',
      'Navotas',
      'Novaliches',
      'North Quezon City',
      'Fairview',
    ],
    vehiclePlate: 'NTH-2208',
  },
  {
    email: 'rider@renierexpress.local',
    password: 'rider123',
    fullName: 'Central East Rider',
    contactNumber: '09170000002',
    role: 'rider',
    registrationStatus: 'approved',
    coverageZone: [
      'Central Metro Manila',
      'East Metro Manila',
      'Rizal',
      'Manila',
      'Quezon City',
      'San Juan',
      'Mandaluyong',
      'Pasig',
      'Marikina',
      'Cainta',
      'Taytay',
      'Antipolo',
    ],
    vehiclePlate: 'CEN-3302',
  },
  {
    email: 'rider.makati@renierexpress.local',
    password: 'rider123',
    fullName: 'Makati BGC Rider',
    contactNumber: '09170000008',
    role: 'rider',
    registrationStatus: 'approved',
    coverageZone: [
      'Makati BGC Corridor',
      'Makati',
      'BGC',
      'Bonifacio Global City',
      'Taguig',
      'Pasay',
      'Pateros',
    ],
    vehiclePlate: 'MKT-4404',
  },
  {
    email: 'rider.south@renierexpress.local',
    password: 'rider123',
    fullName: 'South Metro Laguna Rider',
    contactNumber: '09170000009',
    role: 'rider',
    registrationStatus: 'approved',
    coverageZone: [
      'Metro Manila South',
      'Laguna',
      'Paranaque',
      'Las Pinas',
      'Muntinlupa',
      'San Pedro',
      'Binan',
      'Santa Rosa',
      'Cabuyao',
      'Calamba',
    ],
    vehiclePlate: 'STH-5505',
  },
  {
    email: 'rider.cavite@renierexpress.local',
    password: 'rider123',
    fullName: 'Cavite Rider',
    contactNumber: '09170000010',
    role: 'rider',
    registrationStatus: 'approved',
    coverageZone: [
      'Cavite',
      'Bacoor',
      'Imus',
      'Dasmarinas',
      'General Trias',
      'Kawit',
      'Noveleta',
      'Rosario',
      'Tanza',
      'Trece Martires',
      'Silang',
      'Carmona',
      'Makati',
    ],
    vehiclePlate: 'CVT-6606',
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

function jitter(base: number, seed: number, spread: number) {
  const wave = Math.sin(seed * 1.73) + Math.cos(seed * 0.91);
  return Number((base + wave * spread).toFixed(6));
}

function addDays(dateKey: string, offsetDays: number): string {
  const date = new Date(`${dateKey}T00:00:00.000Z`);
  date.setUTCDate(date.getUTCDate() + offsetDays);
  return date.toISOString().slice(0, 10);
}

function buildOrders(sandboxDate: string): SandboxOrder[] {
  const yesterday = addDays(sandboxDate, -1);
  const tomorrow = addDays(sandboxDate, 1);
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

  const serviceMix = [
    {
      pickupDate: yesterday,
      deliveryDate: sandboxDate,
      itemLabel: 'carry-over delivery',
    },
    {
      pickupDate: sandboxDate,
      deliveryDate: tomorrow,
      itemLabel: 'today pickup for tomorrow delivery',
    },
    {
      pickupDate: sandboxDate,
      deliveryDate: sandboxDate,
      itemLabel: 'same-day test route',
    },
  ] as const;

  const areas: SeedArea[] = [
    {
      code: 'BUL',
      label: 'Bulacan North Corridor',
      hub: 'bulacan',
      pickups: [
        { address: 'SM City Marilao, Bulacan', lat: 14.7611, lng: 120.9552 },
        { address: 'Bocaue Public Market, Bulacan', lat: 14.7975, lng: 120.9289 },
        { address: 'Guiguinto Junction, Bulacan', lat: 14.832, lng: 120.8877 },
        { address: 'Malolos Crossing, Bulacan', lat: 14.8434, lng: 120.8112 },
        { address: 'Baliwag Town Center, Bulacan', lat: 14.9547, lng: 120.8985 },
        { address: 'Meycauayan Market, Bulacan', lat: 14.7361, lng: 120.9606 },
      ],
      dropoffs: [
        { address: 'Plaridel Public Market, Bulacan', lat: 14.8871, lng: 120.8551 },
        { address: 'Balagtas Town Center, Bulacan', lat: 14.8196, lng: 120.9117 },
        { address: 'Calumpit Junction, Bulacan', lat: 14.9153, lng: 120.7654 },
        { address: 'Pulilan Municipal Hall, Bulacan', lat: 14.9022, lng: 120.8498 },
        { address: 'Santa Maria Town Proper, Bulacan', lat: 14.8177, lng: 121.0014 },
        { address: 'Malolos Capitol Complex, Bulacan', lat: 14.8467, lng: 120.8108 },
      ],
    },
    {
      code: 'NMET',
      label: 'North Metro Belt',
      hub: 'bulacan',
      pickups: [
        { address: 'Monumento Circle, Caloocan', lat: 14.657, lng: 120.9837 },
        { address: "Valenzuela People's Park, Valenzuela", lat: 14.7004, lng: 120.983 },
        { address: 'SM City Fairview, Quezon City', lat: 14.7349, lng: 121.0563 },
        { address: 'Novaliches Bayan, Quezon City', lat: 14.7206, lng: 121.0402 },
        { address: 'Navotas Fish Port, Navotas', lat: 14.6589, lng: 120.9414 },
        { address: 'Malabon City Hall, Malabon', lat: 14.6685, lng: 120.9562 },
      ],
      dropoffs: [
        { address: 'Bagumbong, Caloocan', lat: 14.7562, lng: 121.0395 },
        { address: 'Tandang Sora, Quezon City', lat: 14.6778, lng: 121.0425 },
        { address: 'Sangandaan, Caloocan', lat: 14.6507, lng: 120.9714 },
        { address: 'North Caloocan City Hall, Caloocan', lat: 14.7565, lng: 121.0446 },
        { address: 'Valenzuela Gateway Complex, Valenzuela', lat: 14.706, lng: 120.9838 },
        { address: 'Tinajeros, Malabon', lat: 14.6693, lng: 120.9544 },
      ],
    },
    {
      code: 'CEN',
      label: 'Central East Metro',
      hub: 'makati',
      pickups: [
        { address: 'The Podium, Mandaluyong', lat: 14.5856, lng: 121.0598 },
        { address: 'Greenhills Shopping Center, San Juan', lat: 14.6045, lng: 121.0483 },
        { address: 'Arcovia City, Pasig', lat: 14.5752, lng: 121.0866 },
        { address: 'Riverbanks Center, Marikina', lat: 14.6346, lng: 121.1028 },
        { address: 'Robinsons Cainta, Rizal', lat: 14.5866, lng: 121.1222 },
        { address: 'SM City East Ortigas, Pasig', lat: 14.6043, lng: 121.1001 },
      ],
      dropoffs: [
        { address: 'Tiendesitas, Pasig', lat: 14.5808, lng: 121.0786 },
        { address: 'Kapitolyo, Pasig', lat: 14.5709, lng: 121.0588 },
        { address: 'Lourdes, Mandaluyong', lat: 14.5825, lng: 121.0426 },
        { address: 'Sta. Lucia East Grand Mall, Cainta', lat: 14.6181, lng: 121.1032 },
        { address: 'SM City Marikina, Marikina', lat: 14.6352, lng: 121.1006 },
        { address: 'Antipolo Cathedral, Antipolo', lat: 14.6258, lng: 121.1764 },
      ],
    },
    {
      code: 'MKT',
      label: 'Makati BGC Corridor',
      hub: 'makati',
      pickups: [
        { address: 'Salcedo Village, Makati', lat: 14.5571, lng: 121.0248 },
        { address: 'Legazpi Village, Makati', lat: 14.5532, lng: 121.0142 },
        { address: 'Bonifacio High Street, BGC', lat: 14.5492, lng: 121.051 },
        { address: 'SM Aura Premier, Taguig', lat: 14.5468, lng: 121.0543 },
        { address: 'Uptown Mall, BGC', lat: 14.5537, lng: 121.0528 },
        { address: 'McKinley Hill, Taguig', lat: 14.5335, lng: 121.0506 },
      ],
      dropoffs: [
        { address: 'Circuit Makati, Makati', lat: 14.5564, lng: 121.0211 },
        { address: 'Power Plant Mall, Makati', lat: 14.5668, lng: 121.0382 },
        { address: 'Market! Market!, Taguig', lat: 14.5501, lng: 121.046 },
        { address: 'Burgos Circle, BGC', lat: 14.5527, lng: 121.0497 },
        { address: 'One Ayala, Makati', lat: 14.5498, lng: 121.0246 },
        { address: 'World Trade Center, Pasay', lat: 14.5416, lng: 120.9822 },
      ],
    },
    {
      code: 'SLAG',
      label: 'South Metro Laguna',
      hub: 'makati',
      pickups: [
        { address: 'Festival Mall, Alabang', lat: 14.4199, lng: 121.0401 },
        { address: 'Alabang Town Center, Muntinlupa', lat: 14.4177, lng: 121.0297 },
        { address: 'SM City BF Paranaque', lat: 14.4558, lng: 121.0399 },
        { address: 'SM Southmall, Las Pinas', lat: 14.4347, lng: 121.0107 },
        { address: 'San Pedro Town Proper, Laguna', lat: 14.358, lng: 121.0578 },
        { address: 'Paseo de Santa Rosa, Laguna', lat: 14.3119, lng: 121.0793 },
      ],
      dropoffs: [
        { address: 'Binan Central Mall, Laguna', lat: 14.3287, lng: 121.0828 },
        { address: 'Cabuyao Town Plaza, Laguna', lat: 14.2763, lng: 121.1248 },
        { address: 'SM City Calamba, Laguna', lat: 14.2116, lng: 121.164 },
        { address: 'SM Center Muntinlupa', lat: 14.3796, lng: 121.0467 },
        { address: 'Baclaran Heritage Corridor, Paranaque', lat: 14.5292, lng: 120.9931 },
        { address: 'Sucat Interchange, Paranaque', lat: 14.4588, lng: 121.0461 },
      ],
    },
    {
      code: 'CVT',
      label: 'Cavite Growth Corridor',
      hub: 'makati',
      pickups: [
        { address: 'SM City Bacoor, Cavite', lat: 14.4587, lng: 120.9572 },
        { address: 'Robinsons Place Imus, Cavite', lat: 14.4297, lng: 120.9369 },
        { address: 'SM City Dasmarinas, Cavite', lat: 14.3292, lng: 120.9381 },
        { address: 'General Trias Public Market, Cavite', lat: 14.3869, lng: 120.8816 },
        { address: 'Kawit Town Proper, Cavite', lat: 14.4444, lng: 120.9047 },
        { address: 'Carmona Exit, Cavite', lat: 14.3131, lng: 121.0574 },
      ],
      dropoffs: [
        { address: 'Imus City Plaza, Cavite', lat: 14.4292, lng: 120.9361 },
        { address: 'Bacoor Talaba District, Cavite', lat: 14.4581, lng: 120.9458 },
        { address: 'Trece Martires City Hall, Cavite', lat: 14.281, lng: 120.8685 },
        { address: 'Silang Junction, Cavite', lat: 14.2304, lng: 120.9758 },
        { address: 'Noveleta Town Center, Cavite', lat: 14.4264, lng: 120.8795 },
        { address: 'Rosario EPZA Junction, Cavite', lat: 14.4113, lng: 120.8583 },
      ],
    },
  ];

  const push = (
    area: SeedArea,
    pickup: SeedPoint,
    dropoff: SeedPoint,
    slot: number,
    pickupDate: string,
    deliveryDate: string,
    itemLabel: string,
  ) => {
    const spread = 0.0024 + (slot % 3) * 0.00035;
    orders.push({
      referenceCode: `RE-SANDBOX-${tag}-${String(seq).padStart(3, '0')}`,
      senderEmail: senders[slot % senders.length],
      recipientName: `Sandbox Recipient ${seq}`,
      recipientContact: `0917${String(4300000 + seq).padStart(7, '0')}`,
      pickupAddress: pickup.address,
      pickupLat: jitter(pickup.lat, slot + 1, spread),
      pickupLng: jitter(pickup.lng, slot + 11, spread),
      dropoffAddress: dropoff.address,
      dropoffLat: jitter(dropoff.lat, slot + 21, spread),
      dropoffLng: jitter(dropoff.lng, slot + 31, spread),
      pickupDate,
      deliveryDate,
      timeWindow: timeWindows[slot % timeWindows.length],
      itemDescription: `${area.label} ${itemLabel} parcel ${String((slot % 12) + 1).padStart(2, '0')}`,
      assignedHub: area.hub,
    });
    seq++;
  };

  let slot = 0;
  for (const area of areas) {
    for (let i = 0; i < 12; i++) {
      const mix = serviceMix[i % serviceMix.length];
      const pickup = area.pickups[i % area.pickups.length];
      const dropoff = area.dropoffs[(i + 3) % area.dropoffs.length];
      push(
        area,
        pickup,
        dropoff,
        slot,
        mix.pickupDate,
        mix.deliveryDate,
        mix.itemLabel,
      );
      slot++;
    }
  }

  return orders;
}

  // ── Noise: scattered stops that won't form a cluster ──────────────────────
  // Each is >10km from the nearest cluster center → noise in DBSCAN output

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
  // Shared baseline accounts and canonical riders are left alone.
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
    preferred_pickup_date: order.pickupDate,
    preferred_delivery_date: order.deliveryDate,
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
        scheduled_date: order.pickupDate,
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
        scheduled_date: order.deliveryDate,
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
    created_at: new Date(`${order.pickupDate}T07:00:00.000Z`).toISOString(),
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
  const sameDayOrders = orders.filter(
    (order) => order.pickupDate === sandboxDate && order.deliveryDate === sandboxDate,
  ).length;
  const mixedDateOrders = orders.filter(
    (order) => order.pickupDate !== order.deliveryDate,
  ).length;
  const currentDayStops = orders.reduce(
    (total, order) =>
      total +
      (order.pickupDate === sandboxDate ? 1 : 0) +
      (order.deliveryDate === sandboxDate ? 1 : 0),
    0,
  );

  console.log('\n─────────────────────────────────────────────────────────────');
  console.log(`  Orders: ${orders.length} confirmed  (Makati hub: ${makatiCount}, Bulacan hub: ${bulacanCount})`);
  console.log('Sandbox seeded successfully.');
  console.log(`  Date mix: ${sameDayOrders} same-day + ${mixedDateOrders} multi-day orders`);
  console.log(`  Current-day stop pool: ${currentDayStops} stops across 6 rider territories`);
  console.log('');
  console.log('Logins:');
  console.log('  admin@renierexpress.local        / admin123');
  console.log('  rider.north-luzon@renierexpress.local / rider123  (Bulacan/Pampanga)');
  console.log('  rider.north@renierexpress.local       / rider123  (North Metro)');
  console.log('  rider@renierexpress.local             / rider123  (Central/East + Rizal)');
  console.log('  rider.makati@renierexpress.local      / rider123  (Makati/BGC)');
  console.log('  rider.south@renierexpress.local       / rider123  (South Metro/Laguna)');
  console.log('  rider.cavite@renierexpress.local      / rider123  (Cavite)');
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
