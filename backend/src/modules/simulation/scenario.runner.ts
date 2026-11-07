import { Injectable, Logger } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { randomUUID } from 'crypto';
import * as bcrypt from 'bcryptjs';
import { ClockService } from '../../common/clock/clock.service';
import { runWithRequestContext } from '../../common/request-context';
import {
  addDaysToDateKey,
  philippineDateKey,
} from '../../common/utils/philippine-time';
import { resolvePersistenceMode } from '../../common/utils/persistence-mode';
import { PgService } from '../../postgres/pg.service';
import { AddressRepository } from '../../repositories/address.repository';
import { BatchRepository } from '../../repositories/batch.repository';
import { OrderRepository } from '../../repositories/order.repository';
import { ProfileRepository } from '../../repositories/profile.repository';
import { RiderProfileRepository } from '../../repositories/rider-profile.repository';
import { StopRepository } from '../../repositories/stop.repository';
import { Order, OrderStatus, Profile } from '../../store/types';
import { SeedVisibility } from './dto/simulation.dto';
import { BatchService } from '../batch/batch.service';
import { BookingService } from '../booking/booking.service';
import { PickupProofService } from '../pickup-proof/pickup-proof.service';
import { PodService } from '../pod/pod.service';
import { StatusService } from '../status/status.service';
import { SEED_PLACES, SeedPlace, placesInBucket } from './fixtures/geo';
import { SEED_RIDERS } from './fixtures/riders';
import { isForwardMove, statusPath } from './status-path';
import { assertTeardownTag, teardownSeededRun } from './teardown';

export const SEED_EMAIL_DOMAIN = 'renier.test';
/** Where seeded logins lived before they were named after the person. */
export const LEGACY_SEED_EMAIL_DOMAIN = 'seed.renier.test';
/** Every seeded contact number starts with this; no real one does. */
export const SEED_CONTACT_PREFIX = '0999000';

/**
 * Whether a profile is one the seeder made. The domain alone is not enough
 * now that it is the generic `renier.test`: a hand-made account there would
 * otherwise be listed with the seeded password. Seeded accounts also carry the
 * reserved contact-number prefix.
 */
export function isSeededProfile(profile: {
  email: string;
  contactNumber?: string | null;
}): boolean {
  const email = profile.email.toLowerCase();
  return (
    (email.endsWith(`@${SEED_EMAIL_DOMAIN}`) ||
      email.endsWith(`@${LEGACY_SEED_EMAIL_DOMAIN}`)) &&
    (profile.contactNumber ?? '').startsWith(SEED_CONTACT_PREFIX)
  );
}
const SEED_PASSWORD = 'SeedPass123!';

/**
 * Login for a seeded account, built from the person's name so a demo can be
 * driven without a lookup table: "Maria Santos" -> maria.santos@renier.test.
 * Everything after the first name joins into one surname part, so
 * "Cynthia Dela Cruz" -> cynthia.delacruz@renier.test.
 */
export function seedEmail(fullName: string): string {
  const [first, ...rest] = fullName
    .toLowerCase()
    .replace(/[^a-z\s]/g, '')
    .trim()
    .split(/\s+/);
  const local = rest.length > 0 ? `${first}.${rest.join('')}` : first;
  return `${local}@${SEED_EMAIL_DOMAIN}`;
}

/** Rider buckets inside Metro Manila. Every other bucket is a province. */
const METRO_BUCKETS: ReadonlySet<SeedPlace['bucket']> = new Set([
  'north_metro',
  'central_metro',
  'makati_bgc',
]);

export function isMetroBucket(bucket: SeedPlace['bucket']): boolean {
  return METRO_BUCKETS.has(bucket);
}

/** Roughly what the old even rider rotation produced (3 of 6 buckets). */
export const DEFAULT_METRO_SHARE_PERCENT = 50;

/**
 * Decides, booking by booking, which rider bucket the next order goes to so
 * that the run as a whole lands on the requested Metro Manila share.
 *
 * The split is exact rather than random: after n bookings, exactly
 * floor(n * share / 100) of them are Metro Manila, and the two kinds are
 * interleaved instead of bunched. Within each kind the buckets take turns in
 * roster order, so every seeded rider still gets work. Pickup and drop-off are
 * drawn from the same bucket, so a Metro booking is Metro to Metro.
 */
