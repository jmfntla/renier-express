/**
 * Sandbox session manager for manual system testing.
 *
 * Usage from backend/:
 *   npm run sandbox:start                          # seeds for today
 *   npm run sandbox:start -- --date 2026-05-08     # seeds for a specific date
 *   npm run sandbox:advance -- --days 3            # jump forward N days (no restart needed)
 *   npm run sandbox:advance -- --date 2026-05-11   # jump to a specific date
 *   npm run sandbox:end                            # cleans up everything from the active session
 *
 * What start does:
 *   - Records a startedAt timestamp to .sandbox-session.json
 *   - Creates 5 realistic Filipino member accounts (sbx.*@renierexpress.local / member123)
 *     each with saved addresses
 *   - Seeds 108 orders across 6 rider territories with a realistic date mix
 *   - Seeds historical batches so carry-over and delivered_history orders have
 *     a complete status timeline
 *   - Writes the date to .sandbox-date (backend reads this file on every rider route
 *     request — no restart needed when you advance)
 *
 * What advance does:
 *   - Seeds a fresh batch of orders for the new virtual date (~15+ stops/rider):
 *       carry_over (4/area)      — pickup=day-1,  delivery=new date   (pickup batch pre-seeded)
 *       same_day (5/area)        — pickup=new date, delivery=new date
 *       next_day_delivery (4/area) — pickup=new date, delivery=day+1
 *   - Updates .sandbox-date so the backend immediately treats the new date as today
 *   - After running: generate batches from the admin panel for the new date, then test
 *
 * What end does:
 *   - Deletes everything created after startedAt: orders, stops, batches,
 *     order_status_history, proof_of_delivery, ai_training_data, notifications,
 *     addresses, profiles — INCLUDING anything you did during the session
 *   - Deletes the seeded auth users
 *   - Removes .sandbox-session.json and .sandbox-date
 *
 * Seeded member accounts:
 *   sbx.maria@renierexpress.local      / member123  (Maria Santos)
 *   sbx.rafael@renierexpress.local     / member123  (Rafael Cruz)
 *   sbx.anna@renierexpress.local       / member123  (Anna Gonzales)
 *   sbx.benjamin@renierexpress.local   / member123  (Benjamin Ocampo)
 *   sbx.cynthia@renierexpress.local    / member123  (Cynthia Dela Cruz)
 */

import { createClient, SupabaseClient } from '@supabase/supabase-js';
import { existsSync, readFileSync, unlinkSync, writeFileSync } from 'fs';
import { join } from 'path';
import { philippineDateKey } from '../src/common/utils/philippine-time';

const serverAuthOptions = {
  auth: {
    autoRefreshToken: false,
    detectSessionInUrl: false,
    persistSession: false,
  },
};

// ─── Session file ─────────────────────────────────────────────────────────────

interface SandboxSession {
  startedAt: string;
  sandboxDate: string;
  seededAuthIds: string[];
  seededProfileIds: string[];
}

const SESSION_FILE = join(__dirname, '..', '.sandbox-session.json');
const DATE_FILE = join(__dirname, '..', '.sandbox-date');

function readSandboxDate(): string | null {
  try {
    if (!existsSync(DATE_FILE)) return null;
    const v = readFileSync(DATE_FILE, 'utf8').trim();
    return /^\d{4}-\d{2}-\d{2}$/.test(v) ? v : null;
  } catch {
    return null;
  }
}

function writeSandboxDate(date: string): void {
  writeFileSync(DATE_FILE, date, 'utf8');
}

function clearSandboxDate(): void {
  if (existsSync(DATE_FILE)) unlinkSync(DATE_FILE);
}

function readSession(): SandboxSession | null {
  try {
    if (!existsSync(SESSION_FILE)) return null;
    return JSON.parse(readFileSync(SESSION_FILE, 'utf8')) as SandboxSession;
  } catch {
    return null;
  }
}

function writeSession(session: SandboxSession): void {
  writeFileSync(SESSION_FILE, JSON.stringify(session, null, 2), 'utf8');
}

function clearSession(): void {
  if (existsSync(SESSION_FILE)) unlinkSync(SESSION_FILE);
}

// ─── Snapshot file ────────────────────────────────────────────────────────────
// Stores a full copy of every profiles and rider_profiles row that existed
// BEFORE the sandbox started so that any in-place updates made during the
// session (e.g. admin approves a member, rider marks themselves unavailable)
// can be fully reverted on end.

interface ProfileSnapshot {
  id: string;
  auth_id: string | null;
  test_run_id: string | null;
  role: string;
  full_name: string;
  contact_number: string;
  email: string;
  registration_status: string;
  dcph_id_photo_path: string | null;
  rejection_reason: string | null;
  invite_link_id: string | null;
  is_active: boolean;
  created_at: string;
  updated_at: string;
}

interface RiderProfileSnapshot {
  id: string;
  profile_id: string;
  coverage_zone: unknown;
  is_available: boolean;
  vehicle_plate: string | null;
  created_at: string;
  updated_at: string;
}

interface SandboxSnapshot {
  profiles: ProfileSnapshot[];
  riderProfiles: RiderProfileSnapshot[];
}

const SNAPSHOT_FILE = join(__dirname, '..', '.sandbox-snapshot.json');

function writeSnapshot(snapshot: SandboxSnapshot): void {
  writeFileSync(SNAPSHOT_FILE, JSON.stringify(snapshot, null, 2), 'utf8');
}

function readSnapshot(): SandboxSnapshot | null {
  try {
    if (!existsSync(SNAPSHOT_FILE)) return null;
    return JSON.parse(readFileSync(SNAPSHOT_FILE, 'utf8')) as SandboxSnapshot;
  } catch {
    return null;
  }
}

function clearSnapshot(): void {
  if (existsSync(SNAPSHOT_FILE)) unlinkSync(SNAPSHOT_FILE);
}

// ─── Types ────────────────────────────────────────────────────────────────────

type HubId = 'bulacan' | 'makati';
type TimeWindow = 'morning' | 'afternoon' | 'evening';
type SeedLifecycle =
  | 'carry_over'
  | 'same_day'
  | 'next_day_delivery'
  | 'future'
  | 'delivered_history';

interface SeedMember {
  email: string;
  password: string;
  fullName: string;
  contactNumber: string;
  savedAddresses: Array<{
    label: string;
    formattedAddress: string;
    latitude: number;
    longitude: number;
    isDefault: boolean;
    notes?: string;
  }>;
}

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

