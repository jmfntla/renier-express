import { BadRequestException, ConflictException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { Test } from '@nestjs/testing';
import { ClockService } from '../../common/clock/clock.service';
import {
  DEFAULT_COVERAGE_AREAS,
  matchCoverageArea,
  resolveRiderCoverage,
} from '../../common/utils/coverage-zone';
import { ProfileRepository } from '../../repositories/profile.repository';
import { RiderProfileRepository } from '../../repositories/rider-profile.repository';
import {
  inMemoryBatchRepositoryProvider,
  inMemoryOrderRepositoryProvider,
  inMemoryProfileRepositoryProvider,
  inMemoryRatingRepositoryProvider,
  inMemoryRiderProfileRepositoryProvider,
  inMemoryStopRepositoryProvider,
} from '../../repositories/testing';
import { UnitOfWork } from '../../repositories/unit-of-work';
import { AppStore } from '../../store/app.store';
import { AuthCodeService } from '../auth/auth-code.service';
import { AuthService } from '../auth/auth.service';
import { inferRiderAreas } from '../batch/rider-area-matching';
import { SettingsService } from '../settings/settings.service';
import { UserService } from '../user/user.service';
import {
  RIDER_COVERAGE_LOCK,
  RiderCoverageService,
} from './rider-coverage.service';
import { RiderService } from './rider.service';

const ALL_AREAS = DEFAULT_COVERAGE_AREAS.map((area) => area.name);

describe('coverage area matching', () => {
  it('resolves exact names regardless of case', () => {
    expect(matchCoverageArea(' laguna ', DEFAULT_COVERAGE_AREAS)).toBe(
      'Laguna',
    );
  });

  it('credits stored town names to the area they sit in', () => {
    const { areaNames, unrecognized } = resolveRiderCoverage(
      ['Makati', 'BGC', 'Taguig', 'Caloocan'],
      DEFAULT_COVERAGE_AREAS,
    );
    expect([...areaNames].sort()).toEqual(['Makati / BGC', 'North Metro']);
    expect(unrecognized).toEqual([]);
  });

  it('reads accents and a trailing City', () => {
    expect(matchCoverageArea('Dasmari\u00f1as', DEFAULT_COVERAGE_AREAS)).toBe(
      'Cavite',
    );
    expect(matchCoverageArea('Quezon  City', DEFAULT_COVERAGE_AREAS)).toBe(
      'Central Metro',
    );
  });

  // Each of these contains a place name from a different area.
  it.each([
    ['North Metro Manila', 'North Metro'],
    ['North Quezon City', 'North Metro'],
    ['Metro Manila South', undefined],
  ])('does not over-credit %s', (zone, expected) => {
    expect(matchCoverageArea(zone, DEFAULT_COVERAGE_AREAS)).toBe(expected);
  });

  it('reports entries it cannot place instead of guessing', () => {
    const { areaNames, unrecognized } = resolveRiderCoverage(
      ['South Metro', 'Laguna', 'Mars'],
      DEFAULT_COVERAGE_AREAS,
    );
    expect([...areaNames]).toEqual(['Laguna']);
    expect(unrecognized).toEqual(['South Metro', 'Mars']);
  });

  // inferRiderAreas falls back to central_metro for anything it cannot read,
  // which would quietly send a Laguna rider to Quezon City batches.
  it.each(ALL_AREAS.filter((name) => name !== 'Central Metro'))(
    'batch matching reads %s as a real area, not the fallback',
    (name) => {
      expect(inferRiderAreas({ coverageZone: [name] })).not.toContain(
        'central_metro',
      );
    },
  );
});

describe('rider coverage fail-safe', () => {
  let store: AppStore;
  let service: RiderService;
  let coverage: RiderCoverageService;
  let riderProfiles: RiderProfileRepository;
  let profiles: ProfileRepository;
  let users: { suspendMember: jest.Mock };
  let lock: jest.Mock;
  let counter = 0;

  beforeEach(async () => {
    lock = jest.fn().mockResolvedValue(undefined);
    const moduleRef = await Test.createTestingModule({
      providers: [
        {
          provide: ConfigService,
          useValue: new ConfigService({ PERSISTENCE_MODE: 'memory' }),
        },
        {
          provide: UnitOfWork,
          useValue: { run: (fn: () => Promise<unknown>) => fn(), lock },
        },
        { provide: AuthService, useValue: {} },
        { provide: AuthCodeService, useValue: { issueAndSend: jest.fn() } },
        {
          provide: UserService,
          useValue: { reactivateMember: jest.fn(), suspendMember: jest.fn() },
        },
        ClockService,
        AppStore,
        inMemoryBatchRepositoryProvider,
        inMemoryOrderRepositoryProvider,
        inMemoryProfileRepositoryProvider,
        inMemoryRatingRepositoryProvider,
        inMemoryRiderProfileRepositoryProvider,
        inMemoryStopRepositoryProvider,
        SettingsService,
        RiderCoverageService,
        RiderService,
      ],
    }).compile();
    store = moduleRef.get(AppStore);
    service = moduleRef.get(RiderService);
    coverage = moduleRef.get(RiderCoverageService);
    riderProfiles = moduleRef.get(RiderProfileRepository);
    profiles = moduleRef.get(ProfileRepository);
    users = moduleRef.get(UserService);

    // Start from a known fleet rather than whatever the store seeds.
    for (const rider of await riderProfiles.list()) {
      await profiles.update(rider.profileId, { isActive: false });
    }
  });

  const addRider = async (zones: string[]) => {
    counter += 1;
    return service.createRider({
      email: `rider${counter}@example.test`,
      fullName: `Rider ${counter}`,
      contactNumber: '09171234567',
      coverageZone: zones,
    });
  };

  const conflictOf = async (work: Promise<unknown>) => {
    const error = await work.then(
      () => undefined,
      (caught: unknown) => caught,
    );
    expect(error).toBeInstanceOf(ConflictException);
    return (error as ConflictException).getResponse() as {
      code: string;
      areas: string[];
      message: string;
    };
  };

  describe('report', () => {
    it('lists every bookable area as uncovered when no rider is active', async () => {
      const report = await coverage.report();
      expect(report.isFullyCovered).toBe(false);
      expect(report.uncoveredAreas).toEqual(ALL_AREAS);
    });

    it('is fully covered once every area has an active rider', async () => {
      await addRider(ALL_AREAS);
      const report = await coverage.report();
      expect(report.isFullyCovered).toBe(true);
      expect(report.uncoveredAreas).toEqual([]);
    });

    it('does not count a suspended rider, but still lists them', async () => {
      const rider = await addRider(['Laguna']);
      await profiles.update(rider.profileId, { isActive: false });
      const report = await coverage.report();
      const laguna = report.areas.find((area) => area.name === 'Laguna')!;
      expect(laguna.status).toBe('uncovered');
      expect(laguna.riders.map((entry) => entry.id)).toContain(rider.id);
    });

    it('warns about an offline-only area without calling it a gap', async () => {
      const rider = await addRider(ALL_AREAS);
      await riderProfiles.updateAvailability(rider.id, false);
      const report = await coverage.report();
      expect(report.isFullyCovered).toBe(true);
      expect(report.noRiderOnlineAreas).toEqual(ALL_AREAS);
    });

    it('flags riders holding entries that match no area', async () => {
      const rider = await addRider(['Laguna']);
      await riderProfiles.updateCoverageZone(rider.id, ['South Metro']);
      const report = await coverage.report();
      expect(report.ridersNeedingReview).toContainEqual({
        id: rider.id,
        fullName: rider.fullName,
        unrecognizedZones: ['South Metro'],
      });
      expect(report.uncoveredAreas).toContain('Laguna');
    });
  });

  describe('choosing areas', () => {
    it('stores area names in list order, without duplicates', async () => {
      const rider = await addRider(['Cavite', 'bgc', 'Taguig']);
      expect(rider.coverageZone).toEqual(['Makati / BGC', 'Cavite']);
    });

    it('refuses an entry that is not a bookable area', async () => {
      await expect(addRider(['Mars'])).rejects.toThrow(BadRequestException);
      const rider = await addRider(['Laguna']);
      await expect(
        service.setCoverageZone(rider.id, { coverageZone: ['Mars'] }),
      ).rejects.toThrow('"Mars" is not a coverage area');
    });
  });

  describe('removing an area', () => {
    it('refuses to take the last rider out of an area', async () => {
      const rider = await addRider(['Laguna', 'Cavite']);
      const conflict = await conflictOf(
        service.setCoverageZone(rider.id, { coverageZone: ['Cavite'] }),
      );
      expect(conflict).toMatchObject({
        code: 'coverage_gap',
        areas: ['Laguna'],
      });
      expect(conflict.message).toContain('Laguna would have no rider');
      expect((await riderProfiles.getById(rider.id))?.coverageZone).toEqual([
        'Laguna',
        'Cavite',
      ]);
    });

    it('allows it when another active rider still covers the area', async () => {
      const first = await addRider(['Laguna', 'Cavite']);
      await addRider(['Laguna']);
      await expect(
        service.setCoverageZone(first.id, { coverageZone: ['Cavite'] }),
      ).resolves.toMatchObject({ coverageZone: ['Cavite'] });
    });

    it('does not count a suspended rider as the replacement', async () => {
      const first = await addRider(['Laguna', 'Cavite']);
      const second = await addRider(['Laguna']);
      await profiles.update(second.profileId, { isActive: false });
      await conflictOf(
        service.setCoverageZone(first.id, { coverageZone: ['Cavite'] }),
      );
    });

    it('applies the same check to the rider edit form', async () => {
      const rider = await addRider(['Laguna', 'Cavite']);
      await conflictOf(
        service.updateRider(rider.id, {
          fullName: 'Changed Name',
          coverageZone: ['Cavite'],
        }),
      );
      expect(store.getProfile(rider.profileId)?.fullName).toBe(rider.fullName);
    });

    it('does not block a save because of a gap that already existed', async () => {
      const rider = await addRider(['Laguna']);
      expect((await coverage.report()).uncoveredAreas).toContain('Cavite');
      await expect(
        service.setCoverageZone(rider.id, {
          coverageZone: ['Laguna', 'Cavite'],
        }),
      ).resolves.toBeDefined();
    });

    it('lets a suspended rider be edited freely', async () => {
      const rider = await addRider(['Laguna', 'Cavite']);
      await profiles.update(rider.profileId, { isActive: false });
      await expect(
        service.setCoverageZone(rider.id, { coverageZone: ['Cavite'] }),
      ).resolves.toBeDefined();
    });

    it('holds the coverage lock before it checks', async () => {
      const rider = await addRider(['Laguna', 'Cavite']);
      const newGaps = jest.spyOn(coverage, 'newGaps');
      await service.setCoverageZone(rider.id, {
        coverageZone: ['Laguna', 'Cavite'],
      });
      expect(lock).toHaveBeenCalledWith(RIDER_COVERAGE_LOCK);
      expect(lock.mock.invocationCallOrder.at(-1)!).toBeLessThan(
        newGaps.mock.invocationCallOrder[0],
      );
    });
  });

  describe('suspending', () => {
    it('refuses without acknowledgement when an area would empty', async () => {
      const rider = await addRider(['Laguna']);
      const conflict = await conflictOf(service.suspendRider(rider.id));
      expect(conflict.areas).toEqual(['Laguna']);
      expect(users.suspendMember).not.toHaveBeenCalled();
    });

    it('goes ahead once the admin acknowledges the gap', async () => {
      const rider = await addRider(['Laguna']);
      await service.suspendRider(rider.id, undefined, true);
      expect(users.suspendMember).toHaveBeenCalledWith(
        rider.profileId,
        undefined,
      );
    });

    it('needs no acknowledgement when the areas stay covered', async () => {
      const rider = await addRider(['Laguna']);
      await addRider(['Laguna']);
      await service.suspendRider(rider.id);
      expect(users.suspendMember).toHaveBeenCalled();
    });
  });
});