export class BookingAreaMix {
  private booked = 0;
  private metro = 0;
  private metroTurn = 0;
  private provinceTurn = 0;
  private readonly metroBuckets: SeedPlace['bucket'][];
  private readonly provinceBuckets: SeedPlace['bucket'][];

  constructor(readonly sharePercent: number = DEFAULT_METRO_SHARE_PERCENT) {
    const buckets = SEED_RIDERS.map((rider) => rider.expectedBucket);
    this.metroBuckets = buckets.filter(isMetroBucket);
    this.provinceBuckets = buckets.filter((bucket) => !isMetroBucket(bucket));
  }

  next(): SeedPlace['bucket'] {
    this.booked += 1;
    const metroDue = Math.floor((this.booked * this.sharePercent) / 100);
    if (metroDue > this.metro) {
      this.metro += 1;
      const bucket =
        this.metroBuckets[this.metroTurn % this.metroBuckets.length];
      this.metroTurn += 1;
      return bucket;
    }
    const bucket =
      this.provinceBuckets[this.provinceTurn % this.provinceBuckets.length];
    this.provinceTurn += 1;
    return bucket;
  }
}

/**
 * Two distinct saved addresses for a seeded member, each drawn from Metro
 * Manila with the run's Metro share as its probability, so member profiles
 * lean the same way the bookings do.
 */
function pickHomePlaces(
  random: () => number,
  sharePercent: number,
): SeedPlace[] {
  const chosen: SeedPlace[] = [];
  while (chosen.length < 2) {
    const wantMetro = random() * 100 < sharePercent;
    const pool = SEED_PLACES.filter(
      (place) =>
        isMetroBucket(place.bucket) === wantMetro && !chosen.includes(place),
    );
    chosen.push(pool[Math.floor(random() * pool.length)]);
  }
  return chosen;
}

export interface RunEvent {
  at: string;
  level: 'info' | 'warn' | 'error';
  message: string;
}

export interface RunState {
  id: string;
  tag: string;
  scenario: string;
  visibility: SeedVisibility;
  dryRun: boolean;
  status: 'running' | 'done' | 'failed';
  startedAt: string;
  finishedAt?: string;
  seed: number;
  events: RunEvent[];
  counts: Record<string, number>;
  error?: string;
}

export interface ScenarioOptions {
  tag: string;
  /**
   * `tagged` stamps every row with the run tag — teardown-by-tag works, but
   * the rows are hidden from every ordinary caller. `live` writes untagged
   * rows that show up in the admin app, undone by rolling a restore point
   * back. See {@link SeedVisibility}.
   */
  visibility?: SeedVisibility;
  dryRun?: boolean;
  seed?: number;
  /** Simulated days of settled history to generate before "today". */
  daysBack?: number;
  /** Simulated days of future bookings to leave pending. */
  daysForward?: number;
  memberCount?: number;
  ordersPerDay?: number;
  /**
   * Percentage (0-100) of bookings that run Metro Manila to Metro Manila. The
   * rest stay inside the provinces (Bulacan, Pampanga, Laguna, Cavite). Also
   * weights where members' saved addresses are. Defaults to
   * {@link DEFAULT_METRO_SHARE_PERCENT}.
   */
  metroSharePercent?: number;
}

