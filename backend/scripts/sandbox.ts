/**
 * DEPRECATED — superseded by the simulation harness (SIMULATION_ENABLED=true,
 * control panel at GET /simulation, CLI at `npm run sim`).
 *
 * Two things are now false in the documentation below:
 *   - It talks to Supabase, which this deployment no longer runs on, so none
 *     of these commands work against the Postgres staging database.
 *   - `advance` wrote a `.sandbox-date` file that RouteService read to fake
 *     "today" for rider routes and nothing else. That reader is gone, replaced
 *     by ClockService, so writing the file now changes nothing anywhere.
 *
 * `end` also deletes everything created after the session started, including
 * work done by other people during it. The replacement deletes strictly by run
 * tag instead. Kept only for reference until it is removed.
 */

/**
 * Sandbox session manager for manual system testing.
 *
 * Usage from backend/:
 *   npm run sandbox:start                          # seeds for today
 *   npm run sandbox:start -- --date 2026-05-08     # seeds for a specific date
 *   npm run sandbox:advance -- --days 3            # jump the virtual date forward N days (no seeding)
 *   npm run sandbox:advance -- --date 2026-05-11   # jump to a specific date (no seeding)
 *   npm run sandbox:seed                           # seed orders for the current virtual date
 *   npm run sandbox:seed -- --date 2026-05-11      # seed orders for a specific date
 *   npm run sandbox:end                            # cleans up everything from the active session
 *
 * What start does:
 *   - Records a startedAt timestamp to .sandbox-session.json
 *   - Snapshots all existing profiles and rider_profiles for restore on end
 *   - Creates 5 realistic Filipino member accounts (sbx.*@renierexpress.local / member123)
 *     each with saved addresses
 *   - Writes the date to .sandbox-date (backend reads this file on every rider route
 *     request — no restart needed when you advance)
 *   - Does NOT seed any orders — run sandbox:seed separately
 *
 * What advance does:
 *   - ONLY updates .sandbox-date so the backend immediately treats the new date as today
 *   - Does NOT seed any orders — run sandbox:seed separately if you need orders for that day
 *
 * What seed does:
 *   - Seeds a fresh batch of orders for the target virtual date (~18 stops/rider):
 *       carry_over (4/area)        — pickup=day-1, delivery=target   (pickup batch pre-seeded)
 *       same_day (5/area)          — pickup=target, delivery=target
 *       next_day_delivery (4/area) — pickup=target, delivery=day+1
 *   - Target date defaults to the current virtual date; pass --date to override
 *   - After running: generate batches from the admin panel for that date, then test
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
  city: string;
  lat: number;
  lng: number;
}

interface SeedArea {
  code: string;
  label: string;
  hub: HubId;
  points: SeedPoint[];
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
  '1:18 AUTOart Honda NSX Type R — Berlina Black',
  '1:64 Hot Wheels Toyota Supra A90 — Turbulance',
  '1:43 Kyosho Nissan Skyline GT-R R34 — Midnight Purple II',
  '1:24 Maisto Ferrari 488 GTB — Rosso Corsa',
  '1:64 Tomica Toyota Land Cruiser 300 — Pearl White',
  '1:18 Bburago Lamborghini Aventador SVJ — Verde Mantis',
  '1:64 Tarmac Works Mitsubishi Lancer Evo VI TME — Passion Red',
  '1:43 LCD Models Isuzu D-Max Space Cab — Sapphire Blue',
  '1:64 Hot Wheels Ford Mustang Shelby GT500 — Shadow Black',
  '1:18 AUTOart Mazda RX-7 FD3S — Vintage Red',
  '1:64 Matchbox Volkswagen Golf GTI Mk8 — White Silver',
  '1:24 Bburago Porsche 911 GT3 RS — Guards Orange',
  '1:18 Kyosho BMW M3 E46 — Individual Laguna Seca Blue',
  '1:64 Hot Wheels Pagani Huayra Roadster BC — Bianco Benny',
  '1:43 Tarmac Works Honda Civic Type R FK8 — Rallye Red',
  '1:18 LCD Models Toyota Alphard Executive Lounge — Precious Silver',
  '1:64 Tomica Subaru Impreza WRX STI — WR Blue Mica',
  '1:24 Maisto Aston Martin DB11 V12 — Magnetic Silver',
  '1:64 Hot Wheels Mazda RX-3 — Spectraflame Gold',
  '1:18 Solido Alpine A110 Première Edition — Bleu Alpine',
  '1:43 Spark Toyota GR86 — Halo White',
  '1:64 Tarmac Works Porsche 911 GT3 R — White / ADAC',
  '1:18 Kyosho Subaru Impreza 22B — Sonic Blue Mica',
  '1:64 Hot Wheels Nissan 240SX — Pearl Yellow',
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
    points: [
      { address: 'SM City Marilao', city: 'Marilao, Bulacan', lat: 14.7584, lng: 120.9567 },
      { address: 'Bocaue Town Center', city: 'Bocaue, Bulacan', lat: 14.7986, lng: 120.9263 },
      { address: 'Guiguinto Municipal Hall', city: 'Guiguinto, Bulacan', lat: 14.8332, lng: 120.8837 },
      { address: 'Malolos Capitol Complex', city: 'Malolos, Bulacan', lat: 14.8467, lng: 120.8108 },
      { address: 'Baliwag Town Center', city: 'Baliwag, Bulacan', lat: 14.9547, lng: 120.8985 },
      { address: 'Meycauayan Commercial Center', city: 'Meycauayan, Bulacan', lat: 14.7361, lng: 120.9606 },
      { address: 'Plaridel Public Market', city: 'Plaridel, Bulacan', lat: 14.8871, lng: 120.8551 },
      { address: 'Santa Maria Municipal Hall', city: 'Santa Maria, Bulacan', lat: 14.8177, lng: 121.0014 },
    ],
  },
  {
    code: 'NMET',
    label: 'North Metro Belt',
    hub: 'bulacan',
    points: [
      { address: 'Monumento Circle', city: 'Caloocan City', lat: 14.657, lng: 120.9837 },
      { address: "Valenzuela People's Park", city: 'Valenzuela City', lat: 14.7004, lng: 120.983 },
      { address: 'SM City Fairview', city: 'Quezon City', lat: 14.7349, lng: 121.0563 },
      { address: 'Novaliches Bayan', city: 'Quezon City', lat: 14.7206, lng: 121.0402 },
      { address: 'Navotas City Hall', city: 'Navotas City', lat: 14.6667, lng: 120.9412 },
      { address: 'Malabon City Hall', city: 'Malabon City', lat: 14.6685, lng: 120.9562 },
      { address: 'Tandang Sora Avenue', city: 'Quezon City', lat: 14.6778, lng: 121.0425 },
      { address: 'North Caloocan City Hall', city: 'Caloocan City', lat: 14.7565, lng: 121.0446 },
    ],
  },
  {
    code: 'CEN',
    label: 'Central East Metro',
    hub: 'makati',
    points: [
      { address: 'Greenhills Shopping Center', city: 'San Juan City', lat: 14.6045, lng: 121.0483 },
      { address: 'Araneta City', city: 'Quezon City', lat: 14.6197, lng: 121.0538 },
      { address: 'Eastwood City', city: 'Quezon City', lat: 14.6099, lng: 121.0794 },
      { address: 'Bridgetowne', city: 'Quezon City', lat: 14.5921, lng: 121.0804 },
      { address: 'SM City Marikina', city: 'Marikina City', lat: 14.6352, lng: 121.1006 },
      { address: 'Sta. Lucia East Grand Mall', city: 'Cainta, Rizal', lat: 14.6181, lng: 121.1032 },
      { address: 'Ortigas Center', city: 'Pasig City', lat: 14.5876, lng: 121.0613 },
      { address: 'Tiendesitas', city: 'Pasig City', lat: 14.5808, lng: 121.0786 },
    ],
  },
  {
    code: 'MKT',
    label: 'Makati BGC Corridor',
    hub: 'makati',
    points: [
      { address: 'Salcedo Village', city: 'Makati City', lat: 14.5571, lng: 121.0248 },
      { address: 'Legazpi Village', city: 'Makati City', lat: 14.5532, lng: 121.0142 },
      { address: 'Circuit Makati', city: 'Makati City', lat: 14.5564, lng: 121.0211 },
      { address: 'Power Plant Mall', city: 'Makati City', lat: 14.5668, lng: 121.0382 },
      { address: 'Bonifacio High Street', city: 'Taguig City', lat: 14.5492, lng: 121.051 },
      { address: 'SM Aura Premier', city: 'Taguig City', lat: 14.5468, lng: 121.0543 },
      { address: 'Uptown Mall BGC', city: 'Taguig City', lat: 14.5537, lng: 121.0528 },
      { address: 'McKinley Hill', city: 'Taguig City', lat: 14.5335, lng: 121.0506 },
    ],
  },
  {
    code: 'SLAG',
    label: 'South Metro Laguna',
    hub: 'makati',
    points: [
      { address: 'SM City BF Paranaque', city: 'Paranaque City', lat: 14.4558, lng: 121.0399 },
      { address: 'Sucat Interchange', city: 'Paranaque City', lat: 14.4588, lng: 121.0461 },
      { address: 'SM Southmall', city: 'Las Pinas City', lat: 14.4347, lng: 121.0107 },
      { address: 'Festival Mall Alabang', city: 'Muntinlupa City', lat: 14.4199, lng: 121.0401 },
      { address: 'Alabang Town Center', city: 'Muntinlupa City', lat: 14.4177, lng: 121.0297 },
      { address: 'San Pedro Town Proper', city: 'San Pedro, Laguna', lat: 14.358, lng: 121.0578 },
      { address: 'Paseo de Santa Rosa', city: 'Santa Rosa, Laguna', lat: 14.3119, lng: 121.0793 },
      { address: 'SM City Calamba', city: 'Calamba, Laguna', lat: 14.2116, lng: 121.164 },
    ],
  },
  {
    code: 'CVT',
    label: 'Cavite Growth Corridor',
    hub: 'makati',
    points: [
      { address: 'SM City Bacoor', city: 'Bacoor, Cavite', lat: 14.4587, lng: 120.9572 },
      { address: 'Robinsons Place Imus', city: 'Imus, Cavite', lat: 14.4297, lng: 120.9369 },
      { address: 'SM City Dasmarinas', city: 'Dasmarinas, Cavite', lat: 14.3292, lng: 120.9381 },
      { address: 'General Trias Public Market', city: 'General Trias, Cavite', lat: 14.3869, lng: 120.8816 },
      { address: 'Kawit Town Proper', city: 'Kawit, Cavite', lat: 14.4444, lng: 120.9047 },
      { address: 'Trece Martires City Hall', city: 'Trece Martires, Cavite', lat: 14.281, lng: 120.8685 },
      { address: 'Silang Junction', city: 'Silang, Cavite', lat: 14.2304, lng: 120.9758 },
      { address: 'Carmona Exit', city: 'Carmona, Cavite', lat: 14.3131, lng: 121.0574 },
    ],
  },
];

// ─── Coordinate / address helpers ────────────────────────────────────────────

function randOffset(maxDegrees: number): number {
  return Number(((Math.random() * 2 - 1) * maxDegrees).toFixed(6));
}

const STREET_NAMES = [
  'Rizal St', 'Mabini St', 'Bonifacio Ave', 'Del Pilar St', 'Luna St',
  'Burgos St', 'Jacinto St', 'Quezon Ave', 'Evangelista St', 'Aguinaldo Hwy',
  'MacArthur Hwy', 'Commonwealth Ave', 'P. Tuazon Blvd', 'Shaw Blvd',
  'Marcos Hwy', 'Katipunan Ave', 'Zapote Rd', 'Osmena Hwy', 'Ortigas Ave',
  'Magsaysay Blvd', 'España Blvd', 'Taft Ave', 'Roxas Blvd', 'Aurora Blvd',
  'E. Rodriguez Sr. Ave', 'Visayas Ave', 'Mindanao Ave', 'Sucat Rd',
  'Gen. Santos Ave', 'Alabang-Zapote Rd',
];

function randAddress(area: SeedArea): { address: string; lat: number; lng: number } {
  const houseNum = Math.floor(Math.random() * 280) + 1;
  const street = STREET_NAMES[Math.floor(Math.random() * STREET_NAMES.length)];
  const point = area.points[Math.floor(Math.random() * area.points.length)];
  return {
    address: `${houseNum} ${street}, near ${point.address}, ${point.city}`,
    lat: Number((point.lat + randOffset(0.00055)).toFixed(6)),
    lng: Number((point.lng + randOffset(0.00055)).toFixed(6)),
  };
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
    const { data, error } = await client.auth.admin.listUsers({ page, perPage: 1000 });
    if (error || !data) return null;
    const match = data.users.find(
      (u) => u.email?.toLowerCase() === email.toLowerCase(),
    );
    if (match) return match.id;
    if (data.users.length < 1000) return null;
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

// ── Purge all sandbox member accounts ────────────────────────────────────────
// Deletes every profile whose email starts with 'sbx.' plus all dependent data
// (orders, stops, addresses, auth users). Called at the start of every session
// so stale accounts from failed/interrupted previous sessions never accumulate,
// and also exposed as `sandbox:purge` for manual DB cleanup.

async function purgeSandboxMembers(client: SupabaseClient): Promise<void> {
  // ── Collect sandbox member IDs via two sources ──────────────────────────────
  // Source 1: profile rows (normal case — session was never ended)
  const { data: staleProfiles, error: profileErr } = await client
    .from('profiles')
    .select('id,email')
    .ilike('email', 'sbx.%@renierexpress.local')
    .returns<Array<{ id: string; email: string }>>();

  if (profileErr) console.warn(`[purge] profiles query error: ${profileErr.message}`);

  // Source 2: auth users — in Supabase, profile.id === auth user id.
  // If profile rows were already deleted but orders still reference the old UUIDs
  // via sender_id, we need the auth UUIDs to find those orphaned orders.
  const { data: authData, error: authErr } = await client.auth.admin.listUsers({ perPage: 1000 });
  if (authErr) console.warn(`[purge] auth list error: ${authErr.message}`);

  const sbxAuthUsers = (authErr || !authData ? [] : authData.users).filter(
    (u) => u.email?.match(/^sbx\..+@renierexpress\.local$/i),
  );

  // Merge profile IDs and auth user IDs into one set
  const allSandboxIds = new Set<string>([
    ...(staleProfiles ?? []).map((p) => p.id),
    ...sbxAuthUsers.map((u) => u.id),
  ]);

  if (allSandboxIds.size === 0) {
    console.log('[purge] no stale sandbox member accounts found');
    return;
  }

  const sandboxIdArr = Array.from(allSandboxIds);
  const knownEmails = [
    ...(staleProfiles ?? []).map((p) => p.email),
    ...sbxAuthUsers.map((u) => u.email ?? u.id),
  ];
  console.log(`[purge] found ${allSandboxIds.size} sandbox member ID(s): ${[...new Set(knownEmails)].join(', ')}`);

  // ── Delete orders and their children ────────────────────────────────────────
  const { data: memberOrders, error: ordersErr } = await client
    .from('orders')
    .select('id')
    .in('sender_id', sandboxIdArr)
    .returns<Array<{ id: string }>>();

  if (ordersErr) console.warn(`[purge] orders query error: ${ordersErr.message}`);
  const orderIds = (memberOrders ?? []).map((o) => o.id);
  console.log(`[purge] found ${orderIds.length} order(s) linked to sandbox members`);

  if (orderIds.length > 0) {
    // Collect batch IDs before nulling stops so we can delete empty batches
    const { data: memberStops } = await client
      .from('stops')
      .select('batch_id')
      .in('order_id', orderIds)
      .returns<Array<{ batch_id: string | null }>>();
    const memberBatchIds = new Set<string>();
    for (const s of memberStops ?? []) {
      if (s.batch_id) memberBatchIds.add(s.batch_id);
    }

    // Delete in FK order: children first, then stops, then orders
    const { error: podErr } = await client.from('proof_of_delivery').delete().in('order_id', orderIds);
    if (podErr) console.warn(`[purge] proof_of_delivery delete error: ${podErr.message}`);

    const { error: aiErr } = await client.from('ai_training_data').delete().in('order_id', orderIds);
    if (aiErr) console.warn(`[purge] ai_training_data delete error: ${aiErr.message}`);

    const { error: histErr } = await client.from('order_status_history').delete().in('order_id', orderIds);
    if (histErr) console.warn(`[purge] order_status_history delete error: ${histErr.message}`);

    const { error: stopNullErr } = await client.from('stops').update({ batch_id: null }).in('order_id', orderIds);
    if (stopNullErr) console.warn(`[purge] stops batch_id null error: ${stopNullErr.message}`);

    const { error: stopDelErr } = await client.from('stops').delete().in('order_id', orderIds);
    if (stopDelErr) console.warn(`[purge] stops delete error: ${stopDelErr.message}`);

    const { error: orderDelErr } = await client.from('orders').delete().in('id', orderIds);
    if (orderDelErr) console.warn(`[purge] orders delete error: ${orderDelErr.message}`);

    console.log(`[purge] deleted ${orderIds.length} order(s) and their children`);

    // Delete now-empty batches
    if (memberBatchIds.size > 0) {
      const batchIdArr = Array.from(memberBatchIds);
      const { data: remainingStops } = await client
        .from('stops')
        .select('batch_id')
        .in('batch_id', batchIdArr)
        .returns<Array<{ batch_id: string }>>();
      const batchesWithStops = new Set((remainingStops ?? []).map((s) => s.batch_id));
      const emptyBatchIds = batchIdArr.filter((id) => !batchesWithStops.has(id));
      if (emptyBatchIds.length > 0) {
        const { error: batchErr } = await client.from('batches').delete().in('id', emptyBatchIds);
        if (batchErr) console.warn(`[purge] batches delete error: ${batchErr.message}`);
        else console.log(`[purge] deleted ${emptyBatchIds.length} now-empty batch(es)`);
      }
    }
  }

  // ── Delete profile-level records ─────────────────────────────────────────────
  if ((staleProfiles ?? []).length > 0) {
    const profileIds = (staleProfiles ?? []).map((p) => p.id);
    await client.from('addresses').delete().in('profile_id', profileIds);
    await client.from('notifications').delete().in('recipient_id', profileIds);
    await client.from('device_tokens').delete().in('profile_id', profileIds);

    const { error: profileDelErr } = await client.from('profiles').delete().in('id', profileIds);
    if (profileDelErr) console.warn(`[purge] profiles delete error: ${profileDelErr.message}`);
    else console.log(`[purge] deleted ${profileIds.length} stale profile row(s)`);
  }

  // ── Delete auth users ────────────────────────────────────────────────────────
  let authDeleted = 0;
  for (const u of sbxAuthUsers) {
    const { error } = await client.auth.admin.deleteUser(u.id);
    if (error) console.warn(`[purge] auth delete error for ${u.email}: ${error.message}`);
    else authDeleted++;
  }
  if (authDeleted > 0) console.log(`[purge] deleted ${authDeleted} auth user(s)`);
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

  // ── 0. Purge any stale sandbox members from previous sessions ────────────────
  // Runs BEFORE the snapshot so stale sbx.* accounts are never captured into
  // the snapshot and later re-inserted by the restore step on end.
  await purgeSandboxMembers(client);

  // Record start time BEFORE seeding so all seeded rows have created_at >= startedAt
  const startedAt = new Date().toISOString();

  // ── 1. Snapshot pre-existing state ───────────────────────────────────────────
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

  // ── 2. Create sandbox member accounts ────────────────────────────────────────
  const seededAuthIds: string[] = [];
  const seededProfileIds: string[] = [];

  for (const member of SANDBOX_MEMBERS) {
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

  // ── 3. Write session file and date override ──────────────────────────────────
  writeSession({ startedAt, sandboxDate, seededAuthIds, seededProfileIds });
  writeSandboxDate(sandboxDate);

  console.log('\n─────────────────────────────────────────────────────────────');
  console.log('Sandbox started. No orders seeded yet.');
  console.log(`  Date: ${sandboxDate}`);
  console.log(`  .sandbox-date written → backend treats ${sandboxDate} as today immediately`);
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
  console.log(`  Seed orders:  npm run sandbox:seed`);
  console.log(`  Then generate batches from the admin panel for ${sandboxDate}`);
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
    const { data, error } = await client.auth.admin.listUsers({ page, perPage: 1000 });
    if (error || !data) break;
    for (const u of data.users) {
      if (u.created_at && u.created_at >= startedAt) {
        authUserIdsToDelete.add(u.id);
      }
    }
    if (data.users.length < 1000) break;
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

// ─── Seed day ─────────────────────────────────────────────────────────────────
// Seeds a fresh batch of orders for a given virtual date. Can be run any number
// of times within a session (e.g. once per advance). Does not touch the date
// file — use advance to change the virtual date first, then seed.

async function seedDay(client: SupabaseClient, targetDate: string): Promise<void> {
  const session = readSession();
  if (!session) {
    console.error('\nNo active sandbox session. Run  npm run sandbox:start  first.\n');
    process.exit(1);
  }

  console.log(`\nSeeding orders for ${targetDate}...`);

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

  const yesterday = addDays(targetDate, -1);
  const tomorrow = addDays(targetDate, 1);
  const tag = targetDate.replace(/-/g, '');
  const timeWindows: TimeWindow[] = ['morning', 'afternoon', 'evening'];

  // Per-area order mix that gives ~18 stops on the target date:
  //   carry_over  (4) — pickup=yesterday (pre-seeded batch), delivery=today  → 4 delivery stops
  //   same_day    (5) — pickup=today, delivery=today                          → 10 stops
  //   next_day    (4) — pickup=today, delivery=tomorrow                       → 4 pickup stops
  const scenarioMix = [
    { lifecycle: 'carry_over' as SeedLifecycle, count: 4, pickupDate: yesterday, deliveryDate: targetDate },
    { lifecycle: 'same_day' as SeedLifecycle, count: 5, pickupDate: targetDate, deliveryDate: targetDate },
    { lifecycle: 'next_day_delivery' as SeedLifecycle, count: 4, pickupDate: targetDate, deliveryDate: tomorrow },
  ];

  const orders: SandboxOrder[] = [];
  let seq = 1;
  let slot = 0;

  for (const area of AREAS) {
    for (const scenario of scenarioMix) {
      for (let i = 0; i < scenario.count; i++) {
        const pickupPt = randAddress(area);
        const dropoffPt = randAddress(area);
        const sender = memberProfiles[slot % memberProfiles.length];
        const recipient = RECIPIENTS[(seq + 50) % RECIPIENTS.length];

        orders.push({
          referenceCode: `RE-SANDBOX-SEED-${tag}-${String(seq).padStart(3, '0')}`,
          lifecycle: scenario.lifecycle,
          areaCode: area.code,
          senderProfileId: sender.id,
          senderFullName: sender.full_name,
          senderContact: sender.contact_number,
          recipientName: recipient.name,
          recipientContact: recipient.contact,
          pickupAddress: pickupPt.address,
          pickupLat: pickupPt.lat,
          pickupLng: pickupPt.lng,
          dropoffAddress: dropoffPt.address,
          dropoffLat: dropoffPt.lat,
          dropoffLng: dropoffPt.lng,
          pickupDate: scenario.pickupDate,
          deliveryDate: scenario.deliveryDate,
          timeWindow: timeWindows[slot % timeWindows.length],
          itemDescription: ITEM_DESCRIPTIONS[Math.floor(Math.random() * ITEM_DESCRIPTIONS.length)],
          assignedHub: area.hub,
        });
        seq++;
        slot++;
        void i;
      }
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
  if (orderErr) throw new Error(`insert seed orders: ${orderErr.message}`);

  const ordersByRef = new Map<string, OrderRow>();
  for (const row of insertedOrders ?? []) ordersByRef.set(row.reference_code, row);
  console.log(`[orders] inserted ${ordersByRef.size} orders for ${targetDate}`);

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
  if (stopErr) throw new Error(`insert seed stops: ${stopErr.message}`);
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
  if (histErr) throw new Error(`insert seed history: ${histErr.message}`);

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
    if (batchErr || !batch) throw new Error(`create seed carry-over batch: ${batchErr?.message}`);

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

  const currentDayStops = orders.reduce(
    (n, o) => n + (o.pickupDate === targetDate ? 1 : 0) + (o.deliveryDate === targetDate ? 1 : 0),
    0,
  );

  console.log('\n─────────────────────────────────────────────────────────────');
  console.log(`Orders seeded for ${targetDate}.`);
  console.log(`  Stop pool for today: ${currentDayStops} stops (~${Math.round(currentDayStops / 6)}/rider)`);
  console.log('');
  console.log('Next steps:');
  console.log(`  1. Generate batches for ${targetDate} from the admin panel`);
  console.log(`     POST /admin/batches/generate  { "date": "${targetDate}" }`);
  console.log('  2. Log in as a rider — they will see their new batches for today');
  console.log('─────────────────────────────────────────────────────────────\n');
}

// ─── Advance ──────────────────────────────────────────────────────────────────
// Only updates the virtual date file. Does NOT seed any orders.
// Run sandbox:seed separately if you need orders for the new date.

async function advance(client: SupabaseClient, newDate: string): Promise<void> {
  void client; // date-only change — no DB writes needed
  const session = readSession();
  if (!session) {
    console.error('\nNo active sandbox session. Run  npm run sandbox:start  first.\n');
    process.exit(1);
  }

  const currentVirtual = readSandboxDate() ?? session.sandboxDate;
  console.log(`\nAdvancing sandbox date: ${currentVirtual} → ${newDate}`);

  writeSandboxDate(newDate);
  session.sandboxDate = newDate;
  writeSession(session);

  console.log(`\n✓ Sandbox date set to ${newDate}.`);
  console.log(`  The backend treats ${newDate} as today immediately (no restart needed).`);
  console.log(`  To seed orders for ${newDate}:  npm run sandbox:seed`);
  console.log(`  Then generate batches from the admin panel.\n`);
}

// ─── Force end ───────────────────────────────────────────────────────────────
// Cleans up sandbox data WITHOUT a session file. Uses three complementary sweeps:
//   1. Reference-code pattern (RE-SANDBOX-%) — catches current seeded orders
//   2. sbx.* member profile sweep — catches orders seeded by sandbox members
//   3. Orphan pass — deletes any child records whose parent order no longer
//      exists, and any batches that now have zero stops. This catches records
//      left behind by older script versions or partially failed cleanups.

async function forceEnd(client: SupabaseClient): Promise<void> {
  console.log('\nForce-ending sandbox (no session file required)...\n');

  // ── Sweep A: Find all sandbox orders by reference code ──────────────────────
  const { data: sandboxOrders } = await client
    .from('orders')
    .select('id')
    .ilike('reference_code', 'RE-SANDBOX-%')
    .returns<Array<{ id: string }>>();

  const refCodeOrderIds = (sandboxOrders ?? []).map((o) => o.id);
  console.log(`[force-end] sweep A: found ${refCodeOrderIds.length} RE-SANDBOX-* order(s)`);

  if (refCodeOrderIds.length > 0) {
    // Collect batch IDs before nulling stops
    const { data: sandboxStops } = await client
      .from('stops')
      .select('batch_id')
      .in('order_id', refCodeOrderIds)
      .returns<Array<{ batch_id: string | null }>>();

    const sweepABatchIds = new Set<string>();
    for (const s of sandboxStops ?? []) {
      if (s.batch_id) sweepABatchIds.add(s.batch_id);
    }

    await client.from('stops').update({ batch_id: null }).in('order_id', refCodeOrderIds);
    await client.from('proof_of_delivery').delete().in('order_id', refCodeOrderIds);
    await client.from('ai_training_data').delete().in('order_id', refCodeOrderIds);
    await client.from('order_status_history').delete().in('order_id', refCodeOrderIds);
    await client.from('stops').delete().in('order_id', refCodeOrderIds);
    await client.from('orders').delete().in('id', refCodeOrderIds);
    console.log(`[force-end] sweep A: deleted ${refCodeOrderIds.length} order(s) and their children`);

    if (sweepABatchIds.size > 0) {
      const batchIdArr = Array.from(sweepABatchIds);
      const { data: remaining } = await client
        .from('stops')
        .select('batch_id')
        .in('batch_id', batchIdArr)
        .returns<Array<{ batch_id: string }>>();
      const stillUsed = new Set((remaining ?? []).map((s) => s.batch_id));
      const emptyBatchIds = batchIdArr.filter((id) => !stillUsed.has(id));
      if (emptyBatchIds.length > 0) {
        await client.from('batches').delete().in('id', emptyBatchIds);
        console.log(`[force-end] sweep A: deleted ${emptyBatchIds.length} now-empty batch(es)`);
      }
    }
  }

  // ── Sweep B: Purge sbx.* member accounts (catches member-owned orders) ──────
  // purgeSandboxMembers already handles batch cleanup for member-linked stops.
  await purgeSandboxMembers(client);

  // ── Sweep C: Orphan pass ─────────────────────────────────────────────────────
  // Delete any child records whose parent order row no longer exists. This
  // catches leftovers from old script versions, manual partial deletions, or
  // any scenario where the order was deleted but children weren't.

  // Fetch all current order IDs as the ground-truth set
  const { data: allOrders } = await client
    .from('orders')
    .select('id')
    .returns<Array<{ id: string }>>();
  const liveOrderIds = new Set((allOrders ?? []).map((o) => o.id));

  // Helper: find orphaned rows in a child table
  async function deleteOrphans(
    table: string,
    fk: string,
  ): Promise<number> {
    // eslint-disable-next-line @typescript-eslint/no-explicit-any
    const { data: rows } = await (client.from(table) as any).select(fk) as { data: Array<Record<string, string>> | null };
    const orphanIds = (rows ?? [])
      .filter((r) => !liveOrderIds.has(r[fk]))
      .map((r) => r[fk]);
    if (orphanIds.length === 0) return 0;
    // eslint-disable-next-line @typescript-eslint/no-explicit-any
    await (client.from(table) as any).delete().in(fk, orphanIds);
    return orphanIds.length;
  }

  let orphanCount = 0;
  orphanCount += await deleteOrphans('proof_of_delivery', 'order_id');
  orphanCount += await deleteOrphans('ai_training_data', 'order_id');
  orphanCount += await deleteOrphans('order_status_history', 'order_id');

  // For stops: null batch_id first, then delete orphaned stops
  const { data: allStops } = await client
    .from('stops')
    .select('id,order_id,batch_id')
    .returns<Array<{ id: string; order_id: string; batch_id: string | null }>>();

  const orphanedStops = (allStops ?? []).filter((s) => !liveOrderIds.has(s.order_id));
  if (orphanedStops.length > 0) {
    const orphanedStopIds = orphanedStops.map((s) => s.id);
    // Collect batch IDs those stops belong to
    const orphanedStopBatchIds = new Set<string>();
    for (const s of orphanedStops) {
      if (s.batch_id) orphanedStopBatchIds.add(s.batch_id);
    }
    await client.from('stops').update({ batch_id: null }).in('id', orphanedStopIds);
    await client.from('stops').delete().in('id', orphanedStopIds);
    orphanCount += orphanedStops.length;

    // Delete batches that are now empty
    if (orphanedStopBatchIds.size > 0) {
      const batchIdArr = Array.from(orphanedStopBatchIds);
      const { data: remaining } = await client
        .from('stops')
        .select('batch_id')
        .in('batch_id', batchIdArr)
        .returns<Array<{ batch_id: string }>>();
      const stillUsed = new Set((remaining ?? []).map((s) => s.batch_id));
      const emptyBatchIds = batchIdArr.filter((id) => !stillUsed.has(id));
      if (emptyBatchIds.length > 0) {
        await client.from('batches').delete().in('id', emptyBatchIds);
        console.log(`[force-end] sweep C: deleted ${emptyBatchIds.length} empty batch(es)`);
      }
    }
  }

  if (orphanCount > 0) {
    console.log(`[force-end] sweep C: deleted ${orphanCount} orphaned child record(s)`);
  } else {
    console.log('[force-end] sweep C: no orphaned records found');
  }

  // ── Step D: Reset pre-existing orders stuck at 'batched' with no batch ───────
  const { data: stuckOrders } = await client
    .from('orders')
    .select('id')
    .eq('current_status', 'batched')
    .returns<Array<{ id: string }>>();

  if ((stuckOrders ?? []).length > 0) {
    const stuckIds = (stuckOrders ?? []).map((o) => o.id);
    const { data: stillBatchedStops } = await client
      .from('stops')
      .select('order_id')
      .in('order_id', stuckIds)
      .not('batch_id', 'is', null)
      .returns<Array<{ order_id: string }>>();

    const ordersWithBatch = new Set((stillBatchedStops ?? []).map((s) => s.order_id));
    const trulyOrphaned = stuckIds.filter((id) => !ordersWithBatch.has(id));

    if (trulyOrphaned.length > 0) {
      await client.from('orders').update({ current_status: 'confirmed' }).in('id', trulyOrphaned);
      console.log(`[force-end] reset ${trulyOrphaned.length} orphaned pre-existing order(s) → confirmed`);
    }
  }

  // ── Restore snapshot if one exists ───────────────────────────────────────────
  const snapshot = readSnapshot();
  if (snapshot) {
    if (snapshot.profiles.length > 0) {
      const CHUNK = 100;
      for (let i = 0; i < snapshot.profiles.length; i += CHUNK) {
        await client
          .from('profiles')
          .upsert(snapshot.profiles.slice(i, i + CHUNK), { onConflict: 'id' });
      }
      console.log(`[force-end] restored ${snapshot.profiles.length} profile(s) from snapshot`);
    }
    if (snapshot.riderProfiles.length > 0) {
      await client
        .from('rider_profiles')
        .upsert(snapshot.riderProfiles, { onConflict: 'id' });
      console.log(`[force-end] restored ${snapshot.riderProfiles.length} rider profile(s) from snapshot`);
    }
  } else {
    console.log('[force-end] no snapshot file found — skipping profile restore');
  }

  // ── Clean up local state files ────────────────────────────────────────────────
  clearSession();
  clearSandboxDate();
  clearSnapshot();

  console.log('\n✓ Force-end complete.\n');
}

// ─── Main ─────────────────────────────────────────────────────────────────────

type Command = 'start' | 'advance' | 'seed' | 'end' | 'purge' | 'force-end';

function parseArgs(): { command: Command; targetDate: string | null; days: number | null } {
  const args = process.argv.slice(2);
  const command = args[0] as Command | undefined;

  if (
    command !== 'start' &&
    command !== 'advance' &&
    command !== 'seed' &&
    command !== 'end' &&
    command !== 'purge' &&
    command !== 'force-end'
  ) {
    console.error('\nUsage:');
    console.error('  npm run sandbox:start                          # seeds for today');
    console.error('  npm run sandbox:start -- --date 2026-05-08     # seeds for a specific date');
    console.error('  npm run sandbox:advance -- --days 3            # jump virtual date forward N days');
    console.error('  npm run sandbox:advance -- --date 2026-05-11   # jump to a specific date');
    console.error('  npm run sandbox:seed                           # seed orders for current virtual date');
    console.error('  npm run sandbox:seed -- --date 2026-05-11      # seed orders for a specific date');
    console.error('  npm run sandbox:purge                          # delete all stale sbx.* accounts (no session needed)');
    console.error('  npm run sandbox:end                            # cleans up the active session');
    console.error('  npm run sandbox:force-end                      # force cleanup without a session file (emergency use)\n');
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
  } else if (command === 'seed') {
    const session = readSession();
    if (!session) {
      console.error('\nNo active sandbox session. Run  npm run sandbox:start  first.\n');
      process.exit(1);
    }
    const seedDate = targetDate ?? readSandboxDate() ?? session.sandboxDate;
    await seedDay(client, seedDate);
  } else if (command === 'purge') {
    console.log('\nPurging all stale sandbox member accounts...');
    await purgeSandboxMembers(client);
    console.log('\nDone.\n');
  } else if (command === 'force-end') {
    await forceEnd(client);
  } else {
    await end(client);
  }
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
