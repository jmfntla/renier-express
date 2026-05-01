/**
 * Seed Supabase with a full Renier Express demo scenario.
 *
 * Usage from backend/:
 *   npm run seed:demo
 *
 * The script is idempotent. It updates demo auth/profile rows and rebuilds
 * generated demo operational records whose reference codes/tokens are prefixed
 * with RE-DEMO-/DEMO-.
 */

import { createClient, SupabaseClient } from '@supabase/supabase-js';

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
type OrderStatus =
  | 'order_placed'
  | 'confirmed'
  | 'batched'
  | 'assigned'
  | 'picked_up'
  | 'in_transit'
  | 'arrived_at_hub'
  | 'out_for_delivery'
  | 'delivered'
  | 'failed_attempt'
  | 'rescheduled'
  | 'returned_to_sender'
  | 'cancelled';
type PaymentStatus = 'paid' | 'unpaid';
type StopType = 'pickup' | 'delivery';
type TimeWindow = 'morning' | 'afternoon' | 'evening';

interface SeedUser {
  email: string;
  password: string;
  fullName: string;
  contactNumber: string;
  role: UserRole;
  registrationStatus: RegistrationStatus;
  isActive?: boolean;
  dcphIdPhotoPath?: string;
  rejectionReason?: string;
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

interface BatchRow {
  id: string;
}

interface OrderRow {
  id: string;
  reference_code: string;
}

interface StopRow {
  id: string;
  order_id: string;
  type: StopType;
}

interface DemoOrder {
  referenceCode: string;
  senderEmail: string;
  recipientName: string;
  recipientContact: string;
  pickupAddress: string;
  pickupLatitude: number;
  pickupLongitude: number;
  dropoffAddress: string;
  dropoffLatitude: number;
  dropoffLongitude: number;
  pickupDate: string;
  deliveryDate: string;
  timeWindow: TimeWindow;
  itemDescription: string;
  assignedHub: HubId;
  currentStatus: OrderStatus;
  paymentStatus?: PaymentStatus;
  failedAttemptCount?: number;
  itemPhotoPath?: string;
  cancellationReason?: string;
}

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
    coverageZone: ['Metro Manila South', 'Makati'],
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
    email: 'member@renierexpress.local',
    password: 'member123',
    fullName: 'Member User',
    contactNumber: '09170000003',
    role: 'member',
    registrationStatus: 'approved',
    dcphIdPhotoPath: 'demo/dcph/member-user.png',
  },
  {
    email: 'member.bulk@renierexpress.local',
    password: 'member123',
    fullName: 'Bulk Sender Co.',
    contactNumber: '09170000005',
    role: 'member',
    registrationStatus: 'approved',
    dcphIdPhotoPath: 'demo/dcph/bulk-sender.png',
  },
  {
    email: 'pending.member@renierexpress.local',
    password: 'member123',
    fullName: 'Pending Member',
    contactNumber: '09170000006',
    role: 'member',
    registrationStatus: 'pending',
    dcphIdPhotoPath: 'demo/dcph/pending-member.png',
  },
  {
    email: 'rejected.member@renierexpress.local',
    password: 'member123',
    fullName: 'Rejected Member',
    contactNumber: '09170000007',
    role: 'member',
    registrationStatus: 'rejected',
    isActive: false,
    dcphIdPhotoPath: 'demo/dcph/rejected-member.png',
    rejectionReason: 'Demo rejection: DCPH ID photo is unreadable.',
  },
];

function dateKey(offsetDays = 0): string {
  const date = new Date();
  date.setDate(date.getDate() + offsetDays);
  return date.toISOString().slice(0, 10);
}