/** Deterministic PRNG so a run can be reproduced exactly from its seed. */
function mulberry32(seed: number): () => number {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

/** A Date at the given Philippine wall-clock hour, `dayOffset` days from base. */
function philippineDayAt(base: Date, dayOffset: number, phHour: number): Date {
  const key = addDaysToDateKey(philippineDateKey(base), dayOffset);
  const [year, month, day] = key.split('-').map(Number);
  return new Date(Date.UTC(year, month - 1, day, phHour - 8, 0, 0));
}

export const SEED_MEMBER_NAMES = [
  'Maria Santos',
  'Rafael Cruz',
  'Anna Gonzales',
  'Benjamin Ocampo',
  'Cynthia Dela Cruz',
  'Paolo Reyes',
  'Liza Mendoza',
  'Andres Lim',
  'Grace Fernandez',
  'Miguel Torres',
  'Isabel Navarro',
  'Carlo Domingo',
  'Rosa Aguilar',
  'Victor Pascual',
  'Nadine Espiritu',
];

const ITEMS = [
  'Documents envelope',
  'Small parcel - electronics',
  'Boxed apparel',
  'Bakery order',
  'Pharmacy items',
  'Laptop and charger',
  'Gift box',
  'Spare parts',
  'Printed marketing materials',
];

@Injectable()
export class ScenarioRunner {
  private readonly logger = new Logger(ScenarioRunner.name);
  private readonly runs = new Map<string, RunState>();

  constructor(
    private readonly clock: ClockService,
    private readonly configService: ConfigService,
    private readonly pg: PgService,
    private readonly profiles: ProfileRepository,
    private readonly riderProfiles: RiderProfileRepository,
    private readonly addresses: AddressRepository,
    private readonly orders: OrderRepository,
    private readonly stops: StopRepository,
    private readonly batches: BatchRepository,
    private readonly bookingService: BookingService,
    private readonly batchService: BatchService,
    private readonly statusService: StatusService,
    private readonly podService: PodService,
    private readonly pickupProofService: PickupProofService,
  ) {}

  private get isPostgres(): boolean {
    return resolvePersistenceMode(this.configService) === 'postgres';
  }

  listRuns(): RunState[] {
    return [...this.runs.values()].sort((a, b) =>
      b.startedAt.localeCompare(a.startedAt),
    );
  }

  getRun(id: string): RunState | undefined {
    return this.runs.get(id);
  }

  private emit(
    run: RunState,
    message: string,
    level: RunEvent['level'] = 'info',
  ) {
    run.events.push({ at: new Date().toISOString(), level, message });
    if (run.events.length > 500) {
      run.events.splice(0, run.events.length - 500);
    }
    if (level === 'error') this.logger.error(message);
    else this.logger.log(message);
  }

  /**
   * Kicks the scenario off in the background and returns immediately — seeding
   * a few simulated weeks takes minutes, which is far longer than a request
   * should hold open.
   */
  start(options: ScenarioOptions): RunState {
    const run: RunState = {
      id: randomUUID(),
      tag: options.tag,
      scenario: 'baseline',
      visibility: options.visibility ?? 'tagged',
      dryRun: options.dryRun === true,
      status: 'running',
      startedAt: new Date().toISOString(),
      seed: options.seed ?? 20260908,
      events: [],
      counts: {},
    };
    this.runs.set(run.id, run);

    void this.execute(run, options)
      .then(() => {
        run.status = 'done';
        run.finishedAt = new Date().toISOString();
        this.emit(run, 'Run complete.');
      })
      .catch((error: Error) => {
        run.status = 'failed';
        run.error = error.message;
        run.finishedAt = new Date().toISOString();
        this.emit(run, `Run failed: ${error.message}`, 'error');
      });

    return run;
  }

  private async execute(
    run: RunState,
    options: ScenarioOptions,
  ): Promise<void> {
    const daysBack = options.daysBack ?? 14;
    const daysForward = options.daysForward ?? 3;
    const memberCount = Math.min(
      options.memberCount ?? 15,
      SEED_MEMBER_NAMES.length,
    );
    const ordersPerDay = options.ordersPerDay ?? 12;
    const metroSharePercent =
      options.metroSharePercent ?? DEFAULT_METRO_SHARE_PERCENT;
    const random = mulberry32(run.seed);

    this.emit(
      run,
      `Scenario baseline | tag=${run.tag} | seed=${run.seed} | ` +
        `${daysBack}d history + ${daysForward}d ahead | ${memberCount} members | ` +
        `~${ordersPerDay} orders/day | ${metroSharePercent}% Metro Manila | ` +
        `visibility=${run.visibility}` +
        `${run.dryRun ? ' | DRY RUN' : ''}`,
    );

    // Said out loud, because the alternative is a run log reporting 168 orders
    // next to an admin screen reporting none, with nothing connecting the two.
    this.emit(
      run,
      run.visibility === 'live'
        ? 'Live mode: rows are written untagged, so they appear in the admin ' +
            'app, Swagger and every report exactly like real ones. ' +
            'Teardown-by-tag will NOT match them — roll the open restore ' +
            'point back to undo this run.'
        : `Tagged mode: every row carries test_run_id=${run.tag}, which hides ` +
            'it from the admin app, Swagger and the reports. Only a caller ' +
            `sending X-Test-Run-Id: ${run.tag} can see it. Re-run with ` +
            'visibility=live if you want to see this data in the app.',
      'warn',
    );

    if (run.dryRun) {
      const totalOrders = ordersPerDay * (daysBack + daysForward + 1);
      run.counts = {
        riders: SEED_RIDERS.length,
        members: memberCount,
        addresses: memberCount * 2,
        orders: totalOrders,
        metroOrders: Math.floor((totalOrders * metroSharePercent) / 100),
        stops: totalOrders * 2,
      };
      this.emit(run, 'Dry run: nothing was written. Planned counts above.');
      return;
    }

    const admin = (await this.profiles.listByRole('admin'))[0];
    if (!admin) {
      throw new Error(
        'No admin profile exists. Run `npm run db:seed` before seeding a scenario.',
      );
    }
    this.emit(run, `Acting as admin ${admin.email}`);

    // In tagged mode every write inside this callback inherits the run tag
    // through AsyncLocalStorage, including writes made by services this runner
    // calls but does not control. That is what makes teardown a scoped delete
    // rather than a guess about which rows are ours. In live mode the context
    // carries no tag, so the same writes land as ordinary rows.
    //
    // `seeding` is separate from the tag on purpose: it is what buys the
    // same-day-booking and past-cutoff exemptions, which live mode needs and
    // an ordinary tagged request must not have. See RequestContextState.
    const seedTag = this.seedTag(run);
    const clockOffsetBefore = this.clock.offsetMs;
    try {
      await runWithRequestContext(
        { testRunId: seedTag, seeding: true },
        async () => {
          const base = new Date(Date.now() + clockOffsetBefore);

          const riders = await this.seedRiders(run);
          const members = await this.seedMembers(
            run,
            memberCount,
            random,
            metroSharePercent,
          );
          // One mix for the whole run, so the share holds across the window
          // rather than being rounded down afresh every day.
          const areaMix = new BookingAreaMix(metroSharePercent);

          for (let day = -daysBack; day <= daysForward; day += 1) {
            this.clock.setOffsetMs(
              philippineDayAt(base, day, 9).getTime() - Date.now(),
              `scenario:${run.tag}`,
            );
            const todayKey = philippineDateKey(this.clock.now());

            const created = await this.bookForDay(
              run,
              members,
              ordersPerDay,
              random,
              todayKey,
              areaMix,
            );
            run.counts.orders = (run.counts.orders ?? 0) + created.length;

            // Only days at or before "today" get operated on; later days stay
            // as pending bookings, which is what a real forward book looks like.
            if (day <= 0) {
              await this.operateDay(
                run,
                admin,
                riders,
                todayKey,
                day,
                random,
                created,
              );
            }
          }
        },
      );
    } finally {
      // Land the clock back where the operator left it rather than wherever
      // the loop happened to stop.
      this.clock.setOffsetMs(clockOffsetBefore, `scenario:${run.tag}:restore`);
      this.emit(run, `Clock restored to offset ${clockOffsetBefore}ms.`);
    }
  }

  /** The run tag to stamp on rows, or undefined in live mode. */
  private seedTag(run: RunState): string | undefined {
    return run.visibility === 'live' ? undefined : run.tag;
  }

  /**
   * The seeded account for this person, under its current login or the one it
   * had before logins were named after people. Reusing the old account rather
   * than creating a second one matters: two active copies of the same rider
   * would split the day's batches between them, and the runner only drives
   * the copy it knows about.
   */
  private async findSeeded(
    run: RunState,
    email: string,
    legacyEmail: string,
  ): Promise<Profile | undefined> {
    const current = await this.profiles.getByEmail(email);
    if (current) {
      return current;
    }
    const legacy = await this.profiles.getByEmail(legacyEmail);
    if (legacy) {
      this.emit(
        run,
        `Reusing ${legacyEmail} instead of creating ${email}. Roll back or ` +
          'tear down the run that made it to get name-based logins.',
        'warn',
      );
    }
    return legacy ?? undefined;
  }

  private async seedRiders(run: RunState): Promise<Profile[]> {
    const created: Profile[] = [];
    const passwordHash = await bcrypt.hash(SEED_PASSWORD, 10);

    for (const rider of SEED_RIDERS) {
      const email = seedEmail(rider.fullName);
      let profile = await this.findSeeded(
        run,
        email,
        `${rider.key}@${LEGACY_SEED_EMAIL_DOMAIN}`,
      );
      if (!profile) {
        profile = await this.profiles.create({
          authId: randomUUID(),
          testRunId: this.seedTag(run),
          role: 'rider',
          fullName: rider.fullName,
          contactNumber: rider.contactNumber,
          email,
          passwordHash,
          password: SEED_PASSWORD,
          registrationStatus: 'approved',
          isActive: true,
        });
      }
      const existing = await this.riderProfiles.getByProfileId(profile.id);
      if (existing) {
        await this.riderProfiles.updateCoverageZone(
          existing.id,
          rider.coverageZone,
        );
      } else {
        await this.riderProfiles.create({
          profileId: profile.id,
          coverageZone: rider.coverageZone,
          isAvailable: true,
          vehiclePlate: rider.vehiclePlate,
        });
      }
      created.push(profile);
    }

    run.counts.riders = created.length;
    this.emit(
      run,
      `Riders ready: ${SEED_RIDERS.map((r) => `${r.fullName} [${r.expectedBucket}]`).join(', ')}`,
    );
    return created;
  }

  private async seedMembers(
    run: RunState,
    count: number,
    random: () => number,
    metroSharePercent: number = DEFAULT_METRO_SHARE_PERCENT,
  ): Promise<Profile[]> {
    const created: Profile[] = [];
    const passwordHash = await bcrypt.hash(SEED_PASSWORD, 10);
    let addressCount = 0;

    for (let index = 0; index < count; index += 1) {
      const email = seedEmail(SEED_MEMBER_NAMES[index]);
      // Leave the approvals queue non-empty, but never at the cost of having
      // too few approved members left to book with: at most a third of a
      // small roster is held back.
      const heldBack = Math.min(3, Math.floor(count / 3));
      const registrationStatus =
        heldBack > 0 && index === count - 1
          ? 'rejected'
          : heldBack > 0 && index >= count - heldBack
            ? 'pending'
            : 'approved';

      let profile = await this.findSeeded(
        run,
        email,
        `member${String(index + 1).padStart(2, '0')}@${LEGACY_SEED_EMAIL_DOMAIN}`,
      );
      if (!profile) {
        profile = await this.profiles.create({
          authId: randomUUID(),
          testRunId: this.seedTag(run),
          role: 'member',
          fullName: SEED_MEMBER_NAMES[index],
          contactNumber: `099900002${String(index + 10).padStart(2, '0')}`,
          email,
          passwordHash,
          password: SEED_PASSWORD,
          registrationStatus,
          rejectionReason:
            registrationStatus === 'rejected'
              ? 'ID photo unreadable'
              : undefined,
          isActive: true,
        });

        for (const place of pickHomePlaces(random, metroSharePercent)) {
          await this.addresses.create({
            profileId: profile.id,
            label: place.label,
            formattedAddress: place.address,
            latitude: place.latitude,
            longitude: place.longitude,
            isDefault: addressCount % 2 === 0,
            personName: profile.fullName,
            contactNumber: profile.contactNumber,
            addressType: 'sender',
          });
          addressCount += 1;
        }
      }
      created.push(profile);
    }

    run.counts.members = created.length;
    run.counts.addresses = addressCount;
    const approved = created.filter((p) => p.registrationStatus === 'approved');
    this.emit(
      run,
      `Members ready: ${created.length} (${approved.length} approved, ` +
        `${created.length - approved.length} pending/rejected)`,
    );
    return created;
  }

  /**
   * Books a simulated day and returns the ids it created.
   *
   * Ids rather than a count, because the follow-up work has to know *which*
   * orders this run just made. Reading them back out by run tag only works in
   * tagged mode, and even there it conflates this day's orders with every
   * earlier day's.
   */
  private async bookForDay(
    run: RunState,
    members: Profile[],
    ordersPerDay: number,
    random: () => number,
    todayKey: string,
    areaMix: BookingAreaMix = new BookingAreaMix(),
  ): Promise<string[]> {
    const approved = members.filter(
      (member) => member.registrationStatus === 'approved',
    );
    const created: string[] = [];

    for (let index = 0; index < ordersPerDay; index += 1) {
      const member = approved[Math.floor(random() * approved.length)];
      const bucket = areaMix.next();
      const options = placesInBucket(bucket);
      const pickup = options[Math.floor(random() * options.length)];
      // Never the pickup itself: the booking service refuses identical
      // addresses, and every refusal quietly bends the requested Metro share.
      const dropoffOptions = options.filter((place) => place !== pickup);
      const dropoff =
        dropoffOptions[Math.floor(random() * dropoffOptions.length)];
      const paymentOnDelivery = random() < 0.4;

      try {
        const booking = await this.bookingService.createBooking(member, {
          pickupAddress: pickup.address,
          pickupLat: pickup.latitude,
          pickupLng: pickup.longitude,
          dropoffAddress: dropoff.address,
          dropoffLat: dropoff.latitude,
          dropoffLng: dropoff.longitude,
          recipientName:
            SEED_MEMBER_NAMES[Math.floor(random() * SEED_MEMBER_NAMES.length)],
          recipientContact: '09990000900',
          preferredPickupDate: todayKey,
          preferredDeliveryDate: todayKey,
          itemDescription: ITEMS[Math.floor(random() * ITEMS.length)],
          itemLengthCm: Math.round((10 + random() * 50) * 10) / 10,
          itemWidthCm: Math.round((10 + random() * 50) * 10) / 10,
          itemHeightCm: Math.round((10 + random() * 50) * 10) / 10,
          itemWeightKg: Math.round((0.2 + random() * 1.8) * 100) / 100,
          paymentOnDelivery,
          codAmount: paymentOnDelivery
            ? Math.round(500 + random() * 3000)
            : undefined,
        });
        created.push(booking.id);
        if (isMetroBucket(bucket)) {
          run.counts.metroOrders = (run.counts.metroOrders ?? 0) + 1;
        }
      } catch (error) {
        this.emit(
          run,
          `Booking skipped on ${todayKey}: ${(error as Error).message}`,
          'warn',
        );
      }
    }

    this.emit(run, `${todayKey}: booked ${created.length} order(s)`);
    return created;
  }

  private async operateDay(
    run: RunState,
    admin: Profile,
    riders: Profile[],
    todayKey: string,
    dayOffset: number,
    random: () => number,
    orderIds: string[],
  ): Promise<void> {
    const dayOrders = (
      await Promise.all(orderIds.map((id) => this.orders.getById(id)))
    ).filter((order): order is Order => !!order);
    if (dayOrders.length === 0) {
      return;
    }

    for (const order of dayOrders) {
      await this.moveTo(run, order, 'confirmed', admin, riders);
    }

    try {
      await this.batchService.generate({ date: todayKey });
    } catch (error) {
      this.emit(
        run,
        `Batch generation for ${todayKey}: ${(error as Error).message}`,
        'warn',
      );
    }

    // Assign a rider to every unassigned batch and confirm it, so routes and
    // rider screens have something to show.
    const dayBatches = await this.batches.listForDate(todayKey);
    let assigned = 0;
    for (const [index, batch] of dayBatches.entries()) {
      const riderProfile = await this.riderProfiles.getByProfileId(
        riders[index % riders.length].id,
      );
      if (!riderProfile) continue;
      try {
        await this.batchService.update(batch.id, {
          assignedRiderId: batch.assignedRiderId ?? riderProfile.id,
          isConfirmed: true,
        });
        assigned += 1;
      } catch (error) {
        this.emit(
          run,
          `Batch ${batch.id}: ${(error as Error).message}`,
          'warn',
        );
      }
    }
    run.counts.batches = (run.counts.batches ?? 0) + dayBatches.length;
    this.emit(
      run,
      `${todayKey}: ${dayBatches.length} batch(es), ${assigned} confirmed`,
    );

    // Past days settle completely. Today is left mid-flight on purpose, so
    // every in-progress screen has live data the moment seeding finishes.
    const settled = dayOffset < 0;
    const inFlightTargets: OrderStatus[] = [
      'assigned',
      'out_for_pickup',
      'picked_up',
      'in_transit',
      'arrived_at_hub',
      'out_for_delivery',
    ];

    for (const [index, order] of dayOrders.entries()) {
      const current = await this.orders.getById(order.id);
      if (!current) continue;

      if (!settled) {
        const target = inFlightTargets[index % inFlightTargets.length];
        await this.moveTo(run, current, target, admin, riders);
        continue;
      }

      const roll = random();
      if (roll < 0.06) {
        await this.moveTo(run, current, 'cancelled', admin, riders);
      } else if (roll < 0.12) {
        await this.moveTo(run, current, 'returned_to_sender', admin, riders);
      } else if (roll < 0.2) {
        await this.moveTo(run, current, 'failed_attempt', admin, riders);
      } else {
        await this.deliver(run, current, admin, riders, random);
      }
    }
  }

  /**
   * Captures proof of pickup, which the status service requires before an
   * order may leave out_for_pickup. Without it the seeder stalls every order
   * at out_for_pickup and no delivery-side screen ever gets data.
   */
  private async capturePickupProof(
    run: RunState,
    order: Order,
    riders: Profile[],
  ): Promise<boolean> {
    const orderStops = await this.stops.listForOrder(order.id);
    const pickupStop = orderStops.find((stop) => stop.type === 'pickup');
    if (!pickupStop) {
      return false;
    }

    // Prefer the rider actually assigned to the pickup, then the one assigned
    // to the delivery — a same-day order's pickup stop is often unbatched
    // while its delivery is not. Any seeded rider is an acceptable last
    // resort: the service does not tie proof of pickup to a batch.
    const deliveryStop = orderStops.find((stop) => stop.type === 'delivery');
    const actor =
      (await this.riderForStopBatch(pickupStop.batchId, riders)) ??
      (await this.riderForStopBatch(deliveryStop?.batchId, riders)) ??
      riders[0];
    if (!actor) {
      return false;
    }

    try {
      // This call performs the picked_up transition itself, so the caller
      // must not also request it.
      await this.pickupProofService.create(order.id, actor, {
        stopId: pickupStop.id,
        photoPath: `sim/pop/${order.referenceCode}.jpg`,
        remarks: 'Seeded pickup',
      });
      return true;
    } catch (error) {
      this.emit(
        run,
        `Pickup proof for ${order.referenceCode}: ${(error as Error).message}`,
        'warn',
      );
      return false;
    }
  }

  /** The rider a batch is actually assigned to, as a Profile actor. */
  private async riderForStopBatch(
    batchId: string | undefined,
    riders: Profile[],
  ): Promise<Profile | undefined> {
    if (!batchId) {
      return undefined;
    }
    const batch = await this.batches.getById(batchId);
    if (!batch?.assignedRiderId) {
      return undefined;
    }
    for (const candidate of riders) {
      const riderProfile = await this.riderProfiles.getByProfileId(
        candidate.id,
      );
      if (riderProfile?.id === batch.assignedRiderId) {
        return candidate;
      }
    }
    // Batch generation assigns from every available rider, which on an
    // existing environment includes riders this run did not create. Resolve
    // the assignment itself rather than giving up.
    const assigned = await this.riderProfiles.getById(batch.assignedRiderId);
    return assigned
      ? await this.profiles.getById(assigned.profileId)
      : undefined;
  }

  /**
   * Walks an order to `target` one legal transition at a time.
   *
   * The remaining path is recomputed from freshly read state on every step
   * rather than planned once up front. Some transitions move the order further
   * than the single step asked for — capturing proof of pickup can carry an
   * order past picked_up on its own — and a plan made before that happens then
   * asks for a transition the order has already made.
   */
  private async moveTo(
    run: RunState,
    order: Order,
    target: OrderStatus,
    actor: Profile,
    riders: Profile[] = [],
  ): Promise<void> {
    // Bounded so an unexpected cycle in the transition graph cannot spin here.
    const MAX_STEPS = 12;
    let previousStatus: OrderStatus | undefined;

    for (let step = 0; step < MAX_STEPS; step += 1) {
      const current = await this.orders.getById(order.id);
      if (!current || current.currentStatus === target) {
        return;
      }

      // Already at or past the target. A downstream effect can carry an order
      // further than asked — proof of pickup does — and the transition graph
      // has real cycles, so without this the seeder walks the order backwards
      // to satisfy the request.
      if (!isForwardMove(current.currentStatus, target)) {
        return;
      }

      // A step that reports success without changing the status would other-
      // wise be retried until the step budget runs out. Proof of pickup does
      // exactly that when a proof already exists but the order has moved on:
      // it returns the existing proof and transitions nothing.
      if (previousStatus === current.currentStatus) {
        this.emit(
          run,
          `${current.referenceCode} stuck at ${current.currentStatus} on the way to ${target}`,
          'warn',
        );
        return;
      }
      previousStatus = current.currentStatus;

      const path = statusPath(current.currentStatus, target);
      if (!path || path.length === 0) {
        this.emit(
          run,
          `No legal path ${current.currentStatus} -> ${target} for ${current.referenceCode}`,
          'warn',
        );
        return;
      }

      const next = path[0];
      if (next === 'picked_up' && riders.length > 0) {
        // Capturing proof of pickup *is* the picked_up transition. Asking the
        // status service for it as well would fail as an illegal repeat.
        if (await this.capturePickupProof(run, current, riders)) {
          continue;
        }
      }

      try {
        await this.statusService.update(current.id, actor, { toStatus: next });
      } catch (error) {
        this.emit(
          run,
          `${current.referenceCode} ${current.currentStatus} -> ${next}: ${(error as Error).message}`,
          'warn',
        );
        return;
      }
    }

    this.emit(
      run,
      `${order.referenceCode} did not reach ${target} within ${MAX_STEPS} steps`,
      'warn',
    );
  }

  /** Drives an order to out_for_delivery, then completes it with a real POD. */
  private async deliver(
    run: RunState,
    order: Order,
    admin: Profile,
    riders: Profile[],
    random: () => number,
  ): Promise<void> {
    await this.moveTo(run, order, 'out_for_delivery', admin, riders);

    const current = await this.orders.getById(order.id);
    if (!current || current.currentStatus !== 'out_for_delivery') {
      return;
    }

    const orderStops = await this.stops.listForOrder(order.id);
    const deliveryStop = orderStops.find((stop) => stop.type === 'delivery');
    if (!deliveryStop) {
      return;
    }

    const batch = deliveryStop.batchId
      ? await this.batches.getById(deliveryStop.batchId)
      : undefined;

    // POD must be captured by the rider the batch is actually assigned to,
    // otherwise stops.completed_by_rider_id records the wrong person and
    // every earnings figure derived from it is wrong.
    let actor: Profile | undefined;
    if (batch?.assignedRiderId) {
      for (const candidate of riders) {
        const riderProfile = await this.riderProfiles.getByProfileId(
          candidate.id,
        );
        if (riderProfile?.id === batch.assignedRiderId) {
          actor = candidate;
          break;
        }
      }
    }
    if (!actor) {
      actor = riders[Math.floor(random() * riders.length)];
    }
    const total = current.totalCollectionAmount ?? 0;
    // One delivery in twenty comes up short, so reconciliation has a real
    // exception to surface instead of a clean ledger that proves nothing.
    const short = current.paymentOnDelivery && random() < 0.05;

    try {
      await this.podService.create(order.id, actor, {
        stopId: deliveryStop.id,
        photoPath: `sim/pod/${order.referenceCode}.jpg`,
        signaturePath: `sim/pod/${order.referenceCode}-sig.png`,
        paymentStatus: current.paymentOnDelivery ? 'paid' : 'unpaid',
        amountCollected: short ? Math.round(total * 0.6) : total,
        collectionShortfallReason: short
          ? 'Recipient short on cash; balance to be settled by sender'
          : undefined,
        remarks: 'Seeded delivery',
      });
      run.counts.delivered = (run.counts.delivered ?? 0) + 1;
    } catch (error) {
      this.emit(
        run,
        `POD for ${order.referenceCode}: ${(error as Error).message}`,
        'warn',
      );
    }
  }

  // ------------------------------------------------------------- teardown --

  /**
   * Deletes the seeded world for a run tag. See `teardown.ts` — the SQL lives
   * there so it can be tested against a real Postgres without standing up the
   * seeder's whole dependency graph.
   */
  async teardown(tag: string): Promise<Record<string, number>> {
    // Tag safety first: a dangerous tag is a dangerous tag in any persistence
    // mode, and reporting it as a configuration problem would hide that.
    assertTeardownTag(tag);
    if (!this.isPostgres) {
      throw new Error('Teardown requires PERSISTENCE_MODE=postgres.');
    }
    const counts = await teardownSeededRun(this.pg, tag);
    this.logger.warn(
      `Torn down run ${tag.trim()}: ${
        Object.entries(counts)
          .filter(([, n]) => n > 0)
          .map(([table, n]) => `${table}=${n}`)
          .join(', ') || 'nothing matched'
      }`,
    );
    return counts;
  }
}