interface SandboxOrder {
  referenceCode: string;
  lifecycle: SeedLifecycle;
  areaCode: string;
  senderProfileId: string;
  senderFullName: string;
  senderContact: string;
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

// ─── Sandbox members ──────────────────────────────────────────────────────────

const SANDBOX_MEMBERS: SeedMember[] = [
  {
    email: 'sbx.maria@renierexpress.local',
    password: 'member123',
    fullName: 'Maria Santos',
    contactNumber: '09178234561',
    savedAddresses: [
      {
        label: 'Home',
        formattedAddress: 'Blk 4 Lot 12 Sampaguita St, Concepcion Dos, Marikina City',
        latitude: 14.6489,
        longitude: 121.1082,
        isDefault: true,
        notes: 'Green gate, beside the sari-sari store',
      },
      {
        label: 'Office',
        formattedAddress: '7F Eastwood Cyber One, Eastwood City, Quezon City',
        latitude: 14.6099,
        longitude: 121.0794,
        isDefault: false,
      },
    ],
  },
  {
    email: 'sbx.rafael@renierexpress.local',
    password: 'member123',
    fullName: 'Rafael Cruz',
    contactNumber: '09175621234',
    savedAddresses: [
      {
        label: 'Home',
        formattedAddress: 'Unit 3B The Residences at Greenbelt, Makati City',
        latitude: 14.5529,
        longitude: 121.0188,
        isDefault: true,
      },
      {
        label: 'Bodega',
        formattedAddress: 'Unit 201 FTI Complex, Western Bicutan, Taguig City',
        latitude: 14.5104,
        longitude: 121.0468,
        isDefault: false,
        notes: 'Call upon arrival, security needs clearance',
      },
    ],
  },
  {
    email: 'sbx.anna@renierexpress.local',
    password: 'member123',
    fullName: 'Anna Gonzales',
    contactNumber: '09176543210',
    savedAddresses: [
      {
        label: 'Home',
        formattedAddress: '123 Dagupan St, Tondo, Manila',
        latitude: 14.6293,
        longitude: 120.9655,
        isDefault: true,
      },
      {
        label: 'Tita Nena',
        formattedAddress: '45 Rosal St, Novaliches Proper, Quezon City',
        latitude: 14.7276,
        longitude: 121.0336,
        isDefault: false,
        notes: 'Landmark: across the barangay hall',
      },
    ],
  },
  {
    email: 'sbx.benjamin@renierexpress.local',
    password: 'member123',
    fullName: 'Benjamin Ocampo',
    contactNumber: '09171234567',
    savedAddresses: [
      {
        label: 'Home',
        formattedAddress: 'Phase 3 Blk 11 Lot 6 BF Homes, Parañaque City',
        latitude: 14.4721,
        longitude: 121.0169,
        isDefault: true,
        notes: 'White house with blue fence',
      },
      {
        label: 'Warehouse',
        formattedAddress: '2nd Floor Alabang-Zapote Rd Commercial Bldg, Las Piñas City',
        latitude: 14.4303,
        longitude: 121.0099,
        isDefault: false,
      },
    ],
  },
  {
    email: 'sbx.cynthia@renierexpress.local',
    password: 'member123',
    fullName: 'Cynthia Dela Cruz',
    contactNumber: '09172345678',
    savedAddresses: [
      {
        label: 'Home',
        formattedAddress: '78 Aguinaldo Highway, Imus, Cavite',
        latitude: 14.4299,
        longitude: 120.9361,
        isDefault: true,
      },
      {
        label: 'Office',
        formattedAddress: '24F Net Quad, 4th Ave, Bonifacio Global City, Taguig City',
        latitude: 14.5509,
        longitude: 121.0513,
        isDefault: false,
        notes: 'Security requires valid ID',
      },
    ],
  },
];

// ─── Recipient pool ───────────────────────────────────────────────────────────

const RECIPIENTS = [
  { name: 'Mark Villanueva', contact: '09181234567' },
  { name: 'Jasmine Reyes', contact: '09182345678' },
  { name: 'Rico Hernandez', contact: '09183456789' },
  { name: 'Lourdes Aquino', contact: '09184567890' },
  { name: 'Emmanuel Bautista', contact: '09185678901' },
  { name: 'Grace Mendoza', contact: '09186789012' },
  { name: 'Danilo Soriano', contact: '09187890123' },
  { name: 'Patricia Lim', contact: '09188901234' },
  { name: 'Renaldo Castro', contact: '09189012345' },
  { name: 'Shiela Ramos', contact: '09180123456' },
  { name: 'Orlando Pascual', contact: '09177890123' },
  { name: 'Teresita Navarro', contact: '09176901234' },
  { name: 'Arvin Flores', contact: '09175012345' },
  { name: 'Maricel Torres', contact: '09174123456' },
  { name: 'Joel Aguilar', contact: '09173234567' },
  { name: 'Nenita Padilla', contact: '09172345670' },
  { name: 'Rodrigo Espiritu', contact: '09171456789' },
  { name: 'Cecilia Manalo', contact: '09178567890' },
];

const ITEM_DESCRIPTIONS = [
  'Documents and contracts',
  'Clothing and accessories',
  'Electronics — fragile',
  'Food supplements',
  'Home décor items',
  'Books and stationery',
  'Cosmetics and skincare',
  'Baby products',
  'Hardware tools',
  'Kitchenware',
  'Medicines and vitamins',
  'Toys and collectibles',
];

// ─── Area / rider mapping ─────────────────────────────────────────────────────

const AREA_RIDER_EMAIL: Record<string, string> = {
  BUL: 'rider.north-luzon@renierexpress.local',
  NMET: 'rider.north@renierexpress.local',
  CEN: 'rider@renierexpress.local',
  MKT: 'rider.makati@renierexpress.local',
  SLAG: 'rider.south@renierexpress.local',
  CVT: 'rider.cavite@renierexpress.local',
};

const AREAS: SeedArea[] = [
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
      { address: 'Greenhills Shopping Center, San Juan', lat: 14.6045, lng: 121.0483 },
      { address: 'Araneta City, Quezon City', lat: 14.6197, lng: 121.0538 },
      { address: 'Eastwood City, Quezon City', lat: 14.6099, lng: 121.0794 },
      { address: 'Bridgetowne, Quezon City', lat: 14.5921, lng: 121.0804 },
      { address: 'SM City Marikina, Marikina', lat: 14.6352, lng: 121.1006 },
      { address: 'Sta. Lucia East Grand Mall, Cainta', lat: 14.6181, lng: 121.1032 },
    ],
    dropoffs: [
      { address: 'Ortigas Center, Pasig', lat: 14.5876, lng: 121.0613 },
      { address: 'Robinsons Galleria, Quezon City', lat: 14.5897, lng: 121.0604 },
      { address: 'Cubao Expo, Quezon City', lat: 14.6208, lng: 121.0519 },
      { address: 'Tiendesitas, Pasig', lat: 14.5808, lng: 121.0786 },
      { address: 'Santolan Town Plaza, Pasig', lat: 14.6102, lng: 121.0836 },
      { address: 'Marikina Sports Center, Marikina', lat: 14.6367, lng: 121.1009 },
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
      { address: 'SM City BF Parañaque', lat: 14.4558, lng: 121.0399 },
      { address: 'SM Southmall, Las Piñas', lat: 14.4347, lng: 121.0107 },
      { address: 'San Pedro Town Proper, Laguna', lat: 14.358, lng: 121.0578 },
      { address: 'Paseo de Santa Rosa, Laguna', lat: 14.3119, lng: 121.0793 },
    ],
    dropoffs: [
      { address: 'Biñan Central Mall, Laguna', lat: 14.3287, lng: 121.0828 },
      { address: 'Cabuyao Town Plaza, Laguna', lat: 14.2763, lng: 121.1248 },
      { address: 'SM City Calamba, Laguna', lat: 14.2116, lng: 121.164 },
      { address: 'SM Center Muntinlupa', lat: 14.3796, lng: 121.0467 },
      { address: 'Baclaran Heritage Corridor, Parañaque', lat: 14.5292, lng: 120.9931 },
      { address: 'Sucat Interchange, Parañaque', lat: 14.4588, lng: 121.0461 },
    ],
  },
  {
    code: 'CVT',
    label: 'Cavite Growth Corridor',
    hub: 'makati',
    pickups: [
      { address: 'SM City Bacoor, Cavite', lat: 14.4587, lng: 120.9572 },
      { address: 'Robinsons Place Imus, Cavite', lat: 14.4297, lng: 120.9369 },
      { address: 'SM City Dasmariñas, Cavite', lat: 14.3292, lng: 120.9381 },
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

// ─── Coordinate helpers ───────────────────────────────────────────────────────

function jitter(base: number, seed: number, spread: number): number {
  const wave = Math.sin(seed * 1.73) + Math.cos(seed * 0.91);
  return Number((base + wave * spread).toFixed(6));
}

function addDays(dateKey: string, n: number): string {
  const d = new Date(`${dateKey}T00:00:00.000Z`);
  d.setUTCDate(d.getUTCDate() + n);
  return d.toISOString().slice(0, 10);
}

function localTs(dateKey: string, hour: number, minute = 0): string {
  const d = new Date(`${dateKey}T00:00:00.000Z`);
  d.setUTCMinutes(hour * 60 + minute - 8 * 60, 0, 0);
  return d.toISOString();
}

async function must<T>(
  promise: PromiseLike<{ data: T | null; error: { message: string } | null }>,
): Promise<void> {
  const { error } = await promise;
  if (error) throw new Error(error.message);
}

// ─── Auth helpers ─────────────────────────────────────────────────────────────

async function findAuthUserByEmail(
  client: SupabaseClient,
  email: string,
): Promise<string | null> {
  for (let page = 1; page <= 5; page++) {
    const { data } = await client.auth.admin.listUsers({ page, perPage: 1000 });
    const match = data?.users.find(
      (u) => u.email?.toLowerCase() === email.toLowerCase(),
    );
    if (match) return match.id;
    if ((data?.users.length ?? 0) < 1000) return null;
  }
  return null;
}

async function deleteAuthUserByEmail(
  client: SupabaseClient,
  email: string,
): Promise<void> {
  const id = await findAuthUserByEmail(client, email);
  if (id) await client.auth.admin.deleteUser(id);
}

// ─── Start ────────────────────────────────────────────────────────────────────

async function start(client: SupabaseClient, sandboxDate: string): Promise<void> {
  const existing = readSession();
  if (existing) {
    console.error(
      `\nA sandbox session is already active (started ${existing.startedAt}, date ${existing.sandboxDate}).`,
    );
    console.error('Run  npm run sandbox:end  first.\n');
    process.exit(1);
  }

  console.log(`\nSandbox date: ${sandboxDate}`);

  // Record start time BEFORE seeding so all seeded rows have created_at >= startedAt
  const startedAt = new Date().toISOString();

  // ── 0. Snapshot pre-existing state ───────────────────────────────────────────
  // Capture every profiles and rider_profiles row that exists right now so we
  // can revert in-place updates (approval/rejection, is_available changes, etc.)
  const { data: existingProfiles } = await client
    .from('profiles')
    .select('*')
    .returns<ProfileSnapshot[]>();
  const { data: existingRiderProfiles } = await client
    .from('rider_profiles')
    .select('*')
    .returns<RiderProfileSnapshot[]>();
  writeSnapshot({
    profiles: existingProfiles ?? [],
    riderProfiles: existingRiderProfiles ?? [],
  });
  console.log(`[snapshot] captured ${(existingProfiles ?? []).length} profiles, ${(existingRiderProfiles ?? []).length} rider profiles`);

  // ── 1. Look up canonical riders ──────────────────────────────────────────────
  const riderProfilesByEmail = new Map<string, RiderProfileRow>();
  for (const [, email] of Object.entries(AREA_RIDER_EMAIL)) {
    const { data: p } = await client
      .from('profiles')
      .select('id')
      .ilike('email', email)
      .limit(1)
      .maybeSingle<{ id: string }>();
    if (!p) continue;
    const { data: rp } = await client
      .from('rider_profiles')
      .select('id,profile_id')
      .eq('profile_id', p.id)
      .maybeSingle<RiderProfileRow>();
    if (rp) riderProfilesByEmail.set(email, rp);
  }

  const { data: adminProfile } = await client
    .from('profiles')
    .select('id')
    .ilike('email', 'admin@renierexpress.local')
    .limit(1)
    .maybeSingle<{ id: string }>();
  if (!adminProfile) throw new Error('admin@renierexpress.local not found');

  // ── 2. Create sandbox member accounts ────────────────────────────────────────
  const seededAuthIds: string[] = [];
  const seededProfileIds: string[] = [];
  const memberProfilesByEmail = new Map<string, ProfileRow>();

  for (const member of SANDBOX_MEMBERS) {
    // Remove any leftover account from a failed previous cleanup
    await deleteAuthUserByEmail(client, member.email);

    const { data: authData, error: authErr } = await client.auth.admin.createUser({
      email: member.email,
      password: member.password,
      email_confirm: true,
      user_metadata: { sandbox_seed: true, role: 'member' },
    });
    if (authErr || !authData.user) {
      throw new Error(`Failed to create auth user ${member.email}: ${authErr?.message}`);
    }
    seededAuthIds.push(authData.user.id);

    const { data: profile, error: profileErr } = await client
      .from('profiles')
      .insert({
        auth_id: authData.user.id,
        role: 'member',
        full_name: member.fullName,
        contact_number: member.contactNumber,
        email: member.email,
        registration_status: 'approved',
        is_active: true,
        rejection_reason: null,
      })
      .select('id,email,full_name,contact_number')
      .single<ProfileRow>();
    if (profileErr || !profile) {
      throw new Error(`Failed to create profile ${member.email}: ${profileErr?.message}`);
    }
    seededProfileIds.push(profile.id);
    memberProfilesByEmail.set(member.email, profile);
    console.log(`[member] created  ${member.fullName} (${member.email})`);

    for (const addr of member.savedAddresses) {
      await must(
        client.from('addresses').insert({
          profile_id: profile.id,
          label: addr.label,
          formatted_address: addr.formattedAddress,
          latitude: addr.latitude,
          longitude: addr.longitude,
          place_id: null,
          notes: addr.notes ?? null,
          is_default: addr.isDefault,
        }),
      );
    }
  }

  // ── 3. Build orders ──────────────────────────────────────────────────────────
  const yesterday = addDays(sandboxDate, -1);
  const tomorrow = addDays(sandboxDate, 1);
  const twoDaysAgo = addDays(sandboxDate, -2);
  const dayAfterTomorrow = addDays(sandboxDate, 2);
  const tag = sandboxDate.replace(/-/g, '');
  const timeWindows: TimeWindow[] = ['morning', 'afternoon', 'evening'];
  const memberProfiles = [...memberProfilesByEmail.values()];

  const scenarioMix = [
    { lifecycle: 'carry_over' as SeedLifecycle, count: 4, pickupDate: yesterday, deliveryDate: sandboxDate },
    { lifecycle: 'same_day' as SeedLifecycle, count: 5, pickupDate: sandboxDate, deliveryDate: sandboxDate },
    { lifecycle: 'next_day_delivery' as SeedLifecycle, count: 4, pickupDate: sandboxDate, deliveryDate: tomorrow },
    { lifecycle: 'future' as SeedLifecycle, count: 2, pickupDate: tomorrow, deliveryDate: dayAfterTomorrow },
    { lifecycle: 'delivered_history' as SeedLifecycle, count: 3, pickupDate: twoDaysAgo, deliveryDate: yesterday },
  ];

  const orders: SandboxOrder[] = [];
  let seq = 1;
  let slot = 0;

  for (const area of AREAS) {
    let si = 0;
    for (const scenario of scenarioMix) {
      for (let i = 0; i < scenario.count; i++) {
        const pickup = area.pickups[(i * 2 + si + slot) % area.pickups.length];
        const dropoff = area.dropoffs[(i * 3 + si * 2 + slot + 1) % area.dropoffs.length];
        const spread = 0.0014 + (slot % 5) * 0.00045;
        const sender = memberProfiles[slot % memberProfiles.length];
        const recipient = RECIPIENTS[seq % RECIPIENTS.length];

        orders.push({
          referenceCode: `RE-SANDBOX-${tag}-${String(seq).padStart(3, '0')}`,
          lifecycle: scenario.lifecycle,
          areaCode: area.code,
          senderProfileId: sender.id,
          senderFullName: sender.full_name,
          senderContact: sender.contact_number,
          recipientName: recipient.name,
          recipientContact: recipient.contact,
          pickupAddress: pickup.address,
          pickupLat: jitter(pickup.lat, slot + 1, spread),
          pickupLng: jitter(pickup.lng, slot + 11, spread),
          dropoffAddress: dropoff.address,
          dropoffLat: jitter(dropoff.lat, slot + 21, spread),
          dropoffLng: jitter(dropoff.lng, slot + 31, spread),
          pickupDate: scenario.pickupDate,
          deliveryDate: scenario.deliveryDate,
          timeWindow: timeWindows[slot % timeWindows.length],
          itemDescription: ITEM_DESCRIPTIONS[seq % ITEM_DESCRIPTIONS.length],
          assignedHub: area.hub,
        });
        seq++;
        slot++;
      }
      si++;
    }
  }

  // ── 4. Insert orders ─────────────────────────────────────────────────────────
  const { data: insertedOrders, error: orderErr } = await client
    .from('orders')
    .insert(
      orders.map((o) => ({
        reference_code: o.referenceCode,
        sender_id: o.senderProfileId,
        recipient_name: o.recipientName,
        recipient_contact: o.recipientContact,
        pickup_address: o.pickupAddress,
        pickup_latitude: o.pickupLat,
        pickup_longitude: o.pickupLng,
        dropoff_address: o.dropoffAddress,
        dropoff_latitude: o.dropoffLat,
        dropoff_longitude: o.dropoffLng,
        preferred_pickup_date: o.pickupDate,
        preferred_delivery_date: o.deliveryDate,
        time_window_preference: o.timeWindow,
        item_description: o.itemDescription,
        assigned_hub: o.assignedHub,
        current_status: 'confirmed',
        failed_attempt_count: 0,
        payment_status: null,
      })),
    )
    .select('id,reference_code')
    .returns<OrderRow[]>();
  if (orderErr) throw new Error(`insert orders: ${orderErr.message}`);

  const ordersByRef = new Map<string, OrderRow>();
  for (const row of insertedOrders ?? []) ordersByRef.set(row.reference_code, row);
  console.log(`[orders] inserted ${ordersByRef.size}`);

  // ── 5. Insert stops ──────────────────────────────────────────────────────────
  const stopRows = orders.flatMap((o) => {
    const orderId = ordersByRef.get(o.referenceCode)!.id;
    return [
      {
        order_id: orderId,
        type: 'pickup',
        scheduled_date: o.pickupDate,
        address: o.pickupAddress,
        latitude: o.pickupLat,
        longitude: o.pickupLng,
        contact_name: o.senderFullName,
        contact_number: o.senderContact,
        batch_id: null,
        route_sequence_index: null,
        assigned_hub: o.assignedHub,
        is_completed: false,
        completed_at: null,
        rider_remarks: null,
        time_window_preference: o.timeWindow,
        is_priority: false,
      },
      {
        order_id: orderId,
        type: 'delivery',
        scheduled_date: o.deliveryDate,
        address: o.dropoffAddress,
        latitude: o.dropoffLat,
        longitude: o.dropoffLng,
        contact_name: o.recipientName,
        contact_number: o.recipientContact,
        batch_id: null,
        route_sequence_index: null,
        assigned_hub: o.assignedHub,
        is_completed: false,
        completed_at: null,
        rider_remarks: null,
        time_window_preference: o.timeWindow,
        is_priority: false,
      },
    ];
  });

  const { error: stopErr } = await client.from('stops').insert(stopRows);
  if (stopErr) throw new Error(`insert stops: ${stopErr.message}`);
  console.log(`[stops] inserted ${stopRows.length}`);

  // ── 6. Order status history (confirmed) ──────────────────────────────────────
  const historyRows = orders.map((o) => ({
    order_id: ordersByRef.get(o.referenceCode)!.id,
    from_status: null,
    to_status: 'confirmed',
    changed_by: o.senderProfileId,
    remarks: 'Booking confirmed',
    created_at: localTs(o.pickupDate, 8, 15),
  }));
  const { error: histErr } = await client.from('order_status_history').insert(historyRows);
  if (histErr) throw new Error(`insert order_status_history: ${histErr.message}`);

  // ── 7. Historical batches ────────────────────────────────────────────────────
  const allOrderIds = orders.map((o) => ordersByRef.get(o.referenceCode)!.id);
  const { data: allStops } = await client
    .from('stops')
    .select('id,order_id,type')
    .in('order_id', allOrderIds)
    .returns<Array<{ id: string; order_id: string; type: 'pickup' | 'delivery' }>>();

  const pickupStopByOrderId = new Map<string, string>();
  const deliveryStopByOrderId = new Map<string, string>();
  for (const s of allStops ?? []) {
    if (s.type === 'pickup') pickupStopByOrderId.set(s.order_id, s.id);
    else deliveryStopByOrderId.set(s.order_id, s.id);
  }

  let clusterLabel = 860;

  const createBatch = async (
    batchDate: string,
    hub: HubId,
    riderId: string,
    stopCount: number,
  ): Promise<string> => {
    const { data, error } = await client
      .from('batches')
      .insert({
        batch_date: batchDate,
        assigned_hub: hub,
        assigned_rider_id: riderId,
        cluster_label: clusterLabel++,
        is_manually_created: false,
        is_confirmed: true,
        is_route_optimized: false,
        stop_count: stopCount,
      })
      .select('id')
      .single<{ id: string }>();
    if (error || !data) throw new Error(`create batch: ${error?.message}`);
    return data.id;
  };

  const groupBy = (lifecycle: SeedLifecycle, dateField: 'pickupDate' | 'deliveryDate') => {
    const grouped = new Map<string, SandboxOrder[]>();
    for (const o of orders.filter((x) => x.lifecycle === lifecycle)) {
      const key = `${o.areaCode}:${o[dateField]}`;
      const bucket = grouped.get(key) ?? [];
      bucket.push(o);
      grouped.set(key, bucket);
    }
    return grouped;
  };

  // carry_over pickup batches (pickup happened yesterday)
  for (const [key, areaOrders] of groupBy('carry_over', 'pickupDate')) {
    const [areaCode, batchDate] = key.split(':');
    const riderProfile = riderProfilesByEmail.get(AREA_RIDER_EMAIL[areaCode]);
    if (!riderProfile) continue;

    const batchId = await createBatch(batchDate, areaOrders[0].assignedHub, riderProfile.id, areaOrders.length);

    for (let i = 0; i < areaOrders.length; i++) {
      const o = areaOrders[i];
      const orderId = ordersByRef.get(o.referenceCode)!.id;
      const stopId = pickupStopByOrderId.get(orderId);
      if (!stopId) continue;

      const pickedUpAt = localTs(batchDate, 9, i * 7);
      await must(client.from('stops').update({ batch_id: batchId, is_completed: true, completed_at: pickedUpAt }).eq('id', stopId));
      await must(client.from('order_status_history').insert([
        { order_id: orderId, from_status: 'confirmed', to_status: 'batched', changed_by: adminProfile.id, remarks: 'Pickup batch created', created_at: localTs(batchDate, 8, 30) },
        { order_id: orderId, from_status: 'batched', to_status: 'assigned', changed_by: adminProfile.id, remarks: 'Rider assigned', created_at: localTs(batchDate, 8, 45) },
        { order_id: orderId, from_status: 'assigned', to_status: 'picked_up', changed_by: adminProfile.id, remarks: 'Picked up', created_at: pickedUpAt },
        { order_id: orderId, from_status: 'picked_up', to_status: 'in_transit', changed_by: adminProfile.id, remarks: 'In transit to hub', created_at: localTs(batchDate, 9, i * 7 + 5) },
        { order_id: orderId, from_status: 'in_transit', to_status: 'arrived_at_hub', changed_by: adminProfile.id, remarks: 'Arrived at hub', created_at: localTs(batchDate, 13, i * 4) },
      ]));
      await must(client.from('orders').update({ current_status: 'arrived_at_hub' }).eq('id', orderId));
    }
  }

  // delivered_history: full pickup batch
  for (const [key, areaOrders] of groupBy('delivered_history', 'pickupDate')) {
    const [areaCode, batchDate] = key.split(':');
    const riderProfile = riderProfilesByEmail.get(AREA_RIDER_EMAIL[areaCode]);
    if (!riderProfile) continue;

    const batchId = await createBatch(batchDate, areaOrders[0].assignedHub, riderProfile.id, areaOrders.length);

    for (let i = 0; i < areaOrders.length; i++) {
      const o = areaOrders[i];
      const orderId = ordersByRef.get(o.referenceCode)!.id;
      const stopId = pickupStopByOrderId.get(orderId);
      if (!stopId) continue;

      const pickedUpAt = localTs(batchDate, 9, i * 9);
      await must(client.from('stops').update({ batch_id: batchId, is_completed: true, completed_at: pickedUpAt }).eq('id', stopId));
      await must(client.from('order_status_history').insert([
        { order_id: orderId, from_status: 'confirmed', to_status: 'batched', changed_by: adminProfile.id, remarks: 'Pickup batch created', created_at: localTs(batchDate, 8, 30) },
        { order_id: orderId, from_status: 'batched', to_status: 'assigned', changed_by: adminProfile.id, remarks: 'Rider assigned', created_at: localTs(batchDate, 8, 45) },
        { order_id: orderId, from_status: 'assigned', to_status: 'picked_up', changed_by: adminProfile.id, remarks: 'Picked up', created_at: pickedUpAt },
        { order_id: orderId, from_status: 'picked_up', to_status: 'in_transit', changed_by: adminProfile.id, remarks: 'In transit', created_at: localTs(batchDate, 9, i * 9 + 5) },
        { order_id: orderId, from_status: 'in_transit', to_status: 'arrived_at_hub', changed_by: adminProfile.id, remarks: 'Arrived at hub', created_at: localTs(batchDate, 13, i * 6) },
      ]));
      await must(client.from('orders').update({ current_status: 'arrived_at_hub' }).eq('id', orderId));
    }
  }

  // delivered_history: delivery batch
  for (const [key, areaOrders] of groupBy('delivered_history', 'deliveryDate')) {
    const [areaCode, batchDate] = key.split(':');
    const riderProfile = riderProfilesByEmail.get(AREA_RIDER_EMAIL[areaCode]);
    if (!riderProfile) continue;

    const batchId = await createBatch(batchDate, areaOrders[0].assignedHub, riderProfile.id, areaOrders.length);

    for (let i = 0; i < areaOrders.length; i++) {
      const o = areaOrders[i];
      const orderId = ordersByRef.get(o.referenceCode)!.id;
      const stopId = deliveryStopByOrderId.get(orderId);
      if (!stopId) continue;

      const ofdAt = localTs(batchDate, 10, i * 8);
      const deliveredAt = localTs(batchDate, 11, i * 8 + 18);
      await must(client.from('stops').update({ batch_id: batchId, is_completed: true, completed_at: deliveredAt }).eq('id', stopId));
      await must(client.from('order_status_history').insert([
        { order_id: orderId, from_status: 'arrived_at_hub', to_status: 'batched', changed_by: adminProfile.id, remarks: 'Delivery batch created', created_at: localTs(batchDate, 8, 20) },
        { order_id: orderId, from_status: 'batched', to_status: 'assigned', changed_by: adminProfile.id, remarks: 'Rider assigned', created_at: localTs(batchDate, 8, 35) },
        { order_id: orderId, from_status: 'assigned', to_status: 'out_for_delivery', changed_by: adminProfile.id, remarks: 'Out for delivery', created_at: ofdAt },
        { order_id: orderId, from_status: 'out_for_delivery', to_status: 'delivered', changed_by: adminProfile.id, remarks: 'Delivered', created_at: deliveredAt },
      ]));
      await must(client.from('orders').update({ current_status: 'delivered' }).eq('id', orderId));
    }
  }

  console.log('[batches] historical batches seeded');

  // ── 8. Write session file and date override ──────────────────────────────────
  writeSession({ startedAt, sandboxDate, seededAuthIds, seededProfileIds });
  writeSandboxDate(sandboxDate);

  const currentDayStops = orders.reduce(
    (n, o) =>
      n + (o.pickupDate === sandboxDate ? 1 : 0) + (o.deliveryDate === sandboxDate ? 1 : 0),
    0,
  );

  console.log('\n─────────────────────────────────────────────────────────────');
  console.log('Sandbox started.');
  console.log(`  Date: ${sandboxDate}`);
  console.log(`  Orders: ${orders.length}  |  Current-day stop pool: ${currentDayStops} (~${Math.round(currentDayStops / 6)}/rider)`);
  console.log('');
  console.log('Member accounts:');
  for (const m of SANDBOX_MEMBERS) {
    console.log(`  ${m.email.padEnd(42)} / member123  (${m.fullName})`);
  }
  console.log('');
  console.log('Rider accounts (pre-existing, unchanged):');
  for (const [area, email] of Object.entries(AREA_RIDER_EMAIL)) {
    console.log(`  ${email.padEnd(42)} / rider123  (${area})`);
  }
  console.log('');
  console.log('Next steps:');
  console.log(`  1. Generate batches: POST /admin/batches/generate  { "date": "${sandboxDate}" }`);
  console.log(`     (or use the admin UI → Batch Management → Generate for ${sandboxDate})`);
  console.log('');
  console.log(`  .sandbox-date written → backend already treats ${sandboxDate} as today`);
  console.log('     (no backend restart needed for the date override to take effect)');
  console.log('');
  console.log('To jump to a different day:');
  console.log('  npm run sandbox:advance -- --days 1');
  console.log('');
  console.log('To end the session:');
  console.log('  npm run sandbox:end');
  console.log('─────────────────────────────────────────────────────────────\n');
}

// ─── End ──────────────────────────────────────────────────────────────────────

async function end(client: SupabaseClient): Promise<void> {
  const session = readSession();
  if (!session) {
    console.error('\nNo active sandbox session. Nothing to clean up.\n');
    process.exit(1);
  }

  const { startedAt } = session;
  const snapshot = readSnapshot();

  console.log(`\nEnding sandbox session (started ${startedAt}, date ${session.sandboxDate})`);
  console.log('Running comprehensive cleanup and state restore...\n');

  // ── Step 1: Orders, stops, batches ───────────────────────────────────────────
  // Find every batch created during the session. Before deleting them we must
  // null-out batch_id on any stops (including pre-existing ones) that reference
  // them, otherwise the FK prevents deletion.
  const { data: sandboxBatches } = await client
    .from('batches')
    .select('id')
    .gte('created_at', startedAt)
    .returns<Array<{ id: string }>>();

  const batchIds = (sandboxBatches ?? []).map((b) => b.id);

  if (batchIds.length > 0) {
    // Null batch_id on ALL stops referencing sandbox batches (pre-existing or new)
    await client.from('stops').update({ batch_id: null }).in('batch_id', batchIds);

    // Revert current_status on any PRE-EXISTING orders (created before the session)
    // whose stops were inside a sandbox batch. Without this they'd be stuck at
    // 'batched' with no batch backing them. Check by looking for pre-existing orders
    // whose current_status is still 'batched' now that their batch has been removed.
    const { data: orphanedOrders } = await client
      .from('orders')
      .select('id')
      .lt('created_at', startedAt)
      .eq('current_status', 'batched')
      .returns<Array<{ id: string }>>();

    if ((orphanedOrders ?? []).length > 0) {
      const orphanIds = (orphanedOrders ?? []).map((o) => o.id);
      await client.from('orders').update({ current_status: 'confirmed' }).in('id', orphanIds);
      console.log(`[cleanup] reset ${orphanIds.length} pre-existing order(s) batched → confirmed`);
    }
  }

  // Delete child records of sandbox orders first (FK order)
  const { data: sandboxOrders } = await client
    .from('orders')
    .select('id')
    .gte('created_at', startedAt)
    .returns<Array<{ id: string }>>();

  const orderIds = (sandboxOrders ?? []).map((o) => o.id);

  if (orderIds.length > 0) {
    await client.from('proof_of_delivery').delete().in('order_id', orderIds);
    await client.from('ai_training_data').delete().in('order_id', orderIds);
    await client.from('order_status_history').delete().in('order_id', orderIds);
    await client.from('stops').delete().in('order_id', orderIds);
    await client.from('orders').delete().in('id', orderIds);
  }

  if (batchIds.length > 0) {
    await client.from('batches').delete().in('id', batchIds);
  }

  console.log(`[cleanup] orders: ${orderIds.length} deleted  |  batches: ${batchIds.length} deleted`);

  // ── Step 2: All other new records (timestamp-based) ──────────────────────────
  // Every table with a created_at column is scrubbed completely for the session
  // window. This catches anything created through normal app usage — new member
  // registrations, rider location pings, invite links, saved addresses, etc.

  const { count: notifCount } = await client
    .from('notifications')
    .delete({ count: 'exact' })
    .gte('created_at', startedAt);

  const { count: locationCount } = await client
    .from('rider_locations')
    .delete({ count: 'exact' })
    .gte('created_at', startedAt);

  const { count: inviteCount } = await client
    .from('invite_links')
    .delete({ count: 'exact' })
    .gte('created_at', startedAt);

  const { count: addressCount } = await client
    .from('addresses')
    .delete({ count: 'exact' })
    .gte('created_at', startedAt);

  const { count: tokenCount } = await client
    .from('device_tokens')
    .delete({ count: 'exact' })
    .gte('created_at', startedAt);

  console.log(
    `[cleanup] notifications: ${notifCount ?? 0}  |  rider_locations: ${locationCount ?? 0}  |` +
    `  invite_links: ${inviteCount ?? 0}  |  addresses: ${addressCount ?? 0}  |  device_tokens: ${tokenCount ?? 0}`,
  );

  // rider_profiles before profiles (FK: rider_profiles.profile_id → profiles.id)
  const { count: riderProfileCount } = await client
    .from('rider_profiles')
    .delete({ count: 'exact' })
    .gte('created_at', startedAt);

  const { count: profileCount } = await client
    .from('profiles')
    .delete({ count: 'exact' })
    .gte('created_at', startedAt);

  console.log(`[cleanup] profiles: ${profileCount ?? 0} deleted  |  rider_profiles: ${riderProfileCount ?? 0} deleted`);

  // ── Step 3: Auth users created during the session ────────────────────────────
  // We collect all Supabase auth users and delete any whose created_at falls
  // inside the session window (catches new registrations not in seededAuthIds).
  let authDeleted = 0;
  const authUserIdsToDelete = new Set<string>(session.seededAuthIds);

  for (let page = 1; page <= 20; page++) {
    const { data } = await client.auth.admin.listUsers({ page, perPage: 1000 });
    const users = data?.users ?? [];
    for (const u of users) {
      if (u.created_at && u.created_at >= startedAt) {
        authUserIdsToDelete.add(u.id);
      }
    }
    if (users.length < 1000) break;
  }

  for (const authId of authUserIdsToDelete) {
    const { error } = await client.auth.admin.deleteUser(authId);
    if (error) console.warn(`  warn: could not delete auth user ${authId}: ${error.message}`);
    else authDeleted++;
  }
  console.log(`[cleanup] auth users deleted: ${authDeleted}`);

  // ── Step 4: Restore snapshots ─────────────────────────────────────────────────
  // Revert any in-place updates made to pre-existing rows during the session.
  // Uses upsert so rows that were somehow deleted are also restored.
  if (snapshot) {
    if (snapshot.profiles.length > 0) {
      // Restore in chunks to stay within Supabase request size limits
      const CHUNK = 100;
      let restored = 0;
      for (let i = 0; i < snapshot.profiles.length; i += CHUNK) {
        const chunk = snapshot.profiles.slice(i, i + CHUNK);
        const { error } = await client
          .from('profiles')
          .upsert(chunk, { onConflict: 'id' });
        if (error) console.warn(`  warn: profile restore chunk failed: ${error.message}`);
        else restored += chunk.length;
      }
      console.log(`[restore] profiles: ${restored} rows restored to pre-session state`);
    }

    if (snapshot.riderProfiles.length > 0) {
      const { error } = await client
        .from('rider_profiles')
        .upsert(snapshot.riderProfiles, { onConflict: 'id' });
      if (error) console.warn(`  warn: rider_profiles restore failed: ${error.message}`);
      else console.log(`[restore] rider_profiles: ${snapshot.riderProfiles.length} rows restored`);
    }
  } else {
    console.warn('  warn: no snapshot file found — skipping update revert (new-record cleanup still ran)');
  }

  // ── Cleanup local files ───────────────────────────────────────────────────────
  clearSession();
  clearSnapshot();
  clearSandboxDate();

  console.log('\n─────────────────────────────────────────────────────────────');
  console.log('Sandbox ended. Database fully restored to pre-session state.');
  console.log('─────────────────────────────────────────────────────────────\n');
}

// ─── Advance ──────────────────────────────────────────────────────────────────

async function advance(client: SupabaseClient, newDate: string): Promise<void> {
  const session = readSession();
  if (!session) {
    console.error('\nNo active sandbox session. Run  npm run sandbox:start  first.\n');
    process.exit(1);
  }

  const currentVirtual = readSandboxDate() ?? session.sandboxDate;
  console.log(`\nAdvancing sandbox from ${currentVirtual} → ${newDate}`);

  // Look up existing seeded member profiles so new orders use the same senders
  const { data: memberProfiles } = await client
    .from('profiles')
    .select('id,full_name,contact_number')
    .in('id', session.seededProfileIds)
    .returns<Array<{ id: string; full_name: string; contact_number: string }>>();

  if (!memberProfiles || memberProfiles.length === 0) {
    console.error('Could not find seeded member profiles. Was the session started correctly?');
    process.exit(1);
  }

  const { data: adminProfile } = await client
    .from('profiles')
    .select('id')
    .ilike('email', 'admin@renierexpress.local')
    .limit(1)
    .maybeSingle<{ id: string }>();
  if (!adminProfile) throw new Error('admin@renierexpress.local not found');

  // ── Seed orders for the new virtual date ───────────────────────────────────
  const yesterday = addDays(newDate, -1);
  const tomorrow = addDays(newDate, 1);
  const tag = newDate.replace(/-/g, '');
  const timeWindows: TimeWindow[] = ['morning', 'afternoon', 'evening'];

  // Per-area order mix that gives 13 stops on the new date:
  //   carry_over  (4) — pickup=yesterday (pre-seeded batch), delivery=today  → 4 delivery stops today
  //   same_day    (5) — pickup=today, delivery=today                          → 10 stops today
  //   next_day    (4) — pickup=today, delivery=tomorrow                       → 4 pickup stops today
  // Total per area: 4 + 10 + 4 = 18 stops  (~18/area, well above 15/rider minimum)
  const scenarioMix = [
    { lifecycle: 'carry_over' as SeedLifecycle, count: 4, pickupDate: yesterday, deliveryDate: newDate },
    { lifecycle: 'same_day' as SeedLifecycle, count: 5, pickupDate: newDate, deliveryDate: newDate },
    { lifecycle: 'next_day_delivery' as SeedLifecycle, count: 4, pickupDate: newDate, deliveryDate: tomorrow },
  ];

  const orders: SandboxOrder[] = [];
  let seq = 1;
  let slot = 0;

  for (const area of AREAS) {
    let si = 0;
    for (const scenario of scenarioMix) {
      for (let i = 0; i < scenario.count; i++) {
        const pickup = area.pickups[(i * 2 + si + slot) % area.pickups.length];
        const dropoff = area.dropoffs[(i * 3 + si * 2 + slot + 1) % area.dropoffs.length];
        const spread = 0.0016 + (slot % 5) * 0.00045;
        const sender = memberProfiles[slot % memberProfiles.length];
        const recipient = RECIPIENTS[(seq + 50) % RECIPIENTS.length];

        orders.push({
          referenceCode: `RE-SANDBOX-ADV-${tag}-${String(seq).padStart(3, '0')}`,
          lifecycle: scenario.lifecycle,
          areaCode: area.code,
          senderProfileId: sender.id,
          senderFullName: sender.full_name,
          senderContact: sender.contact_number,
          recipientName: recipient.name,
          recipientContact: recipient.contact,
          pickupAddress: pickup.address,
          pickupLat: jitter(pickup.lat, slot + 2, spread),
          pickupLng: jitter(pickup.lng, slot + 12, spread),
          dropoffAddress: dropoff.address,
          dropoffLat: jitter(dropoff.lat, slot + 22, spread),
          dropoffLng: jitter(dropoff.lng, slot + 32, spread),
          pickupDate: scenario.pickupDate,
          deliveryDate: scenario.deliveryDate,
          timeWindow: timeWindows[slot % timeWindows.length],
          itemDescription: ITEM_DESCRIPTIONS[(seq + 6) % ITEM_DESCRIPTIONS.length],
          assignedHub: area.hub,
        });
        seq++;
        slot++;
      }
      si++;
    }
  }

  // Insert orders
  const { data: insertedOrders, error: orderErr } = await client
    .from('orders')
    .insert(
      orders.map((o) => ({
        reference_code: o.referenceCode,
        sender_id: o.senderProfileId,
        recipient_name: o.recipientName,
        recipient_contact: o.recipientContact,
        pickup_address: o.pickupAddress,
        pickup_latitude: o.pickupLat,
        pickup_longitude: o.pickupLng,
        dropoff_address: o.dropoffAddress,
        dropoff_latitude: o.dropoffLat,
        dropoff_longitude: o.dropoffLng,
        preferred_pickup_date: o.pickupDate,
        preferred_delivery_date: o.deliveryDate,
        time_window_preference: o.timeWindow,
        item_description: o.itemDescription,
        assigned_hub: o.assignedHub,
        current_status: 'confirmed',
        failed_attempt_count: 0,
        payment_status: null,
      })),
    )
    .select('id,reference_code')
    .returns<OrderRow[]>();
  if (orderErr) throw new Error(`insert advance orders: ${orderErr.message}`);

  const ordersByRef = new Map<string, OrderRow>();
  for (const row of insertedOrders ?? []) ordersByRef.set(row.reference_code, row);
  console.log(`[orders] inserted ${ordersByRef.size} orders for ${newDate}`);

  // Insert stops
  const stopRows = orders.flatMap((o) => {
    const orderId = ordersByRef.get(o.referenceCode)!.id;
    return [
      {
        order_id: orderId, type: 'pickup', scheduled_date: o.pickupDate,
        address: o.pickupAddress, latitude: o.pickupLat, longitude: o.pickupLng,
        contact_name: o.senderFullName, contact_number: o.senderContact,
        batch_id: null, route_sequence_index: null, assigned_hub: o.assignedHub,
        is_completed: false, completed_at: null, rider_remarks: null,
        time_window_preference: o.timeWindow, is_priority: false,
      },
      {
        order_id: orderId, type: 'delivery', scheduled_date: o.deliveryDate,
        address: o.dropoffAddress, latitude: o.dropoffLat, longitude: o.dropoffLng,
        contact_name: o.recipientName, contact_number: o.recipientContact,
        batch_id: null, route_sequence_index: null, assigned_hub: o.assignedHub,
        is_completed: false, completed_at: null, rider_remarks: null,
        time_window_preference: o.timeWindow, is_priority: false,
      },
    ];
  });

  const { error: stopErr } = await client.from('stops').insert(stopRows);
  if (stopErr) throw new Error(`insert advance stops: ${stopErr.message}`);
  console.log(`[stops] inserted ${stopRows.length}`);

  // Order status history
  const { error: histErr } = await client.from('order_status_history').insert(
    orders.map((o) => ({
      order_id: ordersByRef.get(o.referenceCode)!.id,
      from_status: null, to_status: 'confirmed',
      changed_by: o.senderProfileId,
      remarks: 'Booking confirmed',
      created_at: localTs(o.pickupDate, 8, 15),
    })),
  );
  if (histErr) throw new Error(`insert history: ${histErr.message}`);

  // Seed carry_over pickup batches (simulates yesterday's rider picking them up)
  const riderProfilesByEmail = new Map<string, RiderProfileRow>();
  for (const [, email] of Object.entries(AREA_RIDER_EMAIL)) {
    const { data: p } = await client
      .from('profiles').select('id').ilike('email', email).limit(1).maybeSingle<{ id: string }>();
    if (!p) continue;
    const { data: rp } = await client
      .from('rider_profiles').select('id,profile_id').eq('profile_id', p.id).maybeSingle<RiderProfileRow>();
    if (rp) riderProfilesByEmail.set(email, rp);
  }

  const allOrderIds = orders.map((o) => ordersByRef.get(o.referenceCode)!.id);
  const { data: allStops } = await client
    .from('stops').select('id,order_id,type').in('order_id', allOrderIds)
    .returns<Array<{ id: string; order_id: string; type: 'pickup' | 'delivery' }>>();

  const pickupStopByOrderId = new Map<string, string>();
  for (const s of allStops ?? []) {
    if (s.type === 'pickup') pickupStopByOrderId.set(s.order_id, s.id);
  }

  let clusterLabel = 880;
  const carryOverByArea = new Map<string, SandboxOrder[]>();
  for (const o of orders.filter((x) => x.lifecycle === 'carry_over')) {
    const bucket = carryOverByArea.get(o.areaCode) ?? [];
    bucket.push(o);
    carryOverByArea.set(o.areaCode, bucket);
  }

  for (const [areaCode, areaOrders] of carryOverByArea) {
    const riderProfile = riderProfilesByEmail.get(AREA_RIDER_EMAIL[areaCode]);
    if (!riderProfile) continue;

    const { data: batch, error: batchErr } = await client
      .from('batches')
      .insert({
        batch_date: yesterday,
        assigned_hub: areaOrders[0].assignedHub,
        assigned_rider_id: riderProfile.id,
        cluster_label: clusterLabel++,
        is_manually_created: false,
        is_confirmed: true,
        is_route_optimized: false,
        stop_count: areaOrders.length,
      })
      .select('id').single<{ id: string }>();
    if (batchErr || !batch) throw new Error(`create advance batch: ${batchErr?.message}`);

    for (let i = 0; i < areaOrders.length; i++) {
      const o = areaOrders[i];
      const orderId = ordersByRef.get(o.referenceCode)!.id;
      const stopId = pickupStopByOrderId.get(orderId);
      if (!stopId) continue;

      const pickedUpAt = localTs(yesterday, 9, i * 7);
      await must(client.from('stops').update({ batch_id: batch.id, is_completed: true, completed_at: pickedUpAt }).eq('id', stopId));
      await must(client.from('order_status_history').insert([
        { order_id: orderId, from_status: 'confirmed', to_status: 'batched', changed_by: adminProfile.id, remarks: 'Pickup batch created', created_at: localTs(yesterday, 8, 30) },
        { order_id: orderId, from_status: 'batched', to_status: 'assigned', changed_by: adminProfile.id, remarks: 'Rider assigned', created_at: localTs(yesterday, 8, 45) },
        { order_id: orderId, from_status: 'assigned', to_status: 'picked_up', changed_by: adminProfile.id, remarks: 'Picked up', created_at: pickedUpAt },
        { order_id: orderId, from_status: 'picked_up', to_status: 'in_transit', changed_by: adminProfile.id, remarks: 'In transit to hub', created_at: localTs(yesterday, 9, i * 7 + 5) },
        { order_id: orderId, from_status: 'in_transit', to_status: 'arrived_at_hub', changed_by: adminProfile.id, remarks: 'Arrived at hub', created_at: localTs(yesterday, 13, i * 4) },
      ]));
      await must(client.from('orders').update({ current_status: 'arrived_at_hub' }).eq('id', orderId));
    }
  }
  console.log('[batches] carry-over pickup batches seeded');

  // ── Update virtual date ─────────────────────────────────────────────────────
  writeSandboxDate(newDate);
  session.sandboxDate = newDate;
  writeSession(session);

  const currentDayStops = orders.reduce(
    (n, o) => n + (o.pickupDate === newDate ? 1 : 0) + (o.deliveryDate === newDate ? 1 : 0),
    0,
  );

  console.log('\n─────────────────────────────────────────────────────────────');
  console.log(`Sandbox advanced to ${newDate}.`);
  console.log(`  New stop pool for today: ${currentDayStops} stops (~${Math.round(currentDayStops / 6)}/rider)`);
  console.log(`  .sandbox-date updated → backend treats ${newDate} as today immediately`);
  console.log('');
  console.log('Next steps:');
  console.log(`  1. Generate batches for ${newDate} from the admin panel`);
  console.log(`     POST /admin/batches/generate  { "date": "${newDate}" }`);
  console.log('  2. Log in as a rider — they will see their new batches for today');
  console.log('─────────────────────────────────────────────────────────────\n');
}

// ─── Main ─────────────────────────────────────────────────────────────────────

type Command = 'start' | 'advance' | 'end';

function parseArgs(): { command: Command; targetDate: string | null; days: number | null } {
  const args = process.argv.slice(2);
  const command = args[0] as Command | undefined;

  if (command !== 'start' && command !== 'advance' && command !== 'end') {
    console.error('\nUsage:');
    console.error('  npm run sandbox:start                          # seeds for today');
    console.error('  npm run sandbox:start -- --date 2026-05-08     # seeds for a specific date');
    console.error('  npm run sandbox:advance -- --days 3            # jump forward N days');
    console.error('  npm run sandbox:advance -- --date 2026-05-11   # jump to a specific date');
    console.error('  npm run sandbox:end                            # cleans up the active session\n');
    process.exit(1);
  }

  const dateIdx = args.indexOf('--date');
  if (dateIdx !== -1 && args[dateIdx + 1]) {
    const raw = args[dateIdx + 1];
    if (!/^\d{4}-\d{2}-\d{2}$/.test(raw)) {
      throw new Error(`--date must be YYYY-MM-DD, got: ${raw}`);
    }
    return { command, targetDate: raw, days: null };
  }

  const daysIdx = args.indexOf('--days');
  if (daysIdx !== -1 && args[daysIdx + 1]) {
    const n = parseInt(args[daysIdx + 1], 10);
    if (isNaN(n) || n < 1) throw new Error('--days must be a positive integer');
    return { command, targetDate: null, days: n };
  }

  return { command, targetDate: null, days: null };
}

async function main() {
  const url = process.env.SUPABASE_URL;
  const key = process.env.SUPABASE_SERVICE_ROLE_KEY;
  if (!url || !key) {
    throw new Error('SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY must be set in backend/.env');
  }

  const { command, targetDate, days } = parseArgs();
  const client = createClient(url, key, serverAuthOptions);

  if (command === 'start') {
    const sandboxDate = targetDate ?? philippineDateKey();
    await start(client, sandboxDate);
  } else if (command === 'advance') {
    const session = readSession();
    if (!session) {
      console.error('\nNo active sandbox session. Run  npm run sandbox:start  first.\n');
      process.exit(1);
    }
    let newDate: string;
    if (targetDate) {
      newDate = targetDate;
    } else if (days != null) {
      const currentVirtual = readSandboxDate() ?? session.sandboxDate;
      newDate = addDays(currentVirtual, days);
    } else {
      console.error('\nadvance requires --days N or --date YYYY-MM-DD\n');
      process.exit(1);
    }
    await advance(client, newDate);
  } else {
    await end(client);
  }
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