function isoAt(date: string, hour: number, minute = 0): string {
  return new Date(`${date}T${String(hour).padStart(2, '0')}:${String(minute).padStart(2, '0')}:00.000Z`).toISOString();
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
  const today = dateKey();
  const tomorrow = dateKey(1);
  const yesterday = dateKey(-1);

  const profilesByEmail = new Map<string, ProfileRow>();
  const riderProfilesByEmail = new Map<string, RiderProfileRow>();

  for (const seed of seedUsers) {
    const profile = await ensureUserProfile(client, seed);
    profilesByEmail.set(seed.email, profile);
    if (seed.role === 'rider') {
      const riderProfile = await ensureRiderProfile(client, profile.id, seed);
      riderProfilesByEmail.set(seed.email, riderProfile);
    }
  }

  await deletePreviousDemoData(client, [...profilesByEmail.values()]);
  await seedSystemConfig(client, profilesByEmail.get('admin@renierexpress.local')!.id);
  await seedAddresses(client, profilesByEmail);
  await seedInviteLinks(client, profilesByEmail);

  const orderSpecs: DemoOrder[] = [
    {
      referenceCode: `RE-DEMO-${today.replace(/-/g, '')}-ACTIVE-001`,
      senderEmail: 'member@renierexpress.local',
      recipientName: 'Carla Santos',
      recipientContact: '09270001001',
      pickupAddress: 'Renier Express Demo Sender, Salcedo Village, Makati',
      pickupLatitude: 14.5571,
      pickupLongitude: 121.0248,
      dropoffAddress: 'The Podium, Ortigas Center, Mandaluyong',
      dropoffLatitude: 14.5856,
      dropoffLongitude: 121.0598,
      pickupDate: today,
      deliveryDate: today,
      timeWindow: 'morning',
      itemDescription: 'Demo parcel: documents for active route',
      assignedHub: 'makati',
      currentStatus: 'assigned',
      paymentStatus: 'unpaid',
      itemPhotoPath: 'demo/items/documents-active.jpg',
    },
    {
      referenceCode: `RE-DEMO-${today.replace(/-/g, '')}-POD-READY-001`,
      senderEmail: 'member@renierexpress.local',
      recipientName: 'Miguel Reyes',
      recipientContact: '09270001002',
      pickupAddress: 'Greenbelt 5, Makati',
      pickupLatitude: 14.5513,
      pickupLongitude: 121.0205,
      dropoffAddress: 'Bonifacio High Street, Taguig',
      dropoffLatitude: 14.5492,
      dropoffLongitude: 121.051,
      pickupDate: today,
      deliveryDate: today,
      timeWindow: 'afternoon',
      itemDescription: 'Demo parcel: POD-ready package',
      assignedHub: 'makati',
      currentStatus: 'out_for_delivery',
      paymentStatus: 'paid',
      itemPhotoPath: 'demo/items/pod-ready.jpg',
    },
    {
      referenceCode: `RE-DEMO-${today.replace(/-/g, '')}-TRANSIT-001`,
      senderEmail: 'member.bulk@renierexpress.local',
      recipientName: 'Lia Cruz',
      recipientContact: '09270001003',
      pickupAddress: 'Ayala Malls Circuit, Makati',
      pickupLatitude: 14.5764,
      pickupLongitude: 121.0211,
      dropoffAddress: 'SM Aura Premier, Taguig',
      dropoffLatitude: 14.5468,
      dropoffLongitude: 121.0543,
      pickupDate: today,
      deliveryDate: today,
      timeWindow: 'evening',
      itemDescription: 'Demo parcel: active in-transit shipment',
      assignedHub: 'makati',
      currentStatus: 'in_transit',
      paymentStatus: 'paid',
      itemPhotoPath: 'demo/items/in-transit.jpg',
    },
    {
      referenceCode: `RE-DEMO-${today.replace(/-/g, '')}-FAILED-001`,
      senderEmail: 'member.bulk@renierexpress.local',
      recipientName: 'Paolo Mendoza',
      recipientContact: '09270001004',
      pickupAddress: 'Warehouse 7, Malolos, Bulacan',
      pickupLatitude: 14.8434,
      pickupLongitude: 120.8112,
      dropoffAddress: 'Plaridel Public Market, Bulacan',
      dropoffLatitude: 14.8871,
      dropoffLongitude: 120.8551,
      pickupDate: today,
      deliveryDate: today,
      timeWindow: 'afternoon',
      itemDescription: 'Demo parcel: failed attempt scenario',
      assignedHub: 'bulacan',
      currentStatus: 'failed_attempt',
      paymentStatus: 'unpaid',
      failedAttemptCount: 1,
      itemPhotoPath: 'demo/items/failed-attempt.jpg',
    },
    {
      referenceCode: `RE-DEMO-${yesterday.replace(/-/g, '')}-DELIVERED-001`,
      senderEmail: 'member@renierexpress.local',
      recipientName: 'Andrea Lim',
      recipientContact: '09270001005',
      pickupAddress: 'Glorietta, Makati',
      pickupLatitude: 14.5519,
      pickupLongitude: 121.0257,
      dropoffAddress: 'Rockwell Center, Makati',
      dropoffLatitude: 14.5657,
      dropoffLongitude: 121.0368,
      pickupDate: yesterday,
      deliveryDate: yesterday,
      timeWindow: 'morning',
      itemDescription: 'Demo parcel: completed delivery with POD',
      assignedHub: 'makati',
      currentStatus: 'delivered',
      paymentStatus: 'paid',
      itemPhotoPath: 'demo/items/delivered.jpg',
    },
    {
      referenceCode: `RE-DEMO-${yesterday.replace(/-/g, '')}-RETURNED-001`,
      senderEmail: 'member.bulk@renierexpress.local',
      recipientName: 'Noel Garcia',
      recipientContact: '09270001006',
      pickupAddress: 'Baliwag Town Center, Bulacan',
      pickupLatitude: 14.9543,
      pickupLongitude: 120.9008,
      dropoffAddress: 'San Rafael Municipal Hall, Bulacan',
      dropoffLatitude: 14.9501,
      dropoffLongitude: 120.9639,
      pickupDate: yesterday,
      deliveryDate: yesterday,
      timeWindow: 'afternoon',
      itemDescription: 'Demo parcel: returned after failed attempts',
      assignedHub: 'bulacan',
      currentStatus: 'returned_to_sender',
      paymentStatus: 'unpaid',
      failedAttemptCount: 3,
      itemPhotoPath: 'demo/items/returned.jpg',
    },
    {
      referenceCode: `RE-DEMO-${tomorrow.replace(/-/g, '')}-CONFIRMED-001`,
      senderEmail: 'member@renierexpress.local',
      recipientName: 'Nina Bautista',
      recipientContact: '09270001007',
      pickupAddress: 'Legazpi Village, Makati',
      pickupLatitude: 14.5532,
      pickupLongitude: 121.0142,
      dropoffAddress: 'McKinley Hill, Taguig',
      dropoffLatitude: 14.5335,
      dropoffLongitude: 121.0506,
      pickupDate: tomorrow,
      deliveryDate: tomorrow,
      timeWindow: 'morning',
      itemDescription: 'Demo parcel: pending batch generation',
      assignedHub: 'makati',
      currentStatus: 'confirmed',
      paymentStatus: 'paid',
      itemPhotoPath: 'demo/items/confirmed-makati.jpg',
    },
    {
      referenceCode: `RE-DEMO-${tomorrow.replace(/-/g, '')}-CONFIRMED-002`,
      senderEmail: 'member.bulk@renierexpress.local',
      recipientName: 'Edison Tan',
      recipientContact: '09270001008',
      pickupAddress: 'SM City Marilao, Bulacan',
      pickupLatitude: 14.7611,
      pickupLongitude: 120.9552,
      dropoffAddress: 'Meycauayan City Hall, Bulacan',
      dropoffLatitude: 14.7342,
      dropoffLongitude: 120.9601,
      pickupDate: tomorrow,
      deliveryDate: tomorrow,
      timeWindow: 'afternoon',
      itemDescription: 'Demo parcel: Bulacan unbatched order',
      assignedHub: 'bulacan',
      currentStatus: 'confirmed',
      paymentStatus: 'unpaid',
      itemPhotoPath: 'demo/items/confirmed-bulacan.jpg',
    },
    {
      referenceCode: `RE-DEMO-${tomorrow.replace(/-/g, '')}-CANCELLED-001`,
      senderEmail: 'member@renierexpress.local',
      recipientName: 'Grace Ong',
      recipientContact: '09270001009',
      pickupAddress: 'Century City Mall, Makati',
      pickupLatitude: 14.5654,
      pickupLongitude: 121.0276,
      dropoffAddress: 'Shangri-La Plaza, Mandaluyong',
      dropoffLatitude: 14.5814,
      dropoffLongitude: 121.0564,
      pickupDate: tomorrow,
      deliveryDate: tomorrow,
      timeWindow: 'evening',
      itemDescription: 'Demo parcel: cancelled booking',
      assignedHub: 'makati',
      currentStatus: 'cancelled',
      paymentStatus: 'unpaid',
      itemPhotoPath: 'demo/items/cancelled.jpg',
      cancellationReason: 'Demo cancellation requested by sender.',
    },
  ];

  const ordersByReference = await seedOrders(client, orderSpecs, profilesByEmail);
  const batches = await seedBatches(
    client,
    today,
    yesterday,
    riderProfilesByEmail,
  );
  const stopsByOrderReference = await seedStops(
    client,
    orderSpecs,
    ordersByReference,
    profilesByEmail,
    batches,
  );

  await seedProofOfDelivery(
    client,
    ordersByReference.get(`RE-DEMO-${yesterday.replace(/-/g, '')}-DELIVERED-001`)!,
    stopsByOrderReference.get(`RE-DEMO-${yesterday.replace(/-/g, '')}-DELIVERED-001`)!,
    riderProfilesByEmail.get('rider@renierexpress.local')!,
    yesterday,
  );
  await seedHistory(client, orderSpecs, ordersByReference, profilesByEmail);
  await seedTrainingData(client, orderSpecs, ordersByReference);
  await seedRiderLocations(client, riderProfilesByEmail, today);
  await seedDeviceTokens(client, profilesByEmail);
  await seedNotifications(client, profilesByEmail, riderProfilesByEmail, batches, today, tomorrow);

  console.log('Full demo system seeded.');
  console.log(`Demo date: ${today}`);
  console.log('Logins:');
  console.log('  admin@renierexpress.local / admin123');
  console.log('  member@renierexpress.local / member123');
  console.log('  rider@renierexpress.local / rider123');
  console.log('Extra demo accounts: rider.north, member.bulk, pending.member, rejected.member at renierexpress.local.');
  console.log(`Orders seeded: ${orderSpecs.length}`);
}

