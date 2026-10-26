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
import { RunState, ScenarioRunner } from './scenario.runner';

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
