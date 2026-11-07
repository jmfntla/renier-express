import { BadRequestException, Injectable } from '@nestjs/common';
import {
  matchCoverageArea,
  resolveRiderCoverage,
} from '../../common/utils/coverage-zone';
import { ProfileRepository } from '../../repositories/profile.repository';
import { RiderProfileRepository } from '../../repositories/rider-profile.repository';
import { SettingsService } from '../settings/settings.service';

/** Serializes every change that can take a rider out of an area. */
export const RIDER_COVERAGE_LOCK = 'rider-coverage';

export type AreaCoverageStatus = 'covered' | 'no_rider_online' | 'uncovered';

export interface CoverageReport {
  /** True when every bookable area has at least one active rider. */
  isFullyCovered: boolean;
  uncoveredAreas: string[];
  /** Areas with active riders, none of whom are online right now. */
  noRiderOnlineAreas: string[];
  areas: Array<{
    name: string;
    status: AreaCoverageStatus;
    activeRiderCount: number;
    onlineRiderCount: number;
    /** Includes suspended riders, so an edit form can show their areas. */
    riders: Array<{
      id: string;
      fullName: string;
      isActive: boolean;
      isAvailable: boolean;
    }>;
  }>;
  /** Riders with stored entries that match no bookable area. */
  ridersNeedingReview: Array<{
    id: string;
    fullName: string;
    unrecognizedZones: string[];
  }>;
}

type RosterEntry = {
  id: string;
  fullName: string;
  isActive: boolean;
  isAvailable: boolean;
  areaNames: Set<string>;
  unrecognized: string[];
};

/**
 * Answers "does every bookable area still have a rider?".
 *
 * Only an approved, unsuspended rider counts. Being online does not: riders
 * come and go through the day, so an area with nobody online is reported as a
 * warning rather than treated as a gap.
 */
@Injectable()
export class RiderCoverageService {
  constructor(
    private readonly riderProfiles: RiderProfileRepository,
    private readonly profiles: ProfileRepository,
    private readonly settings: SettingsService,
  ) {}

  /**
   * Turns submitted zones into bookable area names, in list order. Place names
   * resolve to their area, so older app versions that still send free text
   * keep working; anything unrecognised is refused instead of being stored.
   */
  normaliseSelection(zones: string[]): string[] {
    const areas = this.settings.getCoverageAreas();
    const entries = zones.map((zone) => zone.trim()).filter(Boolean);
    if (entries.length === 0) {
      throw new BadRequestException('Provide at least one coverage area');
    }
    const selected = new Set<string>();
    for (const entry of entries) {
      const matched = matchCoverageArea(entry, areas);
      if (!matched) {
        throw new BadRequestException(
          `"${entry}" is not a coverage area. Choose from: ${areas
            .map((area) => area.name)
            .join(', ')}.`,
        );
      }
      selected.add(matched);
    }
    return areas.map((area) => area.name).filter((name) => selected.has(name));
  }

  async report(): Promise<CoverageReport> {
    const roster = await this.roster();
    const areas = this.settings.getCoverageAreas().map(({ name }) => {
      const riders = roster
        .filter((rider) => rider.areaNames.has(name))
        .map(({ id, fullName, isActive, isAvailable }) => ({
          id,
          fullName,
          isActive,
          isAvailable,
        }))
        .sort((left, right) => left.fullName.localeCompare(right.fullName));
      const active = riders.filter((rider) => rider.isActive);
      const online = active.filter((rider) => rider.isAvailable);
      const status: AreaCoverageStatus =
        active.length === 0
          ? 'uncovered'
          : online.length === 0
            ? 'no_rider_online'
            : 'covered';
      return {
        name,
        status,
        activeRiderCount: active.length,
        onlineRiderCount: online.length,
        riders,
      };
    });
    const uncoveredAreas = areas
      .filter((area) => area.status === 'uncovered')
      .map((area) => area.name);
    return {
      isFullyCovered: uncoveredAreas.length === 0,
      uncoveredAreas,
      noRiderOnlineAreas: areas
        .filter((area) => area.status === 'no_rider_online')
        .map((area) => area.name),
      areas,
      ridersNeedingReview: roster
        .filter((rider) => rider.unrecognized.length > 0)
        .map((rider) => ({
          id: rider.id,
          fullName: rider.fullName,
          unrecognizedZones: rider.unrecognized,
        })),
    };
  }

  /**
   * Areas a change would newly leave with no active rider. Gaps that already
   * exist are not returned: refusing them would stop an admin from saving the
   * very edits that close the gaps one rider at a time.
   *
   * Callers hold RIDER_COVERAGE_LOCK, or two admins could each remove "the
   * other" rider from an area and both pass this check.
   */
  async newGaps(change: {
    riderId: string;
    coverageZone?: string[];
    suspending?: boolean;
  }): Promise<string[]> {
    const areas = this.settings.getCoverageAreas();
    const roster = await this.roster();
    const after = roster.map((rider) => {
      if (rider.id !== change.riderId) return rider;
      return {
        ...rider,
        isActive: change.suspending ? false : rider.isActive,
        areaNames: change.coverageZone
          ? resolveRiderCoverage(change.coverageZone, areas).areaNames
          : rider.areaNames,
      };
    });
    const hasRider = (entries: RosterEntry[], name: string) =>
      entries.some((rider) => rider.isActive && rider.areaNames.has(name));
    return areas
      .map((area) => area.name)
      .filter((name) => hasRider(roster, name) && !hasRider(after, name));
  }

  private async roster(): Promise<RosterEntry[]> {
    const areas = this.settings.getCoverageAreas();
    const [riders, profiles] = await Promise.all([
      this.riderProfiles.list(),
      this.profiles.list(),
    ]);
    const profileById = new Map(profiles.map((p) => [p.id, p] as const));
    return riders.map((rider) => {
      const profile = profileById.get(rider.profileId);
      return {
        id: rider.id,
        fullName: profile?.fullName ?? 'Rider',
        isActive:
          profile?.isActive === true &&
          !profile.deletedAt &&
          profile.registrationStatus === 'approved',
        isAvailable: rider.isAvailable,
        ...resolveRiderCoverage(rider.coverageZone, areas),
      };
    });
  }
}

/** "Laguna", "Laguna and Cavite", "Laguna, Cavite and Pampanga". */
export function listAreaNames(names: string[]): string {
  if (names.length <= 1) return names.join('');
  return `${names.slice(0, -1).join(', ')} and ${names[names.length - 1]}`;
}