async function ensureUserProfile(
  client: SupabaseClient,
  seed: SeedUser,
): Promise<ProfileRow> {
  const authUser = await ensureAuthUser(client, seed);
  const row = {
    auth_id: authUser.id,
    role: seed.role,
    full_name: seed.fullName,
    contact_number: seed.contactNumber,
    email: seed.email,
    registration_status: seed.registrationStatus,
    rejection_reason: seed.rejectionReason ?? null,
    is_active: seed.isActive ?? true,
  };

  let existing = await getProfileByAuthId(client, authUser.id);
  existing ??= await getProfileByEmail(client, seed.email);

  if (existing) {
    const { data, error } = await client
      .from('profiles')
      .update(row)
      .eq('id', existing.id)
      .select('id,email,full_name,contact_number,role')
      .single<ProfileRow>();
    if (error || !data) {
      throw error ?? new Error(`Failed to update profile ${seed.email}`);
    }
    console.log(`[profile] updated ${seed.email}`);
    return data;
  }

  const { data, error } = await client
    .from('profiles')
    .insert(row)
    .select('id,email,full_name,contact_number,role')
    .single<ProfileRow>();
  if (error || !data) {
    throw error ?? new Error(`Failed to insert profile ${seed.email}`);
  }
  console.log(`[profile] inserted ${seed.email}`);
  return data;
}

