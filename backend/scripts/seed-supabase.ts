/**
 * Synchronize the shared Supabase project with the permanent baseline users
 * required for live/demo operation, so USE_IN_MEMORY_STORE=false is usable
 * out of the box.
 *
 * Idempotent: re-running upserts profiles and skips auth users that already
 * exist by email. Safe to run from any teammate's machine — the result is
 * shared by all developers since they connect to the same project.
 *
 * Usage (from backend/, requires Node 20.6+ for --env-file):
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

interface SeedUser {
  email: string;
  password: string;
  fullName: string;
  contactNumber: string;
  role: 'admin' | 'rider' | 'member';
  coverageZone?: string[];
  vehiclePlate?: string;
}

const canonicalRiderEmails = new Set([
  'rider.north-luzon@renierexpress.local',
  'rider.north@renierexpress.local',
  'rider@renierexpress.local',
  'rider.makati@renierexpress.local',
  'rider.south@renierexpress.local',
  'rider.cavite@renierexpress.local',
]);

const seedUsers: SeedUser[] = [
  {
    email: 'admin@renierexpress.local',
    password: 'admin123',
    fullName: 'Admin User',
    contactNumber: '09170000001',
    role: 'admin',
  },
  {
    email: 'rider.north-luzon@renierexpress.local',
    password: 'rider123',
    fullName: 'North Luzon Rider',
    contactNumber: '09170000005',
    role: 'rider',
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
  },
];

async function main() {
  const url = process.env.SUPABASE_URL;
  const key = process.env.SUPABASE_SERVICE_ROLE_KEY;
  if (!url || !key) {
    throw new Error(
      'SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY must be set in backend/.env',
    );
  }
  const client = createClient(url, key, serverAuthOptions);

  for (const seed of seedUsers) {
    const { data: list, error: listErr } = await client.auth.admin.listUsers();
    if (listErr) throw listErr;
    let authUser = list.users.find((u) => u.email === seed.email);

    if (!authUser) {
      const { data, error } = await client.auth.admin.createUser({
        email: seed.email,
        password: seed.password,
        email_confirm: true,
      });
      if (error || !data.user) throw error ?? new Error('createUser failed');
      authUser = data.user;
      console.log(`[auth] created ${seed.email}`);
    } else {
      console.log(`[auth] exists  ${seed.email}`);
    }

    const profileRow = {
      auth_id: authUser.id,
      role: seed.role,
      full_name: seed.fullName,
      contact_number: seed.contactNumber,
      email: seed.email,
      registration_status: 'approved' as const,
      is_active: true,
    };

    const { data: existing } = await client
      .from('profiles')
      .select('id')
      .eq('auth_id', authUser.id)
      .maybeSingle();

    if (existing) {
      const { error: updateErr } = await client
        .from('profiles')
        .update(profileRow)
        .eq('id', existing.id);
      if (updateErr) throw updateErr;
      console.log(`[profile] updated ${seed.email}`);

      if (seed.role === 'rider') {
        await ensureRiderProfile(client, existing.id, seed);
      }
    } else {
      const { data: inserted, error: insertErr } = await client
        .from('profiles')
        .insert(profileRow)
        .select('id')
        .single();
      if (insertErr || !inserted) throw insertErr ?? new Error('insert failed');
      console.log(`[profile] inserted ${seed.email}`);

      if (seed.role === 'rider') {
        await ensureRiderProfile(client, inserted.id, seed);
      }
    }
  }

  await reportRiderProfileCount(client);

  console.log('Done.');
}

async function ensureRiderProfile(
  client: SupabaseClient,
  profileId: string,
  seed: SeedUser,
) {
  const { data: existing } = await client
    .from('rider_profiles')
    .select('id')
    .eq('profile_id', profileId)
    .maybeSingle();
  if (existing) {
    const { error } = await client
      .from('rider_profiles')
      .update({
        coverage_zone: seed.coverageZone ?? [],
        is_available: true,
        vehicle_plate: seed.vehiclePlate ?? 'ABC-1234',
      })
      .eq('id', existing.id);
    if (error) throw error;
    return;
  }

  const { error } = await client.from('rider_profiles').insert({
    profile_id: profileId,
    coverage_zone: seed.coverageZone ?? [],
    is_available: true,
    vehicle_plate: seed.vehiclePlate ?? 'ABC-1234',
  });
  if (error) throw error;
  console.log('[rider_profile] inserted');
}

async function reportRiderProfileCount(client: SupabaseClient) {
  const { data, error } = await client
    .from('profiles')
    .select('id,email,full_name')
    .eq('role', 'rider')
    .eq('is_active', true);
  if (error) throw error;

  const riderProfiles = data ?? [];
  const extras = riderProfiles.filter(
    (profile) => !canonicalRiderEmails.has(profile.email),
  );

  console.log(
    `[riders] canonical active riders ensured: ${canonicalRiderEmails.size}`,
  );
  console.log(
    `[riders] active rider profiles currently in DB: ${riderProfiles.length}`,
  );

  if (extras.length > 0) {
    console.warn(
      '[riders] extra active rider profiles found. No accounts were deleted:',
    );
    for (const extra of extras) {
      console.warn(`  - ${extra.full_name} <${extra.email}> (${extra.id})`);
    }
  }
}
main().catch((err) => {
  console.error(err);
  process.exit(1);
});
