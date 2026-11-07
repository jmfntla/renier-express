import { Test } from '@nestjs/testing';
import { ConfigService } from '@nestjs/config';
import { plainToInstance } from 'class-transformer';
import { validateSync } from 'class-validator';
import { ClockService } from '../../common/clock/clock.service';
import { PgService } from '../../postgres/pg.service';
import { AddressRepository } from '../../repositories/address.repository';
import { BatchRepository } from '../../repositories/batch.repository';
import { OrderRepository } from '../../repositories/order.repository';
import { ProfileRepository } from '../../repositories/profile.repository';
import { RiderProfileRepository } from '../../repositories/rider-profile.repository';
import { StopRepository } from '../../repositories/stop.repository';
import { Profile } from '../../store/types';
import { BatchService } from '../batch/batch.service';
import {
  BookingService,
  normalizeItemHandling,
} from '../booking/booking.service';
import { CreateBookingDto } from '../booking/dto/create-booking.dto';
import { ItemHandlingDto } from '../booking/dto/item-handling.dto';
import { PickupProofService } from '../pickup-proof/pickup-proof.service';
import { PodService } from '../pod/pod.service';
import { StatusService } from '../status/status.service';
import { SEED_RIDERS } from './fixtures/riders';
import {
  BookingAreaMix,
  RunState,
  SEED_MEMBER_NAMES,
  ScenarioRunner,
  isMetroBucket,
  isSeededProfile,
  seedEmail,
} from './scenario.runner';

function seededRandom(seed: number) {
  return () => {
    seed = (seed * 16807) % 2147483647;
    return (seed - 1) / 2147483646;
  };
}

// Only the booking loop runs here; it must generate parcels the real service
// accepts, and consume its supplied random stream rather than Math.random.
describe('ScenarioRunner booking payloads', () => {
  it('generates varied, reproducible parcels accepted by the DTO and service', async () => {
    let nextOrderId = 0;
    const createBooking = jest.fn((_member: Profile, dto: CreateBookingDto) => {
      normalizeItemHandling(dto);
      return Promise.resolve({ id: `order-${++nextOrderId}` });
    });
    const module = await Test.createTestingModule({
      providers: [
        ScenarioRunner,
        { provide: BookingService, useValue: { createBooking } },
        ...[
          ClockService,
          ConfigService,
          PgService,
          ProfileRepository,
          RiderProfileRepository,
          AddressRepository,
          OrderRepository,
          StopRepository,
          BatchRepository,
          BatchService,
          StatusService,
          PodService,
          PickupProofService,
        ].map((provide) => ({ provide, useValue: {} })),
      ],
    }).compile();
    const runner = module.get(ScenarioRunner);
    const member: Profile = {
      id: 'member-1',
      authId: 'auth-1',
      role: 'member',
      fullName: 'Ana Santos',
      email: 'ana@example.test',
      password: '',
      contactNumber: '09170000009',
      registrationStatus: 'approved',
      isActive: true,
      tokenVersion: 0,
      createdAt: '2026-10-02',
      updatedAt: '2026-10-02',
    };
    const run: RunState = {
      id: 'run-1',
      tag: 'seed-parcels',
      scenario: 'test',
      visibility: 'tagged',
      dryRun: false,
      status: 'running',
      startedAt: '2026-10-02',
      seed: 42,
      events: [],
      counts: {},
    };

    for (let attempt = 0; attempt < 2; attempt++) {
      const created = await runner['bookForDay'](
        run,
        [member],
        20,
        seededRandom(run.seed),
        '2026-10-02',
      );
      expect(created).toHaveLength(20);
    }
    expect(createBooking).toHaveBeenCalledTimes(40);
    const payloads = createBooking.mock.calls.map(([, dto]) => dto);
    expect(payloads.slice(0, 20)).toEqual(payloads.slice(20));
    for (const dto of payloads) {
      expect(validateSync(plainToInstance(ItemHandlingDto, dto))).toEqual([]);
      for (const side of [
        dto.itemLengthCm!,
        dto.itemWidthCm!,
        dto.itemHeightCm!,
      ]) {
        expect(side).toBeGreaterThanOrEqual(10);
        expect(side).toBeLessThanOrEqual(60);
      }
      expect(dto.itemWeightKg).toBeGreaterThanOrEqual(0.2);
      expect(dto.itemWeightKg).toBeLessThanOrEqual(2);
    }
    expect(
      new Set(payloads.map((dto) => dto.itemLengthCm)).size,
    ).toBeGreaterThan(1);
    expect(
      new Set(payloads.map((dto) => dto.itemWeightKg)).size,
    ).toBeGreaterThan(1);
    expect(run.events.filter((event) => event.level === 'warn')).toEqual([]);
  });
});

describe('seedEmail', () => {
  it('builds first.last logins on the renier.test domain', () => {
    expect(seedEmail('Josh Luna')).toBe('josh.luna@renier.test');
    expect(seedEmail('Maria Santos')).toBe('maria.santos@renier.test');
    expect(seedEmail('Cynthia Dela Cruz')).toBe('cynthia.delacruz@renier.test');
  });

  it('gives every seeded member and rider a distinct login', () => {
    const emails = [
      ...SEED_RIDERS.map((rider) => seedEmail(rider.fullName)),
      ...SEED_MEMBER_NAMES.map((name) => seedEmail(name)),
    ];
    expect(new Set(emails).size).toBe(emails.length);
    for (const email of emails) {
      expect(email).toMatch(/^[a-z]+\.[a-z]+@renier\.test$/);
    }
  });
});

describe('BookingAreaMix', () => {
  const countMetro = (share: number, total: number) => {
    const mix = new BookingAreaMix(share);
    const buckets = Array.from({ length: total }, () => mix.next());
    return { buckets, metro: buckets.filter(isMetroBucket).length };
  };

  it.each([0, 25, 50, 70, 85, 100])(
    'lands exactly on a %i%% Metro Manila share',
    (share) => {
      for (const total of [1, 7, 12, 132]) {
        expect(countMetro(share, total).metro).toBe(
          Math.floor((total * share) / 100),
        );
      }
    },
  );

  it('still gives every seeded rider bucket work at a high share', () => {
    const { buckets } = countMetro(80, 60);
    expect(new Set(buckets)).toEqual(
      new Set(SEED_RIDERS.map((rider) => rider.expectedBucket)),
    );
  });

  it('interleaves Metro and provincial bookings instead of bunching them', () => {
    const { buckets } = countMetro(50, 12);
    const kinds = buckets.map((bucket) => isMetroBucket(bucket));
    for (let index = 1; index < kinds.length; index += 1) {
      expect(kinds[index]).not.toBe(kinds[index - 1]);
    }
  });
});

describe('isSeededProfile', () => {
  it('needs the seeded domain and the reserved contact prefix together', () => {
    expect(
      isSeededProfile({
        email: 'maria.santos@renier.test',
        contactNumber: '09990000210',
      }),
    ).toBe(true);
    expect(
      isSeededProfile({
        email: 'member01@seed.renier.test',
        contactNumber: '09990000210',
      }),
    ).toBe(true);
    expect(
      isSeededProfile({
        email: 'qa.admin@renier.test',
        contactNumber: '09170000001',
      }),
    ).toBe(false);
    expect(
      isSeededProfile({
        email: 'someone@example.com',
        contactNumber: '09990000210',
      }),
    ).toBe(false);
  });
});