async function ensureAuthUser(client: SupabaseClient, seed: SeedUser) {
  const existing = await findAuthUserByEmail(client, seed.email);
  if (existing) {
    const { data, error } = await client.auth.admin.updateUserById(existing.id, {
      password: seed.password,
      email_confirm: true,
      user_metadata: { demo_seed: true, role: seed.role },
    });
    if (error || !data.user) {
      throw error ?? new Error(`Failed to update auth user ${seed.email}`);
    }
    console.log(`[auth] exists  ${seed.email}`);
    return data.user;
  }

  const { data, error } = await client.auth.admin.createUser({
    email: seed.email,
    password: seed.password,
    email_confirm: true,
    user_metadata: { demo_seed: true, role: seed.role },
  });
  if (error || !data.user) {
    throw error ?? new Error(`Failed to create auth user ${seed.email}`);
  }
  console.log(`[auth] created ${seed.email}`);
  return data.user;
}

async function findAuthUserByEmail(client: SupabaseClient, email: string) {
  for (let page = 1; page <= 20; page++) {
    const { data, error } = await client.auth.admin.listUsers({
      page,
      perPage: 1000,
    });
    if (error) throw error;
    const match = data.users.find(
      (user) => user.email?.toLowerCase() === email.toLowerCase(),
    );
    if (match) return match;
    if (data.users.length < 1000) return undefined;
  }
  return undefined;
}

async function getProfileByAuthId(
  client: SupabaseClient,
  authId: string,
): Promise<{ id: string } | undefined> {
  const { data, error } = await client
    .from('profiles')
    .select('id')
    .eq('auth_id', authId)
    .maybeSingle<{ id: string }>();
  if (error) throw error;
  return data ?? undefined;
}

async function getProfileByEmail(
  client: SupabaseClient,
  email: string,
): Promise<{ id: string } | undefined> {
  const { data, error } = await client
    .from('profiles')
    .select('id')
    .ilike('email', email)
    .limit(1)
    .maybeSingle<{ id: string }>();
  if (error) throw error;
  return data ?? undefined;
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

  const { data: existing, error: getError } = await client
    .from('rider_profiles')
    .select('id,profile_id')
    .eq('profile_id', profileId)
    .maybeSingle<RiderProfileRow>();
  if (getError) throw getError;

  if (existing) {
    const { data, error } = await client
      .from('rider_profiles')
      .update(payload)
      .eq('id', existing.id)
      .select('id,profile_id')
      .single<RiderProfileRow>();
    if (error || !data) throw error ?? new Error('Failed to update rider profile');
    return data;
  }

  const { data, error } = await client
    .from('rider_profiles')
    .insert(payload)
    .select('id,profile_id')
    .single<RiderProfileRow>();
  if (error || !data) throw error ?? new Error('Failed to insert rider profile');
  return data;
}

async function deletePreviousDemoData(
  client: SupabaseClient,
  profiles: ProfileRow[],
) {
  const profileIds = profiles.map((profile) => profile.id);
  const { data: demoOrders, error } = await client
    .from('orders')
    .select('id,reference_code')
    .like('reference_code', 'RE-DEMO-%')
    .returns<OrderRow[]>();
  if (error) throw error;

  const orderIds = (demoOrders ?? []).map((order) => order.id);
  const batchIds = new Set<string>();

  if (orderIds.length > 0) {
    const { data: demoStops, error: stopError } = await client
      .from('stops')
      .select('batch_id')
      .in('order_id', orderIds)
      .returns<Array<{ batch_id: string | null }>>();
    if (stopError) throw stopError;
    for (const stop of demoStops ?? []) {
      if (stop.batch_id) batchIds.add(stop.batch_id);
    }

    await must(client.from('proof_of_delivery').delete().in('order_id', orderIds));
    await must(client.from('ai_training_data').delete().in('order_id', orderIds));
    await must(client.from('order_status_history').delete().in('order_id', orderIds));
    await must(client.from('stops').delete().in('order_id', orderIds));
    await must(client.from('orders').delete().in('id', orderIds));
  }

  const { data: demoBatches, error: batchError } = await client
    .from('batches')
    .select('id')
    .gte('batch_date', dateKey(-7))
    .lte('batch_date', dateKey(7))
    .or('cluster_label.eq.900,cluster_label.eq.901,cluster_label.eq.902')
    .returns<BatchRow[]>();
  if (batchError) throw batchError;
  for (const batch of demoBatches ?? []) batchIds.add(batch.id);
  if (batchIds.size > 0) {
    await must(client.from('batches').delete().in('id', [...batchIds]));
  }

  if (profileIds.length > 0) {
    const { data: riders, error: ridersError } = await client
      .from('rider_profiles')
      .select('id')
      .in('profile_id', profileIds)
      .returns<Array<{ id: string }>>();
    if (ridersError) throw ridersError;
    const riderIds = (riders ?? []).map((rider) => rider.id);
    if (riderIds.length > 0) {
      await must(client.from('rider_locations').delete().in('rider_id', riderIds));
    }
    await must(client.from('addresses').delete().in('profile_id', profileIds).like('notes', 'Demo seed%'));
    await must(client.from('device_tokens').delete().in('profile_id', profileIds).like('token', 'demo-%'));
    await must(client.from('notifications').delete().in('recipient_id', profileIds).contains('data', { demo_seed: true }));
  }

  await must(client.from('invite_links').delete().like('token', 'DEMO-%'));
}

