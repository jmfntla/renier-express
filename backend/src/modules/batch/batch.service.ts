import {
  Injectable,
  Logger,
  NotFoundException,
} from '@nestjs/common';
import { execFileSync } from 'child_process';
import { writeFileSync, unlinkSync } from 'fs';
import { join } from 'path';
import { tmpdir } from 'os';
import { getCurrentTestRunId } from '../../common/request-context';
import { BatchRepository } from '../../repositories/batch.repository';
import { OrderStatusHistoryRepository } from '../../repositories/order-status-history.repository';
import { OrderRepository } from '../../repositories/order.repository';
import { ProfileRepository } from '../../repositories/profile.repository';
import { RiderProfileRepository } from '../../repositories/rider-profile.repository';
import { StopRepository } from '../../repositories/stop.repository';
import { AppStore } from '../../store/app.store';
import { Batch, Order, OrderStatus, Profile, RiderProfile, Stop } from '../../store/types';
import { NotificationService } from '../notification/notification.service';
import { GenerateBatchesDto } from './dto/generate-batches.dto';
import { UpdateBatchDto } from './dto/update-batch.dto';

interface ClusterOutput {
  clusters: Array<{ label?: number; cluster_id?: number; stop_ids: string[] }>;
  noise?: string[];
}

@Injectable()
export class BatchService {
  private readonly logger = new Logger(BatchService.name);

  constructor(
    private readonly store: AppStore,
    private readonly batches: BatchRepository,
    private readonly orders: OrderRepository,
    private readonly stops: StopRepository,
    private readonly history: OrderStatusHistoryRepository,
    private readonly riderProfiles: RiderProfileRepository,
    private readonly profiles: ProfileRepository,
    private readonly notificationService: NotificationService,
  ) {}

  private async transitionOrder(
    orderId: string,
    toStatus: OrderStatus,
  ): Promise<void> {
    const order = await this.orders.getById(orderId);
    if (!order) {
      return;
    }
    const fromStatus = order.currentStatus;
    await this.orders.update(orderId, { currentStatus: toStatus });
    await this.history.create({ orderId, fromStatus, toStatus });
  }

  private async notifyAssignedRider(batch: Batch): Promise<void> {
    if (!batch.assignedRiderId) {
      return;
    }

    const riderProfile = await this.riderProfiles.getById(batch.assignedRiderId);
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

  private async notifyBatchConfirmed(batch: Batch): Promise<void> {
    const stops = (await this.stops.list()).filter(
      (stop) => stop.batchId === batch.id,
    );
    const orderIds = [...new Set(stops.map((stop) => stop.orderId))];

    if (batch.assignedRiderId) {
      const riderProfile = await this.riderProfiles.getById(
        batch.assignedRiderId,
      );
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
      const order = await this.orders.getById(orderId);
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

  private haversineKm(lat1: number, lng1: number, lat2: number, lng2: number): number {
    const R = 6371;
    const dLat = ((lat2 - lat1) * Math.PI) / 180;
    const dLng = ((lng2 - lng1) * Math.PI) / 180;
    const a =
      Math.sin(dLat / 2) ** 2 +
      Math.cos((lat1 * Math.PI) / 180) *
        Math.cos((lat2 * Math.PI) / 180) *
        Math.sin(dLng / 2) ** 2;
    return R * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
  }

  private runClusterFallback(stops: Stop[]): ClusterOutput {
    const eps = this.store.getSystemConfig<number>('dbscan_eps_km', 3);
    const minSamples = this.store.getSystemConfig<number>('dbscan_min_samples', 2);
    const maxStops = this.store.getSystemConfig<number>('max_stops_per_batch', 25);
    const n = stops.length;

    const UNVISITED = -2;
    const NOISE = -1;
    const labels = new Array<number>(n).fill(UNVISITED);
    let clusterCount = 0;

    const getNeighbors = (idx: number): number[] => {
      const result: number[] = [];
      for (let i = 0; i < n; i++) {
        if (i === idx) continue;
        const d = this.haversineKm(
          stops[idx].latitude,
          stops[idx].longitude,
          stops[i].latitude,
          stops[i].longitude,
        );
        if (d <= eps) result.push(i);
      }
      return result;
    };

    for (let i = 0; i < n; i++) {
      if (labels[i] !== UNVISITED) continue;
      const neighs = getNeighbors(i);
      if (neighs.length < minSamples - 1) {
        labels[i] = NOISE;
        continue;
      }
      labels[i] = clusterCount;
      const queue = [...neighs];
      while (queue.length > 0) {
        const q = queue.shift()!;
        if (labels[q] === NOISE) labels[q] = clusterCount;
        if (labels[q] !== UNVISITED) continue;
        labels[q] = clusterCount;
        const qNeighs = getNeighbors(q);
        if (qNeighs.length >= minSamples - 1) queue.push(...qNeighs);
      }
      clusterCount++;
    }

    const clusterMap = new Map<number, string[]>();
    const noiseIds: string[] = [];
    for (let i = 0; i < n; i++) {
      if (labels[i] === NOISE) {
        noiseIds.push(stops[i].id);
      } else {
        const existing = clusterMap.get(labels[i]) ?? [];
        existing.push(stops[i].id);
        clusterMap.set(labels[i], existing);
      }
    }

    // Force noise stops into their own cluster if nothing else was formed
    if (clusterMap.size === 0 && noiseIds.length > 0) {
      return { clusters: [{ label: 0, stop_ids: noiseIds }] };
    }

    const clusters: Array<{ label: number; stop_ids: string[] }> = [];
    let nextLabel = 0;
    for (const stopIds of clusterMap.values()) {
      for (let i = 0; i < stopIds.length; i += maxStops) {
        clusters.push({ label: nextLabel++, stop_ids: stopIds.slice(i, i + maxStops) });
      }
    }

    return { clusters, noise: noiseIds };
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
          min_stops_per_batch: this.store.getSystemConfig<number>(
            'min_stops_per_batch',
            2,
          ),
          max_stops_per_batch: this.store.getSystemConfig<number>(
            'max_stops_per_batch',
            25,
          ),
        },
      }),
    );

