/**
 * Seeds a target environment with realistic operational data, through the
 * public API, exactly as a real member, admin and rider would.
 *
 *   npm run seed                 seed, print a manifest path
 *   npm run seed -- --stage batched       stop after batch generation
 *   npm run seed -- --teardown <manifest> cancel everything that run created
 *
 * Two decisions worth knowing about:
 *
 * 1. Rows are seeded UNTAGGED. The `X-Test-Run-Id` mechanism hides rows from
 *    ordinary queries and batch generation skips them entirely, so anything
 *    tagged can never be batched, routed, or counted on the dashboard - which
 *    is most of what there is to test.
 *
 * 2. Because the rows are real, teardown is by id from the manifest, never a
 *    blanket reset. `POST /admin/test/reset` without a run id truncates orders
 *    AND profiles; on a shared staging environment that is somebody's whole
 *    afternoon. This file never calls it.
 */

import { writeFileSync, readFileSync, mkdirSync } from 'node:fs';
import { resolve, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { ApiClient } from '../core/http.ts';
import { BOOKING_FIXTURES, PICKUP } from './fixtures.ts';

const HERE = dirname(fileURLToPath(import.meta.url));
const QA_ROOT = resolve(HERE, '../..');

export type Stage = 'booked' | 'confirmed' | 'batched' | 'assigned' | 'out_for_delivery';

const STAGE_ORDER: Stage[] = ['booked', 'confirmed', 'batched', 'assigned', 'out_for_delivery'];

export interface SeedManifest {
  runId: string;
  baseUrl: string;
  seededAt: string;
  stage: Stage;
  deliveryDate: string;
  member2: { id: string; email: string; password: string } | null;
  orderIds: string[];
  batchIds: string[];
  /** Orders driven all the way to out_for_delivery, for GPS and ETA cases. */
  liveOrderIds: string[];
  notes: string[];
}

interface SeedOptions {
  api: ApiClient;
  accounts: {
    admin: { email: string; password: string };
    member: { email: string; password: string };
    rider: { email: string; password: string };
  };
  runId: string;
  baseUrl: string;
  stage: Stage;
  /** Book this many days ahead instead of the earliest bookable date. */
  daysAhead?: number;
  log: (message: string) => void;
}

/** The API wraps lists as either a bare array or { items, total, ... }. */
function asList(body: unknown): Array<Record<string, unknown>> {
  if (Array.isArray(body)) return body as Array<Record<string, unknown>>;
  if (body && typeof body === 'object' && Array.isArray((body as { items?: unknown }).items)) {
    return (body as { items: Array<Record<string, unknown>> }).items;
  }
  return [];
}

function addDays(dateKey: string, days: number): string {
  const [y, m, d] = dateKey.split('-').map(Number);
  const date = new Date(Date.UTC(y ?? 1970, (m ?? 1) - 1, d ?? 1));
  date.setUTCDate(date.getUTCDate() + days);
  return date.toISOString().slice(0, 10);
}

/** Today in Philippine time (UTC+8, no DST). */
function philippineToday(): string {
  return new Date(Date.now() + 8 * 60 * 60 * 1000).toISOString().slice(0, 10);
}

function philippineMinutesOfDay(): number {
  const now = new Date(Date.now() + 8 * 60 * 60 * 1000);
  return now.getUTCHours() * 60 + now.getUTCMinutes();
}

/**
 * Earliest date a booking may be made for, mirroring the server's cutoff rule:
 * before the daily cutoff the earliest pickup is tomorrow, after it the day
 * after. Read from live settings rather than assumed, so a changed business
 * rule shows up as a seeding failure instead of a mysterious 400.
 */
function earliestBookableDate(cutoffTime: string): string {
  const [hours, minutes] = cutoffTime.split(':').map(Number);
  const cutoff = (hours ?? 20) * 60 + (minutes ?? 0);
  return addDays(philippineToday(), philippineMinutesOfDay() >= cutoff ? 2 : 1);
}

export async function seed(options: SeedOptions): Promise<SeedManifest> {
  const { api, accounts, log } = options;
  const notes: string[] = [];

  const adminToken = await api.tokenFor('admin', accounts.admin);
  const memberToken = await api.tokenFor('member', accounts.member);

  // --- when can we book for? ------------------------------------------------
  const settings = await api.request('GET', '/settings', { token: adminToken });
  const cutoffTime = (settings.body as { cutoffTime?: string } | null)?.cutoffTime ?? '20:00';
  const earliest = earliestBookableDate(cutoffTime);
  // A later date is sometimes the only way to get a clean day: stops belonging
  // to cancelled orders stay scheduled on their original date and are still
  // picked up by batch generation (see the note in the QA findings), so a day
  // that has already been seeded and torn down is no longer a blank slate.
  const deliveryDate = options.daysAhead ? addDays(philippineToday(), options.daysAhead) : earliest;
  log(
    `cutoff ${cutoffTime} → earliest ${earliest}` +
      (deliveryDate !== earliest ? `, booking for ${deliveryDate}` : `, booking for ${deliveryDate}`),
  );

  // --- a second member, so ownership isolation is testable -----------------
  const member2 = await ensureSecondMember(options, adminToken, notes);
  const member2Token = member2
    ? await loginFresh(api, options.baseUrl, member2.email, member2.password)
    : null;

  // --- bookings -------------------------------------------------------------
  const orderIds: string[] = [];
  for (const fixture of BOOKING_FIXTURES) {
    const token = fixture.owner === 'member2' ? (member2Token ?? memberToken) : memberToken;
    if (fixture.owner === 'member2' && !member2Token) {
      notes.push(`${fixture.dropoffAddress}: booked by the primary member (no second account)`);
    }

    const response = await api.request('POST', '/bookings', {
      token,
      body: {
        ...PICKUP,
        dropoffAddress: fixture.dropoffAddress,
        dropoffLat: fixture.dropoffLat,
        dropoffLng: fixture.dropoffLng,
        recipientName: fixture.recipientName,
        recipientContact: fixture.recipientContact,
        itemDescription: fixture.itemDescription,
        timeWindowPreference: fixture.timeWindowPreference,
        preferredPickupDate: `${deliveryDate}T08:00:00.000Z`,
        preferredDeliveryDate: `${deliveryDate}T17:00:00.000Z`,
        ...(fixture.paymentOnDelivery
          ? { paymentOnDelivery: true, codAmount: fixture.codAmount }
          : {}),
      },
    });

    if (!response.ok) {
      notes.push(`booking failed for ${fixture.dropoffAddress}: ${response.status} ${response.text.slice(0, 160)}`);
      continue;
    }
    const id = (response.body as { id?: string } | null)?.id;
    if (id) orderIds.push(id);
  }
  log(`created ${orderIds.length}/${BOOKING_FIXTURES.length} bookings`);

  const manifest: SeedManifest = {
    runId: options.runId,
    baseUrl: options.baseUrl,
    seededAt: new Date().toISOString(),
    stage: 'booked',
    deliveryDate,
    member2,
    orderIds,
    batchIds: [],
    liveOrderIds: [],
    notes,
  };

  if (!reaches(options.stage, 'confirmed') || orderIds.length === 0) return manifest;

  // --- confirm --------------------------------------------------------------
  // A booking is created already `confirmed` - `order_placed` exists in the
  // transition table but nothing on the member path ever produces it. So this
  // step checks before it acts, rather than firing a transition that the
  // server is right to reject.
  let confirmed = 0;
  let alreadyConfirmed = 0;
  for (const orderId of orderIds) {
    const current = await api.request('GET', `/bookings/${orderId}`, { token: adminToken });
    const status = (current.body as { currentStatus?: string } | null)?.currentStatus;

    if (status !== 'order_placed') {
      alreadyConfirmed += 1;
      continue;
    }
    const response = await api.request('PATCH', `/orders/${orderId}/status`, {
      token: adminToken,
      body: { toStatus: 'confirmed' },
    });
    if (response.ok) confirmed += 1;
    else notes.push(`confirm failed for ${orderId}: ${response.status} ${response.text.slice(0, 200)}`);
  }
  manifest.stage = 'confirmed';
  log(
    `confirmed ${confirmed} orders` +
      (alreadyConfirmed ? `, ${alreadyConfirmed} were already confirmed on creation` : ''),
  );

  if (!reaches(options.stage, 'batched')) return manifest;

  // --- batch ----------------------------------------------------------------
  const generated = await api.request('POST', '/admin/batches/generate', {
    token: adminToken,
    body: { date: deliveryDate },
  });
  if (!generated.ok) {
    notes.push(`batch generation failed: ${generated.status} ${generated.text.slice(0, 200)}`);
    return manifest;
  }

  const listed = await api.request('GET', `/admin/batches?date=${deliveryDate}`, { token: adminToken });
  const batches = asList(listed.body);
  manifest.batchIds = batches.map((batch) => String(batch.id));
  manifest.stage = 'batched';
  log(`generated ${manifest.batchIds.length} batches for ${deliveryDate}`);

  if (!reaches(options.stage, 'assigned') || batches.length === 0) return manifest;

  // --- assign a rider -------------------------------------------------------
  const riders = asList(
    (await api.request('GET', '/admin/riders', { token: adminToken })).body,
  );
  const rider = riders.find(
    (item) => String(item.email).toLowerCase() === accounts.rider.email.toLowerCase(),
  ) ?? riders[0];

  if (!rider) {
    notes.push('no rider account found; batches left unassigned');
    return manifest;
  }

  let assigned = 0;
  for (const batch of batches) {
    const response = await api.request('PATCH', `/admin/batches/${batch.id}`, {
      token: adminToken,
      body: { assignedRiderId: rider.id, isConfirmed: true },
    });
    if (response.ok) {
      assigned += 1;
      // Optimizing here means objectives 4 and 6 have a real route to read.
      await api.request('POST', `/admin/routes/optimize/${batch.id}`, { token: adminToken, body: {} });
    } else {
      notes.push(`assign failed for batch ${batch.id}: ${response.status} ${response.text.slice(0, 120)}`);
    }
  }
  manifest.stage = 'assigned';
  log(`assigned and optimized ${assigned}/${batches.length} batches`);

  if (!reaches(options.stage, 'out_for_delivery')) return manifest;

  // --- drive one order to out_for_delivery ---------------------------------
  const riderToken = await api.tokenFor('rider', accounts.rider);
  const target = orderIds[0];
  if (!target) return manifest;

  // `assigned -> out_for_delivery` is a legal edge, and it is the one to use
  // here. The full rider leg (out_for_pickup -> picked_up -> ...) requires a
  // proof-of-pickup submission against a stop id, and the rider's route
  // endpoint only serves TODAY - while the cutoff rule forces this seed onto
  // tomorrow. Driving the pickup leg is the app layer's job, on a device,
  // where the camera and the stop screen exist.
  const response = await api.request('PATCH', `/orders/${target}/status`, {
    token: riderToken,
    body: { toStatus: 'out_for_delivery' },
  });

  if (response.ok) {
    manifest.liveOrderIds.push(target);
    manifest.stage = 'out_for_delivery';
    log(`order ${target} is out for delivery`);
  } else {
    notes.push(
      `could not move ${target} to out_for_delivery: ${response.status} ${response.text.slice(0, 200)}`,
    );
  }

  return manifest;
}

function reaches(requested: Stage, needed: Stage): boolean {
  return STAGE_ORDER.indexOf(requested) >= STAGE_ORDER.indexOf(needed);
}

/**
 * Registering a fresh account needs its own client: the shared one caches a
 * token per role, and the second member is not a role.
 */
async function loginFresh(
  api: ApiClient,
  baseUrl: string,
  email: string,
  password: string,
): Promise<string | null> {
  const response = await api.request('POST', '/auth/login', { body: { email, password } });
  if (!response.ok) return null;
  const body = response.body as { accessToken?: string } | null;
  return body?.accessToken ?? null;
}

async function ensureSecondMember(
  options: SeedOptions,
  adminToken: string,
  notes: string[],
): Promise<SeedManifest['member2']> {
  const { api, runId, log } = options;
  const email = `qa.member2.${runId}@renierexpress.local`;
  const password = 'QaSeed!2026pass';

  // Registration is gated by objective 7's dual pathway: a DCPH collector ID
  // for admin review, or an admin-generated invite code. The invite code is
  // the one a script can drive, and it approves immediately.
  const invite = await api.request('POST', '/admin/invite-codes', {
    token: adminToken,
    body: {},
  });
  if (!invite.ok) {
    notes.push(`could not mint an invite code: ${invite.status} ${invite.text.slice(0, 200)}`);
    return null;
  }
  const inviteCode = readInviteCode(invite.body);
  if (!inviteCode) {
    notes.push(`invite code response had no code: ${invite.text.slice(0, 200)}`);
    return null;
  }

  const registered = await api.request('POST', '/auth/register', {
    body: {
      email,
      password,
      fullName: 'Quality Assurance Second Member',
      contactNumber: '09171000200',
      inviteCode,
    },
  });

  if (!registered.ok) {
    notes.push(`second member registration failed: ${registered.status} ${registered.text.slice(0, 200)}`);
    return null;
  }

  const members = asList((await api.request('GET', '/admin/members', { token: adminToken })).body);
  const created = members.find((item) => String(item.email).toLowerCase() === email);
  if (!created) {
    notes.push(`second member ${email} was registered but does not appear in /admin/members`);
    return null;
  }

  // An invite code approves on the spot, but say so from the record rather
  // than assuming it - a silently pending member books nothing.
  const status = String(created.registrationStatus ?? '');
  if (status !== 'approved') {
    const verified = await api.request('POST', `/admin/members/${created.id}/verify`, {
      token: adminToken,
      body: {},
    });
    if (!verified.ok) {
      notes.push(`${email} is ${status} and could not be approved: ${verified.status}`);
      return null;
    }
  }

  log(`second member ready: ${email} (${status || 'unknown'})`);
  return { id: String(created.id), email, password };
}

/**
 * Removes what a seed run created, by id.
 *
 * Cancelling is as far as the API goes - there is no order delete - so the
 * rows remain in a terminal `cancelled` state. That is stated plainly here
 * rather than described as a clean teardown, because it is not one.
 */
export async function teardown(
  api: ApiClient,
  manifest: SeedManifest,
  accounts: SeedOptions['accounts'],
  log: (message: string) => void,
): Promise<void> {
  const adminToken = await api.tokenFor('admin', accounts.admin);

  let removedBatches = 0;
  let lockedBatches = 0;
  for (const batchId of manifest.batchIds) {
    let response = await api.request('DELETE', `/admin/batches/${batchId}`, { token: adminToken });

    // A confirmed batch refuses deletion, so unconfirm it first. This only
    // works while no rider has started the batch; one that is already underway
    // stays put, and the run says so below rather than pretending otherwise.
    if (!response.ok) {
      const unconfirmed = await api.request('POST', `/admin/batches/${batchId}/unconfirm`, {
        token: adminToken,
      });
      if (unconfirmed.ok) {
        response = await api.request('DELETE', `/admin/batches/${batchId}`, { token: adminToken });
      }
    }

    if (response.ok) removedBatches += 1;
    else lockedBatches += 1;
  }
  log(`deleted ${removedBatches}/${manifest.batchIds.length} batches`);
  if (lockedBatches > 0) {
    log(
      `${lockedBatches} could not be removed: a batch a rider has already started ` +
        `cannot be unconfirmed or deleted. Cancelling the orders empties them, but ` +
        `the empty batch rows stay on ${manifest.deliveryDate}.`,
    );
  }

  let cancelled = 0;
  let terminal = 0;
  for (const orderId of manifest.orderIds) {
    const response = await api.request('PATCH', `/bookings/${orderId}/cancel`, {
      token: adminToken,
      body: { reason: `QA seed teardown ${manifest.runId}` },
    });
    if (response.ok) cancelled += 1;
    else terminal += 1;
  }
  log(`cancelled ${cancelled}/${manifest.orderIds.length} orders`);
  if (terminal > 0) {
    log(
      `${terminal} could not be cancelled - an order past out_for_delivery has no ` +
        `cancel transition. Those rows stay; suspend or ignore the seeded member instead.`,
    );
  }
  if (manifest.member2) {
    const suspended = await api.request('POST', `/admin/members/${manifest.member2.id}/suspend`, {
      token: adminToken,
      body: { rejectionReason: `QA seed teardown ${manifest.runId}` },
    });
    log(
      suspended.ok
        ? `suspended seeded member ${manifest.member2.email}`
        : `could not suspend ${manifest.member2.email} (${suspended.status}) - remove it by hand`,
    );
  }
}

export function writeManifest(manifest: SeedManifest): string {
  const path = resolve(QA_ROOT, 'results', `${manifest.runId}-seed.json`);
  mkdirSync(dirname(path), { recursive: true });
  writeFileSync(path, JSON.stringify(manifest, null, 2));
  return path;
}

export function readManifest(path: string): SeedManifest {
  return JSON.parse(readFileSync(resolve(path), 'utf8')) as SeedManifest;
}

/** Invite creation returns the code under one of a few key names. */
function readInviteCode(body: unknown): string | undefined {
  if (typeof body === 'string') return body;
  if (!body || typeof body !== 'object') return undefined;
  const record = body as Record<string, unknown>;
  for (const key of ['code', 'token', 'inviteCode']) {
    const value = record[key];
    if (typeof value === 'string' && value.length > 0) return value;
  }
  return undefined;
}

/**
 * Seeds a delivery that is out for delivery TODAY.
 *
 * Objective 6 needs this and the ordinary seed cannot provide it. GPS recording
 * is gated on `hasActiveOutForDelivery`, which looks only at batches dated
 * today - so an order driven to out_for_delivery on a future-dated batch is
 * visible to the recipient but the rider still cannot record a position.
 *
 * The daily cutoff blocks members from booking for today, but an admin-created
 * booking bypasses it, which is the only route to a same-day batch.
 */
export async function seedSameDayDelivery(options: SeedOptions): Promise<{
  orderId: string | null;
  batchIds: string[];
  notes: string[];
}> {
  const { api, accounts, log } = options;
  const notes: string[] = [];
  const adminToken = await api.tokenFor('admin', accounts.admin);
  const today = philippineToday();

  const created = await api.request('POST', '/admin/bookings', {
    token: adminToken,
    body: {
      ...PICKUP,
      dropoffAddress: 'Capitol View Park, Malolos, Bulacan',
      dropoffLat: 14.8433,
      dropoffLng: 120.8114,
      recipientName: 'Same Day Recipient',
      recipientContact: '09171000501',
      itemDescription: 'Same-day parcel for live GPS tracking verification',
      timeWindowPreference: 'afternoon',
      preferredPickupDate: `${today}T08:00:00.000Z`,
      preferredDeliveryDate: `${today}T17:00:00.000Z`,
      senderName: 'Demo Member',
      senderContact: '09171234567',
    },
  });
  if (!created.ok) {
    notes.push(`same-day booking refused: ${created.status} ${created.text.slice(0, 200)}`);
    return { orderId: null, batchIds: [], notes };
  }
  const orderId = String((created.body as { id?: string }).id);

  const generated = await api.request('POST', '/admin/batches/generate', {
    token: adminToken,
    body: { date: today },
  });
  if (!generated.ok) {
    notes.push(`same-day batch generation failed: ${generated.status}`);
    return { orderId, batchIds: [], notes };
  }

  const batches = asList(
    (await api.request('GET', `/admin/batches?date=${today}`, { token: adminToken })).body,
  );
  const riders = asList((await api.request('GET', '/admin/riders', { token: adminToken })).body);
  const rider =
    riders.find((item) => String(item.email).toLowerCase() === accounts.rider.email.toLowerCase()) ??
    riders[0];
  if (!rider) {
    notes.push('no rider to assign the same-day batch to');
    return { orderId, batchIds: batches.map((b) => String(b.id)), notes };
  }

  for (const batch of batches) {
    await api.request('PATCH', `/admin/batches/${batch.id}`, {
      token: adminToken,
      body: { assignedRiderId: rider.id, isConfirmed: true },
    });
  }

  const moved = await api.request('PATCH', `/orders/${orderId}/status`, {
    token: adminToken,
    body: { toStatus: 'out_for_delivery' },
  });
  if (!moved.ok) {
    notes.push(`could not move the same-day order out for delivery: ${moved.status}`);
  } else {
    log(`same-day order ${orderId} is out for delivery on a batch dated ${today}`);
  }

  return { orderId, batchIds: batches.map((b) => String(b.id)), notes };
}