async function seedSystemConfig(client: SupabaseClient, adminId: string) {
  const rows = [
    ['daily_cutoff_time', '20:00'],
    ['max_stops_per_batch', 25],
    ['min_stops_per_batch', 2],
    ['dbscan_eps_km', 3],
    ['dbscan_min_samples', 2],
    ['max_failed_attempts', 3],
    ['intraday_max_delay_minutes', 30],
    ['daily_capacity_limit', 150],
    ['default_delivery_window_minutes', 60],
    ['ai_prophet_enabled', false],
    ['ai_xgboost_enabled', false],
    ['ai_data_collection_count', 9],
    ['ai_last_retrain_date', dateKey(-1)],
    ['ai_prophet_mape', 12.4],
    ['ai_xgboost_mae', 18.6],
    ['ai_xgboost_within_30min_pct', 84],
  ].map(([key, value]) => ({
    key,
    value,
    updated_by: adminId,
    updated_at: new Date().toISOString(),
  }));

  const { error } = await client
    .from('system_config')
    .upsert(rows, { onConflict: 'key' });
  if (error) throw error;
  console.log('[system_config] upserted');
}

async function seedAddresses(
  client: SupabaseClient,
  profilesByEmail: Map<string, ProfileRow>,
) {
  const rows = [
    {
      profile_id: profilesByEmail.get('member@renierexpress.local')!.id,
      label: 'Makati Office',
      formatted_address: 'Salcedo Village, Makati City',
      latitude: 14.5571,
      longitude: 121.0248,
      place_id: 'demo-place-makati-office',
      notes: 'Demo seed default pickup address',
      is_default: true,
    },
    {
      profile_id: profilesByEmail.get('member@renierexpress.local')!.id,
      label: 'Taguig Drop Box',
      formatted_address: 'Bonifacio High Street, Taguig City',
      latitude: 14.5492,
      longitude: 121.051,
      place_id: 'demo-place-bgc',
      notes: 'Demo seed saved recipient area',
      is_default: false,
    },
    {
      profile_id: profilesByEmail.get('member.bulk@renierexpress.local')!.id,
      label: 'Bulacan Warehouse',
      formatted_address: 'Warehouse 7, Malolos, Bulacan',
      latitude: 14.8434,
      longitude: 120.8112,
      place_id: 'demo-place-malolos-warehouse',
      notes: 'Demo seed bulk pickup address',
      is_default: true,
    },
  ];

  const { error } = await client.from('addresses').insert(rows);
  if (error) throw error;
  console.log(`[addresses] inserted ${rows.length}`);
}

async function seedInviteLinks(
  client: SupabaseClient,
  profilesByEmail: Map<string, ProfileRow>,
) {
  const adminId = profilesByEmail.get('admin@renierexpress.local')!.id;
  const memberId = profilesByEmail.get('member@renierexpress.local')!.id;
  const pendingId = profilesByEmail.get('pending.member@renierexpress.local')!.id;
  const expiresAt = isoAt(dateKey(14), 23, 59);
  const usedAt = isoAt(dateKey(-2), 10, 15);

  const { data, error } = await client
    .from('invite_links')
    .insert([
      {
        created_by: adminId,
        token: 'DEMO-USED-MEMBER-INVITE',
        expires_at: expiresAt,
        used_by: memberId,
        used_at: usedAt,
      },
      {
        created_by: adminId,
        token: 'DEMO-PENDING-MEMBER-INVITE',
        expires_at: expiresAt,
        used_by: pendingId,
        used_at: null,
      },
      {
        created_by: adminId,
        token: 'DEMO-OPEN-INVITE',
        expires_at: expiresAt,
        used_by: null,
        used_at: null,
      },
    ])
    .select('id,token')
    .returns<Array<{ id: string; token: string }>>();
  if (error) throw error;

  const pendingInvite = (data ?? []).find(
    (invite) => invite.token === 'DEMO-PENDING-MEMBER-INVITE',
  );
  if (pendingInvite) {
    await must(
      client
        .from('profiles')
        .update({ invite_link_id: pendingInvite.id })
        .eq('id', pendingId),
    );
  }
  console.log('[invite_links] inserted demo tokens');
}

async function seedOrders(
  client: SupabaseClient,
  orderSpecs: DemoOrder[],
  profilesByEmail: Map<string, ProfileRow>,
) {
  const rows = orderSpecs.map((order) => ({
    reference_code: order.referenceCode,
    sender_id: profilesByEmail.get(order.senderEmail)!.id,
    recipient_name: order.recipientName,
    recipient_contact: order.recipientContact,
    pickup_address: order.pickupAddress,
    pickup_latitude: order.pickupLatitude,
    pickup_longitude: order.pickupLongitude,
    dropoff_address: order.dropoffAddress,
    dropoff_latitude: order.dropoffLatitude,
    dropoff_longitude: order.dropoffLongitude,
    preferred_pickup_date: order.pickupDate,
    preferred_delivery_date: order.deliveryDate,
    time_window_preference: order.timeWindow,
    item_description: order.itemDescription,
    assigned_hub: order.assignedHub,
    current_status: order.currentStatus,
    failed_attempt_count: order.failedAttemptCount ?? 0,
    payment_status: order.paymentStatus ?? null,
    cancelled_at:
      order.currentStatus === 'cancelled' ? isoAt(order.pickupDate, 8, 30) : null,
    cancelled_by:
      order.currentStatus === 'cancelled'
        ? profilesByEmail.get(order.senderEmail)!.id
        : null,
    cancellation_reason: order.cancellationReason ?? null,
  }));

  const { data, error } = await client
    .from('orders')
    .insert(rows)
    .select('id,reference_code')
    .returns<OrderRow[]>();
  if (error) throw error;

  const map = new Map<string, OrderRow>();
  for (const order of data ?? []) map.set(order.reference_code, order);
  console.log(`[orders] inserted ${map.size}`);
  return map;
}

