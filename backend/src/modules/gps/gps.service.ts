import { Injectable, NotFoundException } from '@nestjs/common';
import { RiderLocationRepository } from '../../repositories/rider-location.repository';
import { RiderProfileRepository } from '../../repositories/rider-profile.repository';
import { Profile, RiderLocation } from '../../store/types';
import { RecordLocationDto } from './dto/record-location.dto';

@Injectable()
export class GpsService {
  constructor(
    private readonly locations: RiderLocationRepository,
    private readonly riderProfiles: RiderProfileRepository,
  ) {}

  async recordLocation(
    user: Profile,
    dto: RecordLocationDto,
  ): Promise<RiderLocation> {
    const rider = await this.riderProfiles.getByProfileId(user.id);
    if (!rider) {
      throw new NotFoundException('Rider profile not found');
    }

    return this.locations.create({
      riderId: rider.id,
      latitude: dto.lat,
      longitude: dto.lng,
      accuracy: dto.accuracy,
      heading: dto.heading,
      speed: dto.speed,
      recordedAt: dto.recordedAt ?? new Date().toISOString(),
    });
  }

  async getLatest(riderId: string): Promise<RiderLocation | undefined> {
    return this.locations.getLatest(riderId);
  }
}
