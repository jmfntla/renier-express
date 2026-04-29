import {
  Injectable,
  InternalServerErrorException,
  NotFoundException,
} from '@nestjs/common';
import { execFileSync } from 'child_process';
import { writeFileSync, unlinkSync } from 'fs';
import { join } from 'path';
import { tmpdir } from 'os';
import { haversineKm } from '../../common/utils/haversine';
import { BatchRepository } from '../../repositories/batch.repository';
import { OrderRepository } from '../../repositories/order.repository';
import { RiderProfileRepository } from '../../repositories/rider-profile.repository';
import { StopRepository } from '../../repositories/stop.repository';
import { Profile, Stop } from '../../store/types';
import { NotificationService } from '../notification/notification.service';

@Injectable()
export class RouteService {
  constructor(
    private readonly batches: BatchRepository,
    private readonly orders: OrderRepository,
    private readonly stops: StopRepository,
    private readonly riderProfiles: RiderProfileRepository,
    private readonly notificationService: NotificationService,
  ) {}

  private buildMatrix(stops: Stop[], depot: { latitude: number; longitude: number }) {
    const points = [depot, ...stops.map((stop) => ({ latitude: stop.latitude, longitude: stop.longitude }))];
    return points.map((from) =>
      points.map((to) => Math.round(haversineKm(from.latitude, from.longitude, to.latitude, to.longitude) * 1000)),
    );
  }

  async optimize(batchId: string) {
    const batch = await this.batches.getById(batchId);
    if (!batch) {
      throw new NotFoundException('Batch not found');
    }

    const stops = (await this.stops.list()).filter(
      (stop) => stop.batchId === batch.id,
    );
    const depot =
      batch.assignedHub === 'bulacan'
        ? { latitude: 14.7946, longitude: 120.8799, label: 'Bulacan Hub' }
        : { latitude: 14.5547, longitude: 121.0244, label: 'Makati Hub' };

    const inputPath = join(tmpdir(), `renier-route-${Date.now()}.json`);
    writeFileSync(
      inputPath,
      JSON.stringify({
        depot,
        stops: stops.map((stop) => ({
          id: stop.id,
          latitude: stop.latitude,
          longitude: stop.longitude,
          address: stop.address,
        })),
        distance_matrix: this.buildMatrix(stops, depot),
      }),
    );

    try {
      const scriptPath = join(process.cwd(), 'python', 'optimize.py');
      const pythonCommand = process.platform === 'win32' ? 'python' : 'python3';
      const raw = execFileSync(pythonCommand, [scriptPath, '--input', inputPath], {
        encoding: 'utf8',
      });
      const output = JSON.parse(raw) as { ordered_stop_ids: string[] };
      for (let index = 0; index < output.ordered_stop_ids.length; index += 1) {
        await this.stops.update(output.ordered_stop_ids[index], {
          routeSequenceIndex: index,
        });
      }
      await this.batches.update(batch.id, { isRouteOptimized: true });

      if (batch.assignedRiderId) {
        const riderProfile = await this.riderProfiles.getById(
          batch.assignedRiderId,
        );
        if (riderProfile) {
          this.notificationService.notify(
            riderProfile.profileId,
            'Route optimized',
            `Your route for batch ${batch.id} is ready.`,
            { batchId: batch.id, orderedStopIds: output.ordered_stop_ids },
            true,
          );
        }
      }

      for (const orderId of [...new Set(stops.map((stop) => stop.orderId))]) {
        const order = await this.orders.getById(orderId);
        if (!order) {
          continue;
        }

        this.notificationService.notify(
          order.senderId,
          'Route scheduled',
          `Order ${order.referenceCode} is on an optimized route for ${batch.batchDate}.`,
          { orderId: order.id, batchId: batch.id },
        );
      }

      return {
        batchId,
        orderedStopIds: output.ordered_stop_ids,
      };
    } catch (error) {
      throw new InternalServerErrorException(`Route optimization failed: ${String(error)}`);
    } finally {
      unlinkSync(inputPath);
    }
  }

  async riderToday(user: Profile) {
    const rider = await this.riderProfiles.getByProfileId(user.id);
    if (!rider) {
      throw new NotFoundException('Rider profile not found');
    }

    const today = new Date().toISOString().slice(0, 10);
    const batches = await this.batches.listForRider(rider.id, today);
    const allStops = await this.stops.list();

    return batches.map((batch) => ({
      ...batch,
      stops: allStops
        .filter((stop) => stop.batchId === batch.id)
        .sort((a, b) => (a.routeSequenceIndex ?? 999) - (b.routeSequenceIndex ?? 999)),
    }));
  }
}