async function seedBatches(
  client: SupabaseClient,
  today: string,
  yesterday: string,
  riderProfilesByEmail: Map<string, RiderProfileRow>,
) {
  const rows = [
    {
      batch_date: today,
      assigned_hub: 'makati' as HubId,
      assigned_rider_id: riderProfilesByEmail.get('rider@renierexpress.local')!.id,
      cluster_label: 900,
      is_manually_created: true,
      is_confirmed: true,
      is_route_optimized: true,
      stop_count: 6,
    },
    {
      batch_date: today,
      assigned_hub: 'bulacan' as HubId,
      assigned_rider_id: riderProfilesByEmail.get('rider.north@renierexpress.local')!.id,
      cluster_label: 901,
      is_manually_created: true,
      is_confirmed: true,
      is_route_optimized: false,
      stop_count: 2,
    },
    {
      batch_date: yesterday,
      assigned_hub: 'makati' as HubId,
      assigned_rider_id: riderProfilesByEmail.get('rider@renierexpress.local')!.id,
      cluster_label: 902,
      is_manually_created: false,
      is_confirmed: true,
      is_route_optimized: true,
      stop_count: 2,
    },
  ];

  const { data, error } = await client
    .from('batches')
    .insert(rows)
    .select('id')
    .returns<BatchRow[]>();
  if (error) throw error;
  if (!data || data.length !== rows.length) {
    throw new Error('Failed to insert demo batches');
  }

  console.log(`[batches] inserted ${data.length}`);
  return {
    makatiActive: data[0],
    bulacanActive: data[1],
    makatiCompleted: data[2],
  };
}

async function seedStops(
  client: SupabaseClient,
  orderSpecs: DemoOrder[],
  ordersByReference: Map<string, OrderRow>,
  profilesByEmail: Map<string, ProfileRow>,
  batches: {
    makatiActive: BatchRow;
    bulacanActive: BatchRow;
    makatiCompleted: BatchRow;
  },
) {
  const rows = orderSpecs.flatMap((order) => {
    const sender = profilesByEmail.get(order.senderEmail)!;
    const orderRow = ordersByReference.get(order.referenceCode)!;
    const batchId = chooseBatchId(order, batches);
    const pickupCompleted = shouldCompletePickup(order.currentStatus);
    const deliveryCompleted = order.currentStatus === 'delivered';
    const failedDelivery = order.currentStatus === 'failed_attempt';
    const returnedDelivery = order.currentStatus === 'returned_to_sender';
    const baseSequence = sequenceBase(order.referenceCode);

    return [
      {
        order_id: orderRow.id,
        type: 'pickup' as StopType,
        scheduled_date: order.pickupDate,
        address: order.pickupAddress,
        latitude: order.pickupLatitude,
        longitude: order.pickupLongitude,
        contact_name: sender.full_name,
        contact_number: sender.contact_number,
        batch_id: batchId,
        route_sequence_index: batchId ? baseSequence : null,
        assigned_hub: order.assignedHub,
        is_completed: pickupCompleted,
        completed_at: pickupCompleted ? isoAt(order.pickupDate, 9, baseSequence * 5) : null,
        rider_remarks: null,
        time_window_preference: order.timeWindow,
        is_priority: order.referenceCode.includes('ACTIVE'),
      },
      {
        order_id: orderRow.id,
        type: 'delivery' as StopType,
        scheduled_date: order.deliveryDate,
        address: order.dropoffAddress,
        latitude: order.dropoffLatitude,
        longitude: order.dropoffLongitude,
        contact_name: order.recipientName,
        contact_number: order.recipientContact,
        batch_id: batchId,
        route_sequence_index: batchId ? baseSequence + 1 : null,
        assigned_hub: order.assignedHub,
        is_completed: deliveryCompleted,
        completed_at: deliveryCompleted ? isoAt(order.deliveryDate, 13, 15) : null,
        rider_remarks: failedDelivery
          ? 'Demo failed attempt: recipient unavailable.'
          : returnedDelivery
            ? 'Demo return: max delivery attempts reached.'
            : null,
        time_window_preference: order.timeWindow,
        is_priority: order.referenceCode.includes('ACTIVE'),
      },
    ];
  });

  const { data, error } = await client
    .from('stops')
    .insert(rows)
    .select('id,order_id,type')
    .returns<StopRow[]>();
  if (error) throw error;

  const map = new Map<string, { pickup: StopRow; delivery: StopRow }>();
  for (const order of orderSpecs) {
    const orderRow = ordersByReference.get(order.referenceCode)!;
    const stops = (data ?? []).filter((stop) => stop.order_id === orderRow.id);
    const pickup = stops.find((stop) => stop.type === 'pickup');
    const delivery = stops.find((stop) => stop.type === 'delivery');
    if (!pickup || !delivery) {
      throw new Error(`Missing seeded stops for ${order.referenceCode}`);
    }
    map.set(order.referenceCode, { pickup, delivery });
  }

  console.log(`[stops] inserted ${data?.length ?? 0}`);
  return map;
}