    try {
      const scriptPath = join(process.cwd(), 'python', 'cluster.py');
      const pythonCommand = process.platform === 'win32' ? 'python' : 'python3';
      const raw = execFileSync(pythonCommand, [scriptPath, '--input', inputPath], {
        encoding: 'utf8',
        timeout: 30_000,
      });
      return JSON.parse(raw) as ClusterOutput;
    } catch (error) {
      this.logger.warn(`Python DBSCAN unavailable, using JS fallback: ${String(error)}`);
      return this.runClusterFallback(stops);
    } finally {
      try { unlinkSync(inputPath); } catch { /* ignore cleanup errors */ }
    }
  }

  async generate(dto: GenerateBatchesDto) {
    const date = dto.date.slice(0, 10);
    const currentTestRunId = getCurrentTestRunId();
    const allStops = await this.stops.list();
    const eligibleStops = allStops.filter(
      (stop) =>
        stop.scheduledDate === date &&
        !stop.batchId &&
        (currentTestRunId
          ? stop.testRunId === currentTestRunId
          : !stop.testRunId),
    );

    const createdBatches: Batch[] = [];

    for (const hub of ['bulacan', 'makati'] as const) {
      const hubStops = eligibleStops.filter((stop) => stop.assignedHub === hub);
      if (hubStops.length === 0) {
        continue;
      }

      const clusterOutput = this.runCluster(hubStops);
      for (const cluster of clusterOutput.clusters) {
        const label = cluster.label ?? cluster.cluster_id ?? -1;
        if (label === -1) {
          for (const stopId of cluster.stop_ids) {
            const stop = await this.stops.getById(stopId);
            if (stop) {
              await this.stops.update(stop.id, { batchId: null });
            }
          }
          continue;
        }

        const batch = await this.batches.create({
          batchDate: date,
          assignedHub: hub,
          clusterLabel: label,
          isManuallyCreated: false,
          isConfirmed: false,
          isRouteOptimized: false,
          stopCount: cluster.stop_ids.length,
        });
        createdBatches.push(batch);
        for (const stopId of cluster.stop_ids) {
          const stop = await this.stops.getById(stopId);
          if (!stop) {
            continue;
          }
          await this.stops.update(stop.id, { batchId: batch.id });
          const order = await this.orders.getById(stop.orderId);
          if (order && order.currentStatus === 'confirmed') {
            await this.transitionOrder(order.id, 'batched');
          }
        }
      }

      for (const stopId of clusterOutput.noise ?? []) {
        const stop = await this.stops.getById(stopId);
        if (stop) {
          await this.stops.update(stop.id, { batchId: null });
        }
      }
    }

    const refreshed = await this.stops.list();
    return {
      date,
      batches: createdBatches,
      unassignedStops: refreshed.filter(
        (stop) => stop.scheduledDate === date && !stop.batchId,
      ),
    };
  }

  async list(date?: string) {
    const batches = date
      ? await this.batches.listForDate(date.slice(0, 10))
      : await this.batches.list();
    const [allStops, allOrders, riderProfiles, profiles] = await Promise.all([
      this.stops.list(),
      this.orders.list(),
      this.riderProfiles.list(),
      this.profiles.list(),
    ]);
    const orderById = new Map(allOrders.map((order) => [order.id, order] as const));
    const riderById = new Map(
      riderProfiles.map((rider) => [rider.id, rider] as const),
    );
    const profileById = new Map(
      profiles.map((profile) => [profile.id, profile] as const),
    );
    return batches.map((batch) => ({
      ...this.toBatchListItem(
        batch,
        allStops.filter((stop) => stop.batchId === batch.id),
        orderById,
        riderById,
        profileById,
      ),
    }));
  }

  async get(batchId: string) {
    const batch = await this.batches.getById(batchId);
    if (!batch) {
      throw new NotFoundException('Batch not found');
    }

    const allStops = await this.stops.list();
    return {
      ...batch,
      stops: allStops.filter((stop) => stop.batchId === batch.id),
    };
  }

  async update(batchId: string, dto: UpdateBatchDto) {
    const batch = await this.batches.getById(batchId);
    if (!batch) {
      throw new NotFoundException('Batch not found');
    }

    const hadAssignedRiderId = batch.assignedRiderId;
    const wasConfirmed = batch.isConfirmed;

    const patch: {
      assignedRiderId?: string;
      isConfirmed?: boolean;
    } = {};
    if (dto.assignedRiderId) {
      patch.assignedRiderId = dto.assignedRiderId;
    }
    if (dto.isConfirmed !== undefined) {
      patch.isConfirmed = dto.isConfirmed;
    }

    const savedBatch = await this.batches.update(batch.id, patch);

    if (dto.isConfirmed) {
      const allStops = await this.stops.list();
      const stops = allStops.filter((stop) => stop.batchId === batch.id);
      for (const stop of stops) {
        const order = await this.orders.getById(stop.orderId);
        if (order && order.currentStatus === 'batched') {
          await this.transitionOrder(order.id, 'assigned');
        }
      }
    }

    if (
      savedBatch.assignedRiderId &&
      savedBatch.assignedRiderId !== hadAssignedRiderId
    ) {
      await this.notifyAssignedRider(savedBatch);
    }

    if (!wasConfirmed && savedBatch.isConfirmed) {
      await this.notifyBatchConfirmed(savedBatch);
    }

    return savedBatch;
  }

  private toBatchListItem(
    batch: Batch,
    stops: Stop[],
    orderById: Map<string, Order>,
    riderById: Map<string, RiderProfile>,
    profileById: Map<string, Profile>,
  ) {
    const deliveryStops = stops.filter((stop) => stop.type === 'delivery');
    const relatedOrders = deliveryStops
      .map((stop) => orderById.get(stop.orderId))
      .filter((order): order is Order => order != null);
    const rider = batch.assignedRiderId
      ? riderById.get(batch.assignedRiderId)
      : undefined;
    const riderProfile = rider ? profileById.get(rider.profileId) : undefined;

    let statusLabel = 'Draft';
    if (
      deliveryStops.length > 0 &&
      deliveryStops.every((stop) => stop.isCompleted)
    ) {
      statusLabel = 'Completed';
    } else if (
      relatedOrders.some((order) =>
        ['picked_up', 'in_transit', 'arrived_at_hub', 'out_for_delivery'].includes(
          order.currentStatus,
        ),
      )
    ) {
      statusLabel = 'Active';
    } else if (batch.assignedRiderId || batch.isConfirmed) {
      statusLabel = 'Assigned';
    }

    return {
      ...batch,
      stops,
      statusLabel,
      deliveryCount: deliveryStops.length,
      assignedRiderName: riderProfile?.fullName,
    };
  }
}
