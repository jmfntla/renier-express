/**
 * Seed the shared Supabase project with the same baseline demo users
 * that the in-memory store starts with, so USE_IN_MEMORY_STORE=false is usable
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

const seedUsers: SeedUser[] = [
  {
    email: 'admin@renierexpress.local',
    password: 'admin123',
    fullName: 'Admin User',
    contactNumber: '09170000001',
    role: 'admin',
  },
  {
    email: 'rider@renierexpress.local',
    password: 'rider123',
    fullName: 'Rider User',
    contactNumber: '09170000002',
    role: 'rider',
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
    coverageZone: [
      'Bulacan',
      'North Metro Manila',
      'Caloocan',
      'Valenzuela',
      'Malabon',
      'Navotas',
    ],
    vehiclePlate: 'NTH-2208',
  },
  {
    email: 'rider.south@renierexpress.local',
    password: 'rider123',
    fullName: 'South Rider',
    contactNumber: '09170000009',
    role: 'rider',
    coverageZone: [
      'Metro Manila South',
      'Makati',
      'BGC',
      'Taguig',
      'Pasay',
      'Paranaque',
      'Muntinlupa',
      'Las Pinas',
      'Pateros',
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

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
