import {
  BadRequestException,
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
import { Batch, HubId, Order, OrderStatus, Profile, RiderProfile, Stop } from '../../store/types';
import { NotificationService } from '../notification/notification.service';
import { RouteService } from '../route/route.service';
import { GenerateBatchesDto } from './dto/generate-batches.dto';
import { MergeBatchesDto } from './dto/merge-batches.dto';
import { MoveStopDto } from './dto/move-stop.dto';
import { SplitBatchDto } from './dto/split-batch.dto';
import { UpdateBatchDto } from './dto/update-batch.dto';

interface ClusterOutput {
  clusters: Array<{ label?: number; cluster_id?: number; stop_ids: string[] }>;
  noise?: string[];
}

@Injectable()
export class BatchService {
  private readonly logger = new Logger(BatchService.name);

  private static batchCodeFor(batch: Batch): string {
    const datePart = batch.batchDate.replace(/-/g, '').slice(0, 8);
    const hubPart = batch.assignedHub === 'makati' ? 'MKT' : 'BUL';
    const seqPart = String(batch.clusterLabel + 1).padStart(2, '0');
    return `RE-${datePart}-${hubPart}-${seqPart}`;
  }

  constructor(
    private readonly store: AppStore,
    private readonly batches: BatchRepository,
    private readonly orders: OrderRepository,
    private readonly stops: StopRepository,
    private readonly history: OrderStatusHistoryRepository,
    private readonly riderProfiles: RiderProfileRepository,
    private readonly profiles: ProfileRepository,
    private readonly notificationService: NotificationService,
    private readonly routeService: RouteService,
  ) {}

  private async transitionOrder(
    orderId: string,
    toStatus: OrderStatus,
  ): Promise<void> {
    const order = await this.orders.getById(orderId);
    if (!order || order.currentStatus === toStatus) {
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
      `You have been assigned batch ${BatchService.batchCodeFor(batch)} for ${batch.batchDate}.`,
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
          `Batch ${BatchService.batchCodeFor(batch)} is confirmed and ready for route optimization.`,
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
        `Order ${order.referenceCode} is now scheduled in batch ${BatchService.batchCodeFor(batch)}.`,
        { orderId: order.id, batchId: batch.id },
      );
    }
  }

  private async notifyBatchDeleted(batch: Batch): Promise<void> {
    if (!batch.assignedRiderId) {
      return;
    }

    const riderProfile = await this.riderProfiles.getById(batch.assignedRiderId);
    if (!riderProfile) {
      return;
    }

    this.notificationService.notify(
      riderProfile.profileId,
      'Batch removed',
      `Batch ${BatchService.batchCodeFor(batch)} for ${batch.batchDate} has been removed.`,
      { batchId: batch.id, batchDate: batch.batchDate },
      true,
    );
  }

  private async requireBatch(batchId: string): Promise<Batch> {
    const batch = await this.batches.getById(batchId);
    if (!batch) {
      throw new NotFoundException('Batch not found');
    }
    return batch;
  }

  private async requireEditableBatch(batchId: string): Promise<Batch> {
    const batch = await this.requireBatch(batchId);
    if (batch.isConfirmed) {
      throw new BadRequestException(
        'Only unconfirmed batches can be edited in this workflow.',
      );
    }
    return batch;
  }

  private async refreshBatchStopCount(batchId: string): Promise<Batch> {
    const batch = await this.requireBatch(batchId);
    const stopCount = (await this.stops.list()).filter(
      (stop) => stop.batchId === batch.id,
    ).length;

    return this.batches.update(batch.id, {
      stopCount,
      isConfirmed: false,
      isRouteOptimized: false,
    });
  }

  private async nextClusterLabel(batch: Batch): Promise<number> {
    const siblings = await this.batches.listForDate(batch.batchDate);
    const labels = siblings
      .filter((item) => item.assignedHub === batch.assignedHub)
      .map((item) => item.clusterLabel)
      .filter((value) => Number.isFinite(value));

    return labels.length == 0 ? 0 : Math.max(...labels) + 1;
  }

  private async syncDraftOrderStatuses(
    date: string,
    orderIds: Iterable<string>,
  ): Promise<void> {
    const ids = [...new Set(orderIds)];
    if (ids.length == 0) {
      return;
    }

    const allStops = await this.stops.list();
    await Promise.all(
      ids.map(async (orderId) => {
        const order = await this.orders.getById(orderId);
        if (!order) {
          return;
        }

        const scheduledStops = allStops.filter(
          (stop) => stop.orderId === orderId && stop.scheduledDate === date,
        );
        const hasBatchedStop = scheduledStops.some((stop) => stop.batchId);

        if (hasBatchedStop && order.currentStatus === 'confirmed') {
          await this.transitionOrder(order.id, 'batched');
        } else if (!hasBatchedStop && order.currentStatus === 'batched') {
          await this.transitionOrder(order.id, 'confirmed');
        }
      }),
    );
  }

  private async clearDraftBatchesForDate(date: string): Promise<void> {
    const batches = (await this.batches.listForDate(date)).filter(
      (batch) => !batch.isConfirmed,
    );
    if (batches.length === 0) {
      return;
    }

    const allStops = await this.stops.list();
    const touchedOrderIds = new Set<string>();

    await Promise.all(
      batches.map(async (batch) => {
        const batchStops = allStops.filter((item) => item.batchId === batch.id);
        for (const stop of batchStops) {
          touchedOrderIds.add(stop.orderId);
        }
        await Promise.all(
          batchStops.map((stop) =>
            this.stops.update(stop.id, { batchId: null, routeSequenceIndex: null }),
          ),
        );
        await this.batches.delete(batch.id);
      }),
    );

    await this.syncDraftOrderStatuses(date, touchedOrderIds);
  }

  private async buildBatchDetail(batch: Batch) {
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
    const rider = batch.assignedRiderId
      ? riderById.get(batch.assignedRiderId)
      : undefined;
    const riderProfile = rider ? profileById.get(rider.profileId) : undefined;

    const stops = allStops
      .filter((stop) => stop.batchId === batch.id)
      .sort((left, right) => {
        const finalLeft = left.routeSequenceIndex ?? 999;
        const finalRight = right.routeSequenceIndex ?? 999;
        if (finalLeft != finalRight) {
          return finalLeft - finalRight;
        }
        return left.createdAt.localeCompare(right.createdAt);
      })
      .map((stop) => {
        const order = orderById.get(stop.orderId);
        return {
          ...stop,
          referenceCode: order?.referenceCode,
          recipientName: order?.recipientName,
          currentStatus: order?.currentStatus,
          pickupAddress: order?.pickupAddress,
          dropoffAddress: order?.dropoffAddress,
          itemDescription: order?.itemDescription,
          preferredPickupDate: order?.preferredPickupDate,
          preferredDeliveryDate: order?.preferredDeliveryDate,
          timeWindowPreference:
            stop.timeWindowPreference ?? order?.timeWindowPreference,
        };
      });

    return {
      ...batch,
      batchCode: BatchService.batchCodeFor(batch),
      assignedRiderName: riderProfile?.fullName,
      assignedRiderCoverageZone: rider?.coverageZone ?? [],
      canEdit: !batch.isConfirmed,
      stops,
    };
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

  private riderHubScore(rider: RiderProfile, hub: HubId): number {
    const zones = rider.coverageZone.map((z) => z.toLowerCase()).join(' ');
    if (hub === 'makati') {
      if (
        zones.includes('makati') ||
        zones.includes('bgc') ||
        zones.includes('taguig') ||
        zones.includes('bonifacio')
      ) {
        return 3;
      }
      if (
        zones.includes('south') ||
        zones.includes('manila') ||
        zones.includes('pasay') ||
        zones.includes('paranaque') ||
        zones.includes('muntinlupa') ||
        zones.includes('las pinas') ||
        zones.includes('mandaluyong') ||
        zones.includes('pasig') ||
        zones.includes('san juan') ||
        zones.includes('pateros') ||
        zones.includes('marikina')
      ) {
        return 2;
      }
      if (zones.includes('quezon') || zones.includes('caloocan')) {
        return 1;
      }
      return 0;
    } else {
      if (zones.includes('bulacan')) return 3;
      if (
        zones.includes('north') ||
        zones.includes('pampanga') ||
        zones.includes('nueva ecija') ||
        zones.includes('caloocan') ||
        zones.includes('valenzuela') ||
        zones.includes('malabon') ||
        zones.includes('navotas')
      ) {
        return 2;
      }
      return 0;
    }
  }

  private mergeNoiseIntoNearestCluster(
    clusterOutput: ClusterOutput,
    hubStops: Stop[],
  ): Array<{ label: number; stop_ids: string[] }> {
    const validClusters = clusterOutput.clusters
      .filter((c) => (c.label ?? c.cluster_id ?? -1) !== -1 && c.stop_ids.length > 0)
      .map((c, idx) => ({
        label: c.label ?? c.cluster_id ?? idx,
        stop_ids: [...c.stop_ids],
      }));

    const noiseIds = clusterOutput.noise ?? [];

    if (noiseIds.length === 0) {
      return validClusters;
    }
    if (validClusters.length === 0) {
      return [{ label: 0, stop_ids: noiseIds }];
    }

    const stopById = new Map(hubStops.map((s) => [s.id, s]));
    const centroids = validClusters.map((c) => {
      const stops = c.stop_ids.map((id) => stopById.get(id)).filter((s): s is Stop => s != null);
      const lat = stops.reduce((sum, s) => sum + s.latitude, 0) / stops.length;
      const lng = stops.reduce((sum, s) => sum + s.longitude, 0) / stops.length;
      return { label: c.label, lat, lng, stop_ids: c.stop_ids };
    });

    for (const noiseId of noiseIds) {
      const noiseStop = stopById.get(noiseId);
      if (!noiseStop) continue;
      let nearestIdx = 0;
      let nearestDist = Number.POSITIVE_INFINITY;
      for (let i = 0; i < centroids.length; i++) {
        const dist = this.haversineKm(
          noiseStop.latitude, noiseStop.longitude,
          centroids[i].lat, centroids[i].lng,
        );
        if (dist < nearestDist) {
          nearestDist = dist;
          nearestIdx = i;
        }
      }
      centroids[nearestIdx].stop_ids.push(noiseId);
    }

    return centroids.map((c) => ({ label: c.label, stop_ids: c.stop_ids }));
  }

  private riderClusterScore(rider: RiderProfile, centroidLat: number, centroidLng: number): number {
    const zones = rider.coverageZone.map((z) => z.toLowerCase()).join(' ');

    // Very north / Bulacan (lat > 14.78): Bulacan, Pampanga, Nueva Ecija
    if (centroidLat > 14.78) {
      if (zones.includes('bulacan') || zones.includes('pampanga') || zones.includes('nueva ecija')) return 5;
      if (zones.includes('north') || zones.includes('caloocan') || zones.includes('valenzuela') || zones.includes('malabon') || zones.includes('navotas')) return 3;
      return 0;
    }

    // Northern Metro Manila (14.68 < lat ≤ 14.78): Caloocan, Malabon, Navotas, Valenzuela, QC north
    if (centroidLat > 14.68) {
      if (zones.includes('north') || zones.includes('caloocan') || zones.includes('valenzuela') || zones.includes('malabon') || zones.includes('navotas') || zones.includes('quezon')) return 5;
      if (zones.includes('manila')) return 2;
      return 0;
    }

    // Central Metro Manila (14.57 < lat ≤ 14.68): QC south, Marikina, Pasig, Mandaluyong, San Juan, Manila City
    if (centroidLat > 14.57) {
      if (zones.includes('pasig') || zones.includes('mandaluyong') || zones.includes('san juan') || zones.includes('marikina') || zones.includes('quezon')) return 5;
      if (zones.includes('north') || zones.includes('manila')) return 2;
      if (zones.includes('makati') || zones.includes('south')) return 1;
      return 0;
    }

    // Southern Metro Manila (lat ≤ 14.57): Makati, BGC/Taguig, Pasay, Paranaque, Muntinlupa, Las Pinas
    if (zones.includes('paranaque') || zones.includes('muntinlupa') || zones.includes('las pinas') || zones.includes('pasay') || zones.includes('pateros')) return 5;
    if (zones.includes('makati') || zones.includes('bgc') || zones.includes('taguig') || zones.includes('bonifacio')) return 4;
    if (zones.includes('south') || zones.includes('manila')) return 2;
    return 0;
  }

  private assignClustersToRiders(
    clusters: Array<{ label: number; stop_ids: string[]; centroidLat: number; centroidLng: number }>,
    riders: RiderProfile[],
  ): Map<number, string | null> {
    const result = new Map<number, string | null>();
    if (riders.length === 0) {
      for (const c of clusters) result.set(c.label, null);
      return result;
    }

    const riderBatchCount = new Map<string, number>();
    for (const rider of riders) riderBatchCount.set(rider.id, 0);

    for (const cluster of clusters) {
      const scored = riders.map((rider) => ({
        riderId: rider.id,
        score: this.riderClusterScore(rider, cluster.centroidLat, cluster.centroidLng) * 10 - (riderBatchCount.get(rider.id) ?? 0),
      }));
      scored.sort((a, b) => b.score - a.score);

      const bestRiderId = scored[0].riderId;
      result.set(cluster.label, bestRiderId);
      riderBatchCount.set(bestRiderId, (riderBatchCount.get(bestRiderId) ?? 0) + 1);
    }

    return result;
  }

  private groupClustersByRider(
    clusters: Array<{ label: number; stop_ids: string[] }>,
    riderAssignments: Map<number, string | null>,
  ): Map<string | null, string[]> {
    const groups = new Map<string | null, string[]>();
    for (const cluster of clusters) {
      const riderId = riderAssignments.get(cluster.label) ?? null;
      const existing = groups.get(riderId) ?? [];
      existing.push(...cluster.stop_ids);
      groups.set(riderId, existing);
    }
    return groups;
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
        shell: process.platform === 'win32',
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
    await this.clearDraftBatchesForDate(date);

    const currentTestRunId = getCurrentTestRunId();
    const [allStops, allOrders, allRiderProfiles] = await Promise.all([
      this.stops.list(),
      this.orders.list(),
      this.riderProfiles.list(),
    ]);

    const orderById = new Map(allOrders.map((order) => [order.id, order] as const));
    const availableRiders = allRiderProfiles.filter((r) => r.isAvailable);

    const eligibleStops = allStops.filter(
      (stop) =>
        stop.scheduledDate === date &&
        !stop.batchId &&
        (currentTestRunId
          ? stop.testRunId === currentTestRunId
          : !stop.testRunId),
    );

    const createdBatches: Batch[] = [];
    const touchedOrderIds = new Set<string>();
    const maxStopsPerBatch = this.store.getSystemConfig<number>('max_stops_per_batch', 25);

    for (const hub of ['bulacan', 'makati'] as const) {
      const hubStops = eligibleStops.filter((stop) => stop.assignedHub === hub);
      if (hubStops.length === 0) {
        continue;
      }

      // Riders covering this hub; fall back to any available rider so stops don't pile up unassigned
      const hubRiders = availableRiders.filter((r) => this.riderHubScore(r, hub) > 0);
      const effectiveRiders = hubRiders.length > 0 ? hubRiders : availableRiders;

      const clusterOutput = this.runCluster(hubStops);

      // Merge DBSCAN noise into nearest geographic cluster so outliers are included
      const enrichedClusters = this.mergeNoiseIntoNearestCluster(clusterOutput, hubStops);
      if (enrichedClusters.length === 0) {
        continue;
      }

      // Compute cluster centroids for coordinate-based rider scoring
      const stopById = new Map(hubStops.map((s) => [s.id, s]));
      const clustersWithCentroid = enrichedClusters.map((cluster) => {
        const clusterStops = cluster.stop_ids
          .map((id) => stopById.get(id))
          .filter((s): s is Stop => s != null);
        const centroidLat = clusterStops.length > 0
          ? clusterStops.reduce((sum, s) => sum + s.latitude, 0) / clusterStops.length
          : hubStops.reduce((sum, s) => sum + s.latitude, 0) / hubStops.length;
        const centroidLng = clusterStops.length > 0
          ? clusterStops.reduce((sum, s) => sum + s.longitude, 0) / clusterStops.length
          : hubStops.reduce((sum, s) => sum + s.longitude, 0) / hubStops.length;
        return { ...cluster, centroidLat, centroidLng };
      });

      // Assign each cluster to the best-fit available rider (coordinate score + load balance)
      const riderAssignments = this.assignClustersToRiders(clustersWithCentroid, effectiveRiders);

      // Merge all clusters assigned to the same rider into one batch so we get ≤ N batches per hub
      const batchGroups = this.groupClustersByRider(clustersWithCentroid, riderAssignments);

      let labelOffset = createdBatches.length;
      for (const [riderId, stopIds] of batchGroups) {
        // Respect max-stops-per-batch by chunking large rider groups
        for (let i = 0; i < stopIds.length; i += maxStopsPerBatch) {
          const chunk = stopIds.slice(i, i + maxStopsPerBatch);

          const batch = await this.batches.create({
            batchDate: date,
            assignedHub: hub,
            clusterLabel: labelOffset++,
            isManuallyCreated: false,
            isConfirmed: false,
            isRouteOptimized: false,
            stopCount: chunk.length,
            ...(riderId ? { assignedRiderId: riderId } : {}),
          });
          createdBatches.push(batch);

          // Parallelize per-stop DB writes — avoids N serial round-trips to Supabase
          await Promise.all(
            chunk.map(async (stopId) => {
              const stop = allStops.find((s) => s.id === stopId);
              if (!stop) return;
              touchedOrderIds.add(stop.orderId);
              await this.stops.update(stop.id, { batchId: batch.id, routeSequenceIndex: null });
            }),
          );
        }
      }
    }

    await this.syncDraftOrderStatuses(date, touchedOrderIds);

    // Seed draft route previews in parallel (each may spawn a Python subprocess)
    await Promise.all(
      createdBatches.map(async (batch) => {
        try {
          await this.routeService.seedDraftRoute(batch);
        } catch (error) {
          this.logger.warn(
            `Unable to seed draft route preview for batch ${batch.id}: ${String(error)}`,
          );
        }
      }),
    );

    const refreshedStops = await this.stops.list();
    const unassignedStops = refreshedStops.filter(
      (stop) =>
        stop.scheduledDate === date &&
        !stop.batchId &&
        (currentTestRunId ? stop.testRunId === currentTestRunId : !stop.testRunId),
    );

    // Enrich unassigned stops with order data so the admin can identify and manually assign them
    const enrichedUnassigned = unassignedStops.map((stop) => {
      const order = orderById.get(stop.orderId);
      return {
        ...stop,
        referenceCode: order?.referenceCode,
        recipientName: order?.recipientName,
        pickupAddress: order?.pickupAddress,
        dropoffAddress: order?.dropoffAddress,
        itemDescription: order?.itemDescription,
      };
    });

    return {
      date,
      batches: createdBatches.map((b) => ({ ...b, batchCode: BatchService.batchCodeFor(b) })),
      unassignedStops: enrichedUnassigned,
    };
  }

  async discardDrafts(dto: GenerateBatchesDto) {
    const date = dto.date.slice(0, 10);
    const draftBatches = (await this.batches.listForDate(date)).filter(
      (batch) => !batch.isConfirmed,
    );
    const deletedBatchIds = draftBatches.map((batch) => batch.id);

    await this.clearDraftBatchesForDate(date);

    return {
      date,
      deletedBatchIds,
      deletedBatchCount: deletedBatchIds.length,
    };
  }

  async previewSummary(dateValue: string) {
    const date = dateValue.slice(0, 10);
    const currentTestRunId = getCurrentTestRunId();
    const stops = (await this.stops.list()).filter(
      (stop) =>
        stop.scheduledDate === date &&
        !stop.batchId &&
        (currentTestRunId
          ? stop.testRunId === currentTestRunId
          : !stop.testRunId),
    );

    return {
      date,
      stopCount: stops.length,
      pickupCount: stops.filter((stop) => stop.type === 'pickup').length,
      deliveryCount: stops.filter((stop) => stop.type === 'delivery').length,
      orderCount: new Set(stops.map((stop) => stop.orderId)).size,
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
    const batch = await this.requireBatch(batchId);
    return this.buildBatchDetail(batch);
  }

  async eligibleStops(batchId: string) {
    const batch = await this.requireEditableBatch(batchId);
    const [allStops, allOrders] = await Promise.all([
      this.stops.list(),
      this.orders.list(),
    ]);
    const orderById = new Map(allOrders.map((order) => [order.id, order] as const));

    return allStops
      .filter(
        (stop) =>
          stop.scheduledDate === batch.batchDate &&
          stop.assignedHub === batch.assignedHub &&
          !stop.batchId,
      )
      .map((stop) => {
        const order = orderById.get(stop.orderId);
        return {
          ...stop,
          referenceCode: order?.referenceCode,
          recipientName: order?.recipientName,
          currentStatus: order?.currentStatus,
          pickupAddress: order?.pickupAddress,
          dropoffAddress: order?.dropoffAddress,
          itemDescription: order?.itemDescription,
          timeWindowPreference:
            stop.timeWindowPreference ?? order?.timeWindowPreference,
        };
      })
      .sort((left, right) =>
        (left.referenceCode ?? left.id).localeCompare(
          right.referenceCode ?? right.id,
        ),
      );
  }

  async update(batchId: string, dto: UpdateBatchDto) {
    const batch = await this.requireBatch(batchId);
    const hadAssignedRiderId = batch.assignedRiderId;
    const wasConfirmed = batch.isConfirmed;

    if (dto.isConfirmed && !dto.assignedRiderId && !batch.assignedRiderId) {
      throw new BadRequestException(
        'A rider must be assigned before confirming a batch.',
      );
    }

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

  async split(batchId: string, dto: SplitBatchDto) {
    const batch = await this.requireEditableBatch(batchId);
    const batchStops = (await this.stops.list()).filter(
      (stop) => stop.batchId === batch.id,
    );
    const stopIds = new Set(dto.stopIds);
    const selectedStops = batchStops.filter((stop) => stopIds.has(stop.id));

    if (selectedStops.length === 0) {
      throw new BadRequestException('Select at least one stop to split.');
    }
    if (selectedStops.length === batchStops.length) {
      throw new BadRequestException(
        'At least one stop must remain in the original batch.',
      );
    }

    const newBatch = await this.batches.create({
      batchDate: batch.batchDate,
      assignedHub: batch.assignedHub,
      assignedRiderId: batch.assignedRiderId,
      clusterLabel: await this.nextClusterLabel(batch),
      isManuallyCreated: true,
      isConfirmed: false,
      isRouteOptimized: false,
      stopCount: selectedStops.length,
    });

    for (const stop of selectedStops) {
      await this.stops.update(stop.id, {
        batchId: newBatch.id,
        routeSequenceIndex: null,
      });
    }

    await this.refreshBatchStopCount(batch.id);
    await this.refreshBatchStopCount(newBatch.id);
    await this.syncDraftOrderStatuses(
      batch.batchDate,
      batchStops.map((stop) => stop.orderId),
    );

    return {
      sourceBatch: await this.get(batch.id),
      newBatch: await this.get(newBatch.id),
    };
  }

  async merge(dto: MergeBatchesDto) {
    if (dto.sourceBatchId === dto.targetBatchId) {
      throw new BadRequestException('Choose a different batch to merge into.');
    }

    const sourceBatch = await this.requireEditableBatch(dto.sourceBatchId);
    const targetBatch = await this.requireEditableBatch(dto.targetBatchId);

    if (
      sourceBatch.batchDate !== targetBatch.batchDate ||
      sourceBatch.assignedHub !== targetBatch.assignedHub
    ) {
      throw new BadRequestException(
        'Only batches from the same date and hub can be merged.',
      );
    }

    const sourceStops = (await this.stops.list()).filter(
      (stop) => stop.batchId === sourceBatch.id,
    );
    if (sourceStops.length === 0) {
      throw new BadRequestException('The source batch has no stops to merge.');
    }

    for (const stop of sourceStops) {
      await this.stops.update(stop.id, {
        batchId: targetBatch.id,
        routeSequenceIndex: null,
      });
    }

    await this.batches.update(targetBatch.id, {
      assignedRiderId: targetBatch.assignedRiderId ?? sourceBatch.assignedRiderId,
      isConfirmed: false,
      isRouteOptimized: false,
    });
    await this.batches.delete(sourceBatch.id);
    await this.refreshBatchStopCount(targetBatch.id);
    await this.syncDraftOrderStatuses(
      targetBatch.batchDate,
      sourceStops.map((stop) => stop.orderId),
    );

    return {
      deletedBatchId: sourceBatch.id,
      mergedBatch: await this.get(targetBatch.id),
    };
  }

  async moveStop(stopId: string, dto: MoveStopDto) {
    const stop = await this.stops.getById(stopId);
    if (!stop) {
      throw new NotFoundException('Stop not found');
    }

    const sourceBatch = stop.batchId
      ? await this.batches.getById(stop.batchId)
      : undefined;
    const targetBatch =
      dto.targetBatchId === undefined || dto.targetBatchId === null
        ? undefined
        : await this.batches.getById(dto.targetBatchId);

    if (dto.targetBatchId && !targetBatch) {
      throw new NotFoundException('Target batch not found');
    }

    if (sourceBatch?.isConfirmed) {
      throw new BadRequestException(
        'Only unconfirmed batches can be edited in this workflow.',
      );
    }
    if (targetBatch?.isConfirmed) {
      throw new BadRequestException(
        'Only unconfirmed batches can receive moved stops in this workflow.',
      );
    }
    if (
      targetBatch &&
      (targetBatch.batchDate !== stop.scheduledDate ||
        targetBatch.assignedHub !== stop.assignedHub)
    ) {
      throw new BadRequestException(
        'Stops can only be moved into batches for the same date and hub.',
      );
    }

    if (dto.targetBatchId === undefined && dto.routeSequenceIndex === undefined) {
      throw new BadRequestException('No batch move or sequence update was provided.');
    }

    const updatedStop = await this.stops.update(stop.id, {
      batchId: dto.targetBatchId === undefined ? stop.batchId : dto.targetBatchId,
      routeSequenceIndex:
        dto.routeSequenceIndex ??
        (dto.targetBatchId === undefined ? stop.routeSequenceIndex : null),
    });

    if (sourceBatch) {
      await this.refreshBatchStopCount(sourceBatch.id);
    }
    if (targetBatch && targetBatch.id !== sourceBatch?.id) {
      await this.refreshBatchStopCount(targetBatch.id);
    }
    await this.syncDraftOrderStatuses(stop.scheduledDate, [stop.orderId]);

    return updatedStop;
  }

  async delete(batchId: string) {
    const batch = await this.requireEditableBatch(batchId);
    const batchStops = (await this.stops.list()).filter(
      (stop) => stop.batchId === batch.id,
    );

    for (const stop of batchStops) {
      await this.stops.update(stop.id, {
        batchId: null,
        routeSequenceIndex: null,
      });
    }

    await this.batches.delete(batch.id);
    await this.syncDraftOrderStatuses(
      batch.batchDate,
      batchStops.map((stop) => stop.orderId),
    );
    await this.notifyBatchDeleted(batch);

    return {
      deletedBatchId: batch.id,
      returnedStopCount: batchStops.length,
    };
  }

  private toBatchListItem(
    batch: Batch,
    stops: Stop[],
    orderById: Map<string, Order>,
    riderById: Map<string, RiderProfile>,
    profileById: Map<string, Profile>,
  ) {
    const pickupCount = stops.filter((stop) => stop.type === 'pickup').length;
    const deliveryCount = stops.filter((stop) => stop.type === 'delivery').length;
    const relatedOrders = stops
      .map((stop) => orderById.get(stop.orderId))
      .filter((order): order is Order => order != null);
    const rider = batch.assignedRiderId
      ? riderById.get(batch.assignedRiderId)
      : undefined;
    const riderProfile = rider ? profileById.get(rider.profileId) : undefined;

    let statusLabel = 'Draft';
    if (stops.length > 0 && stops.every((stop) => stop.isCompleted)) {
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

    const centroidLat = stops.length > 0
      ? stops.reduce((sum, s) => sum + s.latitude, 0) / stops.length
      : undefined;
    const centroidLng = stops.length > 0
      ? stops.reduce((sum, s) => sum + s.longitude, 0) / stops.length
      : undefined;

    return {
      ...batch,
      batchCode: BatchService.batchCodeFor(batch),
      stops,
      statusLabel,
      pickupCount,
      deliveryCount,
      orderCount: new Set(stops.map((stop) => stop.orderId)).size,
      assignedRiderName: riderProfile?.fullName,
      centroidLat,
      centroidLng,
    };
  }
}