function chooseBatchId(
  order: DemoOrder,
  batches: {
    makatiActive: BatchRow;
    bulacanActive: BatchRow;
    makatiCompleted: BatchRow;
  },
) {
  if (order.currentStatus === 'confirmed' || order.currentStatus === 'cancelled') {
    return null;
  }
  if (order.currentStatus === 'delivered') return batches.makatiCompleted.id;
  if (order.assignedHub === 'bulacan') return batches.bulacanActive.id;
  return batches.makatiActive.id;
}

function shouldCompletePickup(status: OrderStatus) {
  return [
    'picked_up',
    'in_transit',
    'arrived_at_hub',
    'out_for_delivery',
    'delivered',
    'failed_attempt',
    'returned_to_sender',
  ].includes(status);
}

function sequenceBase(referenceCode: string) {
  if (referenceCode.includes('POD-READY')) return 2;
  if (referenceCode.includes('TRANSIT')) return 4;
  if (referenceCode.includes('FAILED')) return 0;
  if (referenceCode.includes('DELIVERED')) return 0;
  if (referenceCode.includes('RETURNED')) return 2;
  return 0;
}

async function seedProofOfDelivery(
  client: SupabaseClient,
  order: OrderRow,
  stops: { pickup: StopRow; delivery: StopRow },
  rider: RiderProfileRow,
  date: string,
) {
  const { error } = await client.from('proof_of_delivery').insert({
    order_id: order.id,
    stop_id: stops.delivery.id,
    rider_id: rider.id,
    photo_path: 'demo/pod/delivered-package.jpg',
    signature_path: 'demo/signatures/andrea-lim.png',
    remarks: 'Demo POD: received by customer.',
    payment_status: 'paid',
    captured_at: isoAt(date, 13, 18),
    latitude: 14.5657,
    longitude: 121.0368,
  });
  if (error) throw error;
  console.log('[proof_of_delivery] inserted delivered POD');
}

async function seedHistory(
  client: SupabaseClient,
  orderSpecs: DemoOrder[],
  ordersByReference: Map<string, OrderRow>,
  profilesByEmail: Map<string, ProfileRow>,
) {
  const adminId = profilesByEmail.get('admin@renierexpress.local')!.id;
  const rows = orderSpecs.flatMap((order) => {
    const orderRow = ordersByReference.get(order.referenceCode)!;
    const statuses = historyFor(order.currentStatus);
    let fromStatus: OrderStatus | null = null;
    return statuses.map((toStatus, index) => {
      const changedBy = index === 0
        ? profilesByEmail.get(order.senderEmail)!.id
        : adminId;
      const row = {
        order_id: orderRow.id,
        from_status: fromStatus,
        to_status: toStatus,
        changed_by: changedBy,
        remarks: remarkFor(toStatus),
        created_at: isoAt(order.pickupDate, 8 + Math.min(index, 8), index * 3),
      };
      fromStatus = toStatus;
      return row;
    });
  });

  const { error } = await client.from('order_status_history').insert(rows);
  if (error) throw error;
  console.log(`[order_status_history] inserted ${rows.length}`);
}

function historyFor(status: OrderStatus): OrderStatus[] {
  const base: OrderStatus[] = ['confirmed'];
  if (status === 'confirmed') return base;
  if (status === 'cancelled') return [...base, 'cancelled'];
  const flow: OrderStatus[] = [...base, 'batched', 'assigned'];
  if (status === 'assigned') return flow;
  flow.push('picked_up');
  if (status === 'picked_up') return flow;
  flow.push('in_transit');
  if (status === 'in_transit') return flow;
  flow.push('arrived_at_hub');
  if (status === 'arrived_at_hub') return flow;
  flow.push('out_for_delivery');
  if (status === 'out_for_delivery') return flow;
  if (status === 'failed_attempt') return [...flow, 'failed_attempt'];
  if (status === 'returned_to_sender') {
    return [...flow, 'failed_attempt', 'rescheduled', 'failed_attempt', 'returned_to_sender'];
  }
  return [...flow, 'delivered'];
}

function remarkFor(status: OrderStatus) {
  const remarks: Record<OrderStatus, string> = {
    order_placed: 'Demo order placed',
    confirmed: 'Demo booking confirmed',
    batched: 'Demo order assigned to generated batch',
    assigned: 'Demo batch assigned to rider',
    picked_up: 'Demo pickup completed',
    in_transit: 'Demo package in transit',
    arrived_at_hub: 'Demo package arrived at hub',
    out_for_delivery: 'Demo package out for delivery',
    delivered: 'Demo package delivered',
    failed_attempt: 'Demo failed delivery attempt',
    rescheduled: 'Demo delivery rescheduled',
    returned_to_sender: 'Demo package returned to sender',
    cancelled: 'Demo booking cancelled',
  };
  return remarks[status];
}

