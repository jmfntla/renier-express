import {
  Injectable,
  InternalServerErrorException,
  NotFoundException,
} from '@nestjs/common';
import { execFileSync } from 'child_process';
import { writeFileSync, unlinkSync } from 'fs';
import { join } from 'path';
import { tmpdir } from 'os';
import { AppStore } from '../../store/app.store';
import { Batch, Stop } from '../../store/types';
import { NotificationService } from '../notification/notification.service';
import { GenerateBatchesDto } from './dto/generate-batches.dto';
import { UpdateBatchDto } from './dto/update-batch.dto';

interface ClusterOutput {
  clusters: Array<{ cluster_id: number; stop_ids: string[] }>;
  noise: string[];
}

@Injectable()
export class BatchService {
  constructor(
    private readonly store: AppStore,
    private readonly notificationService: NotificationService,
  ) {}

  private notifyAssignedRider(batch: Batch): void {
    if (!batch.assignedRiderId) {
      return;
    }

    const riderProfile = this.store.getRiderProfile(batch.assignedRiderId);
    if (!riderProfile) {
      return;
    }

    this.notificationService.notify(
      riderProfile.profileId,
      'Batch assigned',
      `You have been assigned batch ${batch.id} for ${batch.batchDate}.`,
      { batchId: batch.id, batchDate: batch.batchDate },
      true,
    );
  }

  private notifyBatchConfirmed(batch: Batch): void {
    const stops = this.store.listStops().filter((stop) => stop.batchId === batch.id);
    const orderIds = [...new Set(stops.map((stop) => stop.orderId))];

    if (batch.assignedRiderId) {
      const riderProfile = this.store.getRiderProfile(batch.assignedRiderId);
      if (riderProfile) {
        this.notificationService.notify(
          riderProfile.profileId,
          'Batch confirmed',
          `Batch ${batch.id} is confirmed and ready for route optimization.`,
          { batchId: batch.id, batchDate: batch.batchDate },
          true,
        );
      }
    }

    for (const orderId of orderIds) {
      const order = this.store.getOrder(orderId);
      if (!order) {
        continue;
      }

      this.notificationService.notify(
        order.senderId,
        'Order assigned to batch',
        `Order ${order.referenceCode} is now scheduled in batch ${batch.id}.`,
        { orderId: order.id, batchId: batch.id },
      );
    }
  }

  private runCluster(stops: Stop[]): ClusterOutput {
    const inputPath = join(tmpdir(), `renier-batch-${Date.now()}.json`);
    writeFileSync(
      inputPath,
      JSON.stringify({
        stops: stops.map((stop) => ({
          id: stop.id,
          latitude: stop.latitude,
          longitude: stop.longitude,
          type: stop.type,
          time_window: stop.timeWindowPreference ?? null,
          is_priority: stop.isPriority,
        })),
        params: {
          eps_km: this.store.getSystemConfig<number>('dbscan_eps_km', 3),
          min_samples: this.store.getSystemConfig<number>('dbscan_min_samples', 2),
        },
      }),
    );

    try {
      const scriptPath = join(process.cwd(), 'python', 'cluster.py');
      const pythonCommand = process.platform === 'win32' ? 'python' : 'python3';
      const raw = execFileSync(pythonCommand, [scriptPath, '--input', inputPath], {
        encoding: 'utf8',
      });
      return JSON.parse(raw) as ClusterOutput;
    } catch (error) {
      throw new InternalServerErrorException(`DBSCAN failed: ${String(error)}`);
    } finally {
      unlinkSync(inputPath);
    }
  }

  generate(dto: GenerateBatchesDto) {
    const date = dto.date.slice(0, 10);
    const eligibleStops = this.store
      .listStops()
      .filter((stop) => stop.scheduledDate === date && !stop.batchId);

    const createdBatches: Batch[] = [];

    for (const hub of ['bulacan', 'makati'] as const) {
      const hubStops = eligibleStops.filter((stop) => stop.assignedHub === hub);
      if (hubStops.length === 0) {
        continue;
      }

      const clusterOutput = this.runCluster(hubStops);
      for (const cluster of clusterOutput.clusters) {
        const batch = this.store.createBatch({
          batchDate: date,
          assignedHub: hub,
          clusterLabel: cluster.cluster_id,
          isManuallyCreated: false,
          isConfirmed: false,
          isRouteOptimized: false,
          stopCount: cluster.stop_ids.length,
        });
        createdBatches.push(batch);
        for (const stopId of cluster.stop_ids) {
          const stop = this.store.getStop(stopId);
          if (!stop) {
            continue;
          }
          stop.batchId = batch.id;
          this.store.saveStop(stop);
          const order = this.store.getOrder(stop.orderId);
          if (order && order.currentStatus === 'confirmed') {
            this.store.transitionOrder(order.id, 'batched');
          }
        }
      }

      for (const stopId of clusterOutput.noise) {
        const stop = this.store.getStop(stopId);
        if (stop) {
          stop.batchId = undefined;
          this.store.saveStop(stop);
        }
      }
    }

    return {
      date,
      batches: createdBatches,
      unassignedStops: this.store
        .listStops()
        .filter((stop) => stop.scheduledDate === date && !stop.batchId),
    };
  }

  list(date?: string) {
    return this.store
      .listBatches()
      .filter((batch) => !date || batch.batchDate === date.slice(0, 10))
      .map((batch) => ({
        ...batch,
        stops: this.store.listStops().filter((stop) => stop.batchId === batch.id),
      }));
  }

  get(batchId: string) {
    const batch = this.store.getBatch(batchId);
    if (!batch) {
      throw new NotFoundException('Batch not found');
    }

    return {
      ...batch,
      stops: this.store.listStops().filter((stop) => stop.batchId === batch.id),
    };
  }

  update(batchId: string, dto: UpdateBatchDto) {
    const batch = this.store.getBatch(batchId);
    if (!batch) {
      throw new NotFoundException('Batch not found');
    }

    const hadAssignedRiderId = batch.assignedRiderId;
    const wasConfirmed = batch.isConfirmed;

    if (dto.assignedRiderId) {
      batch.assignedRiderId = dto.assignedRiderId;
    }
    if (dto.isConfirmed !== undefined) {
      batch.isConfirmed = dto.isConfirmed;
      const stops = this.store.listStops().filter((stop) => stop.batchId === batch.id);
      for (const stop of stops) {
        const order = this.store.getOrder(stop.orderId);
        if (order && order.currentStatus === 'batched') {
          this.store.transitionOrder(order.id, 'assigned');
        }
      }
    }

    const savedBatch = this.store.saveBatch(batch);

    if (savedBatch.assignedRiderId && savedBatch.assignedRiderId !== hadAssignedRiderId) {
      this.notifyAssignedRider(savedBatch);
    }

    if (!wasConfirmed && savedBatch.isConfirmed) {
      this.notifyBatchConfirmed(savedBatch);
    }

    return savedBatch;
  }
}