async function seedTrainingData(
  client: SupabaseClient,
  orderSpecs: DemoOrder[],
  ordersByReference: Map<string, OrderRow>,
) {
  const rows = orderSpecs.map((order, index) => ({
    order_id: ordersByReference.get(order.referenceCode)!.id,
    distance_km: Math.round((3.2 + index * 1.15) * 10) / 10,
    day_of_week: new Date(`${order.deliveryDate}T00:00:00Z`).getUTCDay(),
    hour_of_day: order.timeWindow === 'morning' ? 9 : order.timeWindow === 'afternoon' ? 14 : 18,
    area_cluster: order.assignedHub === 'makati' ? 1 : 2,
    batch_size: order.currentStatus === 'confirmed' || order.currentStatus === 'cancelled' ? 0 : 3,
    stop_sequence_position: index + 1,
    actual_delivery_duration_minutes: order.currentStatus === 'delivered' ? 64 : null,
    booking_date: order.deliveryDate,
    booking_count_for_date: orderSpecs.filter(
      (item) => item.deliveryDate === order.deliveryDate,
    ).length,
  }));

  const { error } = await client.from('ai_training_data').insert(rows);
  if (error) throw error;
  console.log(`[ai_training_data] inserted ${rows.length}`);
}

async function seedRiderLocations(
  client: SupabaseClient,
  riderProfilesByEmail: Map<string, RiderProfileRow>,
  today: string,
) {
  const rows = [
    {
      rider_id: riderProfilesByEmail.get('rider@renierexpress.local')!.id,
      latitude: 14.5547,
      longitude: 121.0244,
      accuracy: 12,
      heading: 80,
      speed: 18,
      recorded_at: isoAt(today, 9, 5),
    },
    {
      rider_id: riderProfilesByEmail.get('rider@renierexpress.local')!.id,
      latitude: 14.5652,
      longitude: 121.035,
      accuracy: 9,
      heading: 42,
      speed: 22,
      recorded_at: isoAt(today, 9, 18),
    },
    {
      rider_id: riderProfilesByEmail.get('rider.north@renierexpress.local')!.id,
      latitude: 14.8434,
      longitude: 120.8112,
      accuracy: 15,
      heading: 15,
      speed: 16,
      recorded_at: isoAt(today, 10, 2),
    },
  ];

  const { error } = await client.from('rider_locations').insert(rows);
  if (error) throw error;
  console.log(`[rider_locations] inserted ${rows.length}`);
}

async function seedDeviceTokens(
  client: SupabaseClient,
  profilesByEmail: Map<string, ProfileRow>,
) {
  const rows = [
    ['admin@renierexpress.local', 'demo-web-admin-token', 'web'],
    ['member@renierexpress.local', 'demo-ios-member-token', 'ios'],
    ['rider@renierexpress.local', 'demo-android-rider-token', 'android'],
    ['rider.north@renierexpress.local', 'demo-android-north-rider-token', 'android'],
  ].map(([email, token, platform]) => ({
    profile_id: profilesByEmail.get(email)!.id,
    token,
    platform,
    is_active: true,
  }));

  const { error } = await client.from('device_tokens').insert(rows);
  if (error) throw error;
  console.log(`[device_tokens] inserted ${rows.length}`);
}

async function seedNotifications(
  client: SupabaseClient,
  profilesByEmail: Map<string, ProfileRow>,
  riderProfilesByEmail: Map<string, RiderProfileRow>,
  batches: {
    makatiActive: BatchRow;
    bulacanActive: BatchRow;
    makatiCompleted: BatchRow;
  },
  today: string,
  tomorrow: string,
) {
  const rows = [
    {
      recipient_id: profilesByEmail.get('admin@renierexpress.local')!.id,
      title: 'Demo bookings ready',
      body: `Two confirmed demo bookings are ready for ${tomorrow} batch generation.`,
      data: { demo_seed: true, screen: 'admin_batches', date: tomorrow },
      is_read: false,
      is_persistent_alert: false,
    },
    {
      recipient_id: profilesByEmail.get('rider@renierexpress.local')!.id,
      title: 'Demo batch assigned',
      body: `You have an active Makati route for ${today}.`,
      data: {
        demo_seed: true,
        batchId: batches.makatiActive.id,
        riderProfileId: riderProfilesByEmail.get('rider@renierexpress.local')!.id,
      },
      is_read: false,
      is_persistent_alert: true,
    },
    {
      recipient_id: profilesByEmail.get('rider.north@renierexpress.local')!.id,
      title: 'Demo Bulacan route',
      body: `A Bulacan route is assigned for ${today}.`,
      data: {
        demo_seed: true,
        batchId: batches.bulacanActive.id,
        riderProfileId: riderProfilesByEmail.get('rider.north@renierexpress.local')!.id,
      },
      is_read: false,
      is_persistent_alert: true,
    },
    {
      recipient_id: profilesByEmail.get('member@renierexpress.local')!.id,
      title: 'Demo order out for delivery',
      body: 'Your POD-ready demo package is out for delivery.',
      data: { demo_seed: true, status: 'out_for_delivery' },
      is_read: false,
      is_persistent_alert: false,
    },
    {
      recipient_id: profilesByEmail.get('member.bulk@renierexpress.local')!.id,
      title: 'Demo failed attempt',
      body: 'One demo package has a failed delivery attempt.',
      data: { demo_seed: true, status: 'failed_attempt' },
      is_read: true,
      is_persistent_alert: false,
    },
  ];

  const { error } = await client.from('notifications').insert(rows);
  if (error) throw error;
  console.log(`[notifications] inserted ${rows.length}`);
}

async function must<T>(
  promise: PromiseLike<{ data: T | null; error: { message: string } | null }>,
) {
  const { error } = await promise;
  if (error) throw error;
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
