import { batchCodeFor } from './batch-code';
import { describeUnassignedStop } from './unassigned-stop';
import { isAssignableRider } from '../../common/utils/rider-eligibility';
import {
  BadRequestException,
  Injectable,
  Logger,
  NotFoundException,
} from '@nestjs/common';
import { execFile } from 'child_process';
import { writeFileSync, unlinkSync } from 'fs';
import { join } from 'path';
import { tmpdir } from 'os';
import { hasRiderStarted } from '../../common/constants/status-transitions';
import { isBatchableStatus } from '../../common/constants/status-transitions';
import {
  isInCurrentTestRunScope,
  scopeToCurrentTestRun,
} from '../../common/test-run-scope';
import { pythonCommand } from '../../common/utils/python';
import { BatchRepository } from '../../repositories/batch.repository';
import { OrderStatusHistoryRepository } from '../../repositories/order-status-history.repository';
import { OrderRepository } from '../../repositories/order.repository';
import { ProfileRepository } from '../../repositories/profile.repository';
import { RiderProfileRepository } from '../../repositories/rider-profile.repository';
import { StopRepository } from '../../repositories/stop.repository';
import { AppStore } from '../../store/app.store';
import {
  Batch,
  HubId,
  Order,
  OrderStatus,
  Profile,
  RiderProfile,
  Stop,
  TimeWindow,
} from '../../store/types';
import { NotificationService } from '../notification/notification.service';
import { RouteService } from '../route/route.service';
import { SettingsService } from '../settings/settings.service';
import {
  inferRiderAreas,
  RiderAreaBucket,
  riderHubScore,
} from './rider-area-matching';
import { GenerateBatchesDto } from './dto/generate-batches.dto';
import { MergeBatchesDto } from './dto/merge-batches.dto';
import { MoveStopDto } from './dto/move-stop.dto';
import { SplitBatchDto } from './dto/split-batch.dto';
import { UpdateBatchDto } from './dto/update-batch.dto';

type HubConst = 'bulacan' | 'makati';

type BatchStatus = 'draft' | 'assigned' | 'active' | 'completed';

// The vocabulary the admin screens already show the user.
const BATCH_STATUS_LABELS: Record<BatchStatus, string> = {
  draft: 'Draft',
  assigned: 'Assigned',
  active: 'In Progress',
  completed: 'Completed',
};

interface ClusterOutput {
  clusters: Array<{ label?: number; cluster_id?: number; stop_ids: string[] }>;
  noise?: string[];
}

interface ClusterAssignmentCandidate {
  label: number;
  stop_ids: string[];
  centroidLat: number;
  centroidLng: number;
  assignedHub: HubId;
}

interface DraftBatchPlan {
  assignedRiderId: string | null;
  stop_ids: string[];
}

@Injectable()
export class BatchService {
  private readonly logger = new Logger(BatchService.name);
  /**
   * Read through SettingsService so the service map can change without a
   * redeploy. These were static class members holding the metro's geography.
   */
  private get areaAnchors(): Record<
    RiderAreaBucket,
    { latitude: number; longitude: number }
  > {
    return this.settingsService.getAreaAnchors();
  }

  private get adjacentAreas(): Record<RiderAreaBucket, RiderAreaBucket[]> {
    return this.settingsService.getAdjacentAreas() as Record<
      RiderAreaBucket,
      RiderAreaBucket[]
    >;
  }

  // One batch, one status. The list and the detail both derive it here so a
  // batch cannot read "In Progress" on one screen and "Assigned" on the next;
  // `status` is what clients switch on, `statusLabel` is what they render.
  private static deriveBatchStatus(
    batch: Batch,
    stops: Stop[],
    relatedOrders: Order[],
  ): { status: BatchStatus; statusLabel: string } {
    let status: BatchStatus = 'draft';
    if (stops.length > 0 && stops.every((stop) => stop.isCompleted)) {
      status = 'completed';
    } else if (
      relatedOrders.some((order) =>
        [
          'picked_up',
          'in_transit',
          'arrived_at_hub',
          'out_for_delivery',
        ].includes(order.currentStatus),
      )
    ) {
      status = 'active';
    } else if (batch.isConfirmed) {
      status = 'assigned';
    }

    return { status, statusLabel: BATCH_STATUS_LABELS[status] };
  }

  // Generation releases unconfirmed drafts before clustering. Preview must
  // therefore count their stops as available, while preserving confirmed work
  // and drafts belonging to another date.
  private static isStopAvailableForGeneration(
    stop: Stop,
    date: string,
    batchById: ReadonlyMap<string, Batch>,
  ): boolean {
    if (stop.scheduledDate !== date) return false;
    if (!stop.batchId) return true;
    const batch = batchById.get(stop.batchId);
    return (
      batch !== undefined && batch.batchDate === date && !batch.isConfirmed
    );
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
    private readonly settingsService: SettingsService,
  ) {}

  private async requireAssignableRider(riderId: string) {
    const rider = await this.riderProfiles.getById(riderId);
    if (!rider) throw new NotFoundException('Rider not found');
    const profile = await this.profiles.getById(rider.profileId);
    if (!isAssignableRider(profile)) {
      throw new BadRequestException(
        'Suspended riders cannot be assigned batches.',
      );
    }
  }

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

    const riderProfile = await this.riderProfiles.getById(
      batch.assignedRiderId,
    );
    if (!riderProfile) {
      return;
    }

    this.notificationService.notify(
      riderProfile.profileId,
      'Batch assigned',
      `You have been assigned batch ${batchCodeFor(batch)} for ${batch.batchDate}.`,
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
          `Batch ${batchCodeFor(batch)} is confirmed and ready to start.`,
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
        `Order ${order.referenceCode} is now scheduled in batch ${batchCodeFor(batch)}.`,
        { orderId: order.id, batchId: batch.id },
      );
    }
  }

  private async notifyBatchDeleted(batch: Batch): Promise<void> {
    if (!batch.assignedRiderId) {
      return;
    }

    const riderProfile = await this.riderProfiles.getById(
      batch.assignedRiderId,
    );
    if (!riderProfile) {
      return;
    }

    this.notificationService.notify(
      riderProfile.profileId,
      'Batch removed',
      `Batch ${batchCodeFor(batch)} for ${batch.batchDate} has been removed.`,
      { batchId: batch.id, batchDate: batch.batchDate },
      true,
    );
  }

  private async notifyBatchUnconfirmed(batch: Batch): Promise<void> {
    if (!batch.assignedRiderId) {
      return;
    }

    const riderProfile = await this.riderProfiles.getById(
      batch.assignedRiderId,
    );
    if (!riderProfile) {
      return;
    }

    // Persistent, like the deletion alert: the rider was told they had this
    // work, and may already be planning their day around it. Work being taken
    // away is exactly the kind of thing they must not miss because they
    // happened not to be looking at the app.
    this.notificationService.notify(
      riderProfile.profileId,
      'Batch on hold',
      `Batch ${batchCodeFor(batch)} for ${batch.batchDate} has been put back on hold. Do not start it — you will be notified if it is reassigned to you.`,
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
        'Only draft batches can be edited.',
      );
    }
    return batch;
  }

  /**
   * Whether a rider has begun the batch, and it can therefore no longer be
   * pulled back from them.
   *
   * Two things independently mean "started", because the two halves of the
   * model advance separately. A completed stop is the rider's own record that
   * they were there — it is written by the stop-completion path and survives
   * whatever the order status says. An order past `assigned` is the status
   * side of the same story, and it moves for legs that have no stop on *this*
   * batch (a same-day order whose pickup was worked here reaches
   * `arrived_at_hub` while its delivery stop is still open). Checking only one
   * of the two would leave a batch that is visibly underway looking untouched.
   *
   * Deliberately narrow: an admin who confirmed the wrong batch a minute ago
   * should get it back, so nothing here treats the mere passage of time, the
   * batch date, or a cancelled order as work in progress.
   */
  private static hasBatchStarted(stops: Stop[], orders: Order[]): boolean {
    return (
      stops.some((stop) => stop.isCompleted) ||
      orders.some((order) => hasRiderStarted(order.currentStatus))
    );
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
    const confirmedBatchIds = new Set(
      (await this.batches.listForDate(date))
        .filter((batch) => batch.isConfirmed)
        .map((batch) => batch.id),
    );
    await Promise.all(
      ids.map(async (orderId) => {
        const order = await this.orders.getById(orderId);
        if (!order) {
          return;
        }

        const scheduledStops = allStops.filter(
          (stop) => stop.orderId === orderId && stop.scheduledDate === date,
        );
        const hasConfirmedBatchStop = scheduledStops.some(
          (stop) => stop.batchId && confirmedBatchIds.has(stop.batchId),
        );

        if (hasConfirmedBatchStop && isBatchableStatus(order.currentStatus)) {
          await this.transitionOrder(order.id, 'batched');
        } else if (
          !hasConfirmedBatchStop &&
          order.currentStatus === 'batched'
        ) {
          const fallbackStatus =
            order.preferredPickupDate < date ? 'arrived_at_hub' : 'confirmed';
          await this.transitionOrder(order.id, fallbackStatus);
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
            this.stops.update(stop.id, {
              batchId: null,
              routeSequenceIndex: null,
            }),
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

    const orderById = new Map(
      allOrders.map((order) => [order.id, order] as const),
    );
    const pickupStopByOrderId = new Map(
      allStops
        .filter((stop) => stop.type === 'pickup')
        .map((stop) => [stop.orderId, stop] as const),
    );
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
        const pickupStop = pickupStopByOrderId.get(stop.orderId);
        return {
          ...stop,
          referenceCode: order?.referenceCode,
          recipientName: order?.recipientName,
          senderName: pickupStop?.contactName,
          senderContact: pickupStop?.contactNumber,
          orderedByName: order
            ? profileById.get(order.senderId)?.fullName
            : undefined,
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

    const { status, statusLabel } = BatchService.deriveBatchStatus(
      batch,
      stops,
      stops
        .map((stop) => orderById.get(stop.orderId))
        .filter((order): order is Order => order != null),
    );

    return {
      ...batch,
      batchCode: batchCodeFor(batch),
      assignedRiderName: riderProfile?.fullName,
      assignedRiderCoverageZone: rider?.coverageZone ?? [],
      canEdit: !batch.isConfirmed,
      status,
      statusLabel,
      stops,
    };
  }

  private haversineKm(
    lat1: number,
    lng1: number,
    lat2: number,
    lng2: number,
  ): number {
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

  private runClusterFallback(
    stops: Stop[],
    maxStopsPerBatch = this.store.getSystemConfig<number>(
      'max_stops_per_batch',
      25,
    ),
  ): ClusterOutput {
    const eps = this.store.getSystemConfig<number>('dbscan_eps_km', 3);
    const minSamples = this.store.getSystemConfig<number>(
      'dbscan_min_samples',
      2,
    );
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
      return { clusters: [], noise: noiseIds };
    }

    const clusters: Array<{ label: number; stop_ids: string[] }> = [];
    let nextLabel = 0;
    for (const stopIds of clusterMap.values()) {
      for (let i = 0; i < stopIds.length; i += maxStopsPerBatch) {
        clusters.push({
          label: nextLabel++,
          stop_ids: stopIds.slice(i, i + maxStopsPerBatch),
        });
      }
    }

    return { clusters, noise: noiseIds };
  }

  private normalizeClusters(
    clusterOutput: ClusterOutput,
    hubStops: Stop[],
  ): Array<{ label: number; stop_ids: string[] }> {
    const validClusters = clusterOutput.clusters
      .filter(
        (c) => (c.label ?? c.cluster_id ?? -1) !== -1 && c.stop_ids.length > 0,
      )
      .map((c, idx) => ({
        label: c.label ?? c.cluster_id ?? idx,
        stop_ids: [...c.stop_ids],
      }));

    const noiseIds = clusterOutput.noise ?? [];
    const stopById = new Map(hubStops.map((s) => [s.id, s]));
    const maxNoiseMergeDistanceKm = Math.max(
      this.store.getSystemConfig<number>('dbscan_eps_km', 3) * 1.75,
      4.5,
    );
    const normalizedClusters = validClusters.map((cluster) => ({
      label: cluster.label,
      stop_ids: [...cluster.stop_ids],
      stops: cluster.stop_ids
        .map((id) => stopById.get(id))
        .filter((stop): stop is Stop => stop != null),
    }));

    if (noiseIds.length === 0) {
      return normalizedClusters
        .map(({ label, stop_ids }) => ({ label, stop_ids }))
        .sort((left, right) => left.label - right.label);
    }

    let nextSyntheticLabel =
      validClusters.length === 0
        ? 0
        : Math.max(...validClusters.map((cluster) => cluster.label)) + 1;

    for (const noiseId of noiseIds) {
      const noiseStop = stopById.get(noiseId);
      if (!noiseStop) {
        continue;
      }

      let nearestIdx = -1;
      let nearestDist = Number.POSITIVE_INFINITY;

      for (let i = 0; i < normalizedClusters.length; i += 1) {
        for (const clusterStop of normalizedClusters[i].stops) {
          const dist = this.haversineKm(
            noiseStop.latitude,
            noiseStop.longitude,
            clusterStop.latitude,
            clusterStop.longitude,
          );
          if (dist < nearestDist) {
            nearestDist = dist;
            nearestIdx = i;
          }
        }
      }

      if (nearestIdx >= 0 && nearestDist <= maxNoiseMergeDistanceKm) {
        normalizedClusters[nearestIdx].stop_ids.push(noiseId);
        normalizedClusters[nearestIdx].stops.push(noiseStop);
        continue;
      }

      normalizedClusters.push({
        label: nextSyntheticLabel++,
        stop_ids: [noiseId],
        stops: [noiseStop],
      });
    }

    return normalizedClusters
      .map(({ label, stop_ids }) => ({ label, stop_ids }))
      .sort((left, right) => left.label - right.label);
  }

  /**
   * The windows a set of stops commits to. An empty set means unconstrained:
   * a stop with no preference is not a fourth window, it is compatible with
   * every other stop.
   *
   * Reads `timeWindowPreference` off the stop and nothing else, because that
   * is exactly the field sent to cluster.py as `time_window`. If this fell
   * back to the order the two layers would partition differently.
   */
  private timeWindowsOf(
    stopIds: string[],
    stopById: Map<string, Stop>,
  ): Set<TimeWindow> {
    const windows = new Set<TimeWindow>();
    for (const stopId of stopIds) {
      const window = stopById.get(stopId)?.timeWindowPreference;
      if (window) {
        windows.add(window);
      }
    }
    return windows;
  }

  private timeWindowsCompatible(
    left: Set<TimeWindow>,
    right: Set<TimeWindow>,
  ): boolean {
    return new Set([...left, ...right]).size <= 1;
  }

  /**
   * Divide each cluster into parts that share one time window.
   *
   * cluster.py already does this, so on the normal path every cluster arrives
   * pure and this is a no-op. It earns its place on the two paths that bypass
   * the Python partition: `runClusterFallback` when the interpreter is
   * missing, and the noise re-attachment in `normalizeClusters`.
   *
   * Like the Python step, it only ever divides a cluster — no stop moves
   * between clusters — so proximity stays the primary qualifier.
   */
  private partitionClustersByTimeWindow(
    clusters: Array<{ label: number; stop_ids: string[] }>,
    hubStops: Stop[],
  ): Array<{ label: number; stop_ids: string[] }> {
    const stopById = new Map(hubStops.map((stop) => [stop.id, stop] as const));
    const partitioned: Array<{ label: number; stop_ids: string[] }> = [];
    let nextLabel = Math.max(...clusters.map((c) => c.label), -1) + 1;

    for (const cluster of clusters) {
      const byWindow = new Map<TimeWindow, string[]>();
      const unconstrained: string[] = [];

      for (const stopId of cluster.stop_ids) {
        const window = stopById.get(stopId)?.timeWindowPreference;
        if (window) {
          byWindow.set(window, [...(byWindow.get(window) ?? []), stopId]);
        } else {
          unconstrained.push(stopId);
        }
      }

      if (byWindow.size <= 1) {
        partitioned.push(cluster);
        continue;
      }

      const parts = [...byWindow.keys()]
        .sort()
        .map((window) => byWindow.get(window)!);

      // No preference rides along with the largest part rather than becoming
      // a batch of its own.
      if (unconstrained.length > 0) {
        parts
          .reduce((largest, part) =>
            part.length > largest.length ? part : largest,
          )
          .push(...unconstrained);
      }

      partitioned.push({ label: cluster.label, stop_ids: parts[0] });
      for (const part of parts.slice(1)) {
        partitioned.push({ label: nextLabel++, stop_ids: part });
      }
    }

    return partitioned.sort((left, right) => left.label - right.label);
  }

  private coalesceSameDayOrderClusters(
    clusters: Array<{ label: number; stop_ids: string[] }>,
    hubStops: Stop[],
    orderById: Map<string, Order>,
  ): Array<{ label: number; stop_ids: string[] }> {
    if (clusters.length <= 1) {
      return clusters;
    }

    const sameDayPairByOrderId = new Map<
      string,
      { pickupStopId?: string; deliveryStopId?: string }
    >();

    for (const stop of hubStops) {
      const order = orderById.get(stop.orderId);
      if (!order || order.preferredPickupDate !== order.preferredDeliveryDate) {
        continue;
      }

      const current = sameDayPairByOrderId.get(stop.orderId) ?? {};
      if (stop.type === 'pickup') {
        current.pickupStopId = stop.id;
      } else if (stop.type === 'delivery') {
        current.deliveryStopId = stop.id;
      }
      sameDayPairByOrderId.set(stop.orderId, current);
    }

    if (sameDayPairByOrderId.size === 0) {
      return clusters;
    }

    const clusterIndexByStopId = new Map<string, number>();
    clusters.forEach((cluster, idx) => {
      cluster.stop_ids.forEach((stopId) =>
        clusterIndexByStopId.set(stopId, idx),
      );
    });

    const parents = clusters.map((_, idx) => idx);
    const find = (idx: number): number => {
      let current = idx;
      while (parents[current] !== current) {
        parents[current] = parents[parents[current]];
        current = parents[current];
      }
      return current;
    };
    const union = (left: number, right: number): void => {
      const leftRoot = find(left);
      const rightRoot = find(right);
      if (leftRoot === rightRoot) {
        return;
      }
      if (leftRoot < rightRoot) {
        parents[rightRoot] = leftRoot;
      } else {
        parents[leftRoot] = rightRoot;
      }
    };

    let merged = false;
    for (const pair of sameDayPairByOrderId.values()) {
      if (!pair.pickupStopId || !pair.deliveryStopId) {
        continue;
      }
      const pickupClusterIdx = clusterIndexByStopId.get(pair.pickupStopId);
      const deliveryClusterIdx = clusterIndexByStopId.get(pair.deliveryStopId);
      if (
        pickupClusterIdx === undefined ||
        deliveryClusterIdx === undefined ||
        pickupClusterIdx === deliveryClusterIdx
      ) {
        continue;
      }
      union(pickupClusterIdx, deliveryClusterIdx);
      merged = true;
    }

    if (!merged) {
      return clusters;
    }

    const mergedClusters = new Map<
      number,
      { label: number; stop_ids: string[]; seen: Set<string> }
    >();

    clusters.forEach((cluster, idx) => {
      const root = find(idx);
      const current = mergedClusters.get(root) ?? {
        label: cluster.label,
        stop_ids: [],
        seen: new Set<string>(),
      };
      current.label = Math.min(current.label, cluster.label);
      cluster.stop_ids.forEach((stopId) => {
        if (current.seen.has(stopId)) {
          return;
        }
        current.seen.add(stopId);
        current.stop_ids.push(stopId);
      });
      mergedClusters.set(root, current);
    });

    return [...mergedClusters.values()]
      .map(({ label, stop_ids }) => ({ label, stop_ids }))
      .sort((left, right) => left.label - right.label);
  }

  private splitClusterPreservingSameDayPairs(
    cluster: { label: number; stop_ids: string[] },
    hubStopById: Map<string, Stop>,
    orderById: Map<string, Order>,
    nextLabel: number,
  ): Array<{ label: number; stop_ids: string[] }> {
    const groupsByKey = new Map<string, Stop[]>();

    for (const stopId of cluster.stop_ids) {
      const stop = hubStopById.get(stopId);
      if (!stop) {
        continue;
      }
      const order = orderById.get(stop.orderId);
      const groupKey =
        order && order.preferredPickupDate === order.preferredDeliveryDate
          ? `order:${stop.orderId}`
          : `stop:${stop.id}`;
      const group = groupsByKey.get(groupKey) ?? [];
      group.push(stop);
      groupsByKey.set(groupKey, group);
    }

    const groups = [...groupsByKey.values()].map((stops) => ({
      stops,
      centroidLat:
        stops.reduce((sum, stop) => sum + stop.latitude, 0) / stops.length,
      centroidLng:
        stops.reduce((sum, stop) => sum + stop.longitude, 0) / stops.length,
    }));

    if (groups.length < 2) {
      return [cluster];
    }

    let seedA = 0;
    let seedB = 1;
    let farthestDistance = -1;
    for (let left = 0; left < groups.length; left += 1) {
      for (let right = left + 1; right < groups.length; right += 1) {
        const distance = this.haversineKm(
          groups[left].centroidLat,
          groups[left].centroidLng,
          groups[right].centroidLat,
          groups[right].centroidLng,
        );
        if (distance > farthestDistance) {
          farthestDistance = distance;
          seedA = left;
          seedB = right;
        }
      }
    }

    const leftStopIds: string[] = [];
    const rightStopIds: string[] = [];
    for (const group of groups) {
      const distanceToA = this.haversineKm(
        group.centroidLat,
        group.centroidLng,
        groups[seedA].centroidLat,
        groups[seedA].centroidLng,
      );
      const distanceToB = this.haversineKm(
        group.centroidLat,
        group.centroidLng,
        groups[seedB].centroidLat,
        groups[seedB].centroidLng,
      );
      const target = distanceToA <= distanceToB ? leftStopIds : rightStopIds;
      target.push(...group.stops.map((stop) => stop.id));
    }

    if (leftStopIds.length === 0 || rightStopIds.length === 0) {
      return [cluster];
    }

    return [
      { label: cluster.label, stop_ids: leftStopIds },
      { label: nextLabel, stop_ids: rightStopIds },
    ];
  }

  private splitCoalescedClustersToTarget(
    clusters: Array<{ label: number; stop_ids: string[] }>,
    hubStops: Stop[],
    orderById: Map<string, Order>,
    targetCount: number,
  ): Array<{ label: number; stop_ids: string[] }> {
    if (targetCount <= 0 || clusters.length >= targetCount) {
      return clusters;
    }

    const hubStopById = new Map(
      hubStops.map((stop) => [stop.id, stop] as const),
    );
    let result = clusters.map((cluster) => ({
      label: cluster.label,
      stop_ids: [...cluster.stop_ids],
    }));
    let nextLabel = Math.max(...result.map((cluster) => cluster.label), -1) + 1;

    while (result.length < targetCount) {
      const largestIdx = result.reduce(
        (largest, cluster, index) =>
          cluster.stop_ids.length > result[largest].stop_ids.length
            ? index
            : largest,
        0,
      );
      const parts = this.splitClusterPreservingSameDayPairs(
        result[largestIdx],
        hubStopById,
        orderById,
        nextLabel,
      );
      if (parts.length < 2) {
        break;
      }
      nextLabel += 1;
      result = [
        ...result.slice(0, largestIdx),
        ...parts,
        ...result.slice(largestIdx + 1),
      ];
    }

    return result.sort((left, right) => left.label - right.label);
  }

  private rankedAreasForCluster(
    centroidLat: number,
    centroidLng: number,
    hub: HubId,
  ): RiderAreaBucket[] {
    const compatibleAreas =
      hub === 'makati'
        ? ([
            'north_metro',
            'central_metro',
            'makati_bgc',
            'south_metro',
          ] as const)
        : (['bulacan', 'north_metro', 'central_metro'] as const);

    return compatibleAreas
      .map((area) => {
        const anchor = this.areaAnchors[area];
        let distance = this.haversineKm(
          centroidLat,
          centroidLng,
          anchor.latitude,
          anchor.longitude,
        );

        if (hub === 'bulacan' && area === 'bulacan') {
          distance -= 3;
        }
        if (hub === 'makati' && area === 'makati_bgc') {
          distance -= 1.2;
        }

        return { area, distance };
      })
      .sort((left, right) => left.distance - right.distance)
      .map((entry) => entry.area);
  }

  private riderClusterScore(
    rider: RiderProfile,
    cluster: ClusterAssignmentCandidate,
  ): number {
    const riderAreas = inferRiderAreas(rider);
    const rankedAreas = this.rankedAreasForCluster(
      cluster.centroidLat,
      cluster.centroidLng,
      cluster.assignedHub,
    );
    const primaryArea = rankedAreas[0];
    const secondaryArea = rankedAreas[1];
    const hasHubCoverage = riderHubScore(rider, cluster.assignedHub) > 0;

    if (primaryArea && riderAreas.has(primaryArea)) {
      return 100;
    }
    if (secondaryArea && riderAreas.has(secondaryArea)) {
      return 84;
    }
    if (
      primaryArea &&
      (this.adjacentAreas[primaryArea] ?? []).some((area) =>
        riderAreas.has(area),
      )
    ) {
      return 64;
    }
    if (
      secondaryArea &&
      (this.adjacentAreas[secondaryArea] ?? []).some((area) =>
        riderAreas.has(area),
      )
    ) {
      return 48;
    }
    if (hasHubCoverage) {
      return 28;
    }
    return 8;
  }

  private assignClustersToRiders(
    clusters: ClusterAssignmentCandidate[],
    riders: RiderProfile[],
    existingStopLoad: Map<string, number>,
    existingBatchCount: Map<string, number>,
    maxStopsPerBatch: number,
  ): Map<number, string | null> {
    const result = new Map<number, string | null>();
    if (riders.length === 0) {
      for (const c of clusters) result.set(c.label, null);
      return result;
    }

    const projectedDraftStopLoad = new Map<string, number>();
    for (const rider of riders) {
      projectedDraftStopLoad.set(rider.id, 0);
    }

    const sortedClusters = [...clusters].sort((left, right) => {
      if (right.stop_ids.length !== left.stop_ids.length) {
        return right.stop_ids.length - left.stop_ids.length;
      }
      return left.label - right.label;
    });
    const ridersWithDraftAssignments = new Set(
      riders
        .filter((rider) => (existingBatchCount.get(rider.id) ?? 0) > 0)
        .map((rider) => rider.id),
    );

    for (let index = 0; index < sortedClusters.length; index += 1) {
      const cluster = sortedClusters[index];
      const remainingClusterCount = sortedClusters.length - index;
      const unusedRiders = riders.filter(
        (rider) => !ridersWithDraftAssignments.has(rider.id),
      );
      const candidateRiders =
        unusedRiders.length > 0 && remainingClusterCount >= unusedRiders.length
          ? unusedRiders
          : riders;

      const scored = candidateRiders.map((rider) => ({
        riderId: rider.id,
        score: (() => {
          const confirmedStopLoad = existingStopLoad.get(rider.id) ?? 0;
          const confirmedBatchCount = existingBatchCount.get(rider.id) ?? 0;
          const currentDraftStopLoad =
            projectedDraftStopLoad.get(rider.id) ?? 0;
          const currentDraftBatchCount =
            currentDraftStopLoad === 0
              ? 0
              : Math.ceil(currentDraftStopLoad / maxStopsPerBatch);
          const nextDraftStopLoad =
            currentDraftStopLoad + cluster.stop_ids.length;
          const nextDraftBatchCount = Math.ceil(
            nextDraftStopLoad / maxStopsPerBatch,
          );

          return (
            this.riderClusterScore(rider, cluster) -
            confirmedStopLoad * 1.5 -
            confirmedBatchCount * 12 -
            currentDraftStopLoad * 2 -
            currentDraftBatchCount * 18 -
            (nextDraftBatchCount - currentDraftBatchCount) * 20
          );
        })(),
      }));
      scored.sort((a, b) => b.score - a.score);

      const bestRiderId = scored[0].riderId;
      result.set(cluster.label, bestRiderId);
      ridersWithDraftAssignments.add(bestRiderId);
      projectedDraftStopLoad.set(
        bestRiderId,
        (projectedDraftStopLoad.get(bestRiderId) ?? 0) +
          cluster.stop_ids.length,
      );
    }

    return result;
  }

  private applyBatchConstraints(
    plans: Array<{ hub: HubConst; plan: DraftBatchPlan }>,
    minStopsPerBatch: number,
    maxStopsPerBatch: number,
    stopById: Map<string, Stop>,
  ): Array<{ hub: HubConst; plan: DraftBatchPlan }> {
    const hubs = [...new Set(plans.map((p) => p.hub))];

    // Deep-copy everything upfront so mutations do not affect the originals.
    let result = plans.map((p) => ({
      hub: p.hub,
      plan: { ...p.plan, stop_ids: [...p.plan.stop_ids] },
    }));

    // minStopsPerBatch — applied per hub to preserve geographic coherence.
    //
    // The three limits are not equals. maxStopsPerBatch is what a rider can
    // physically carry in a shift and the time window is a commitment made to
    // the recipient; minStopsPerBatch is an efficiency preference about not
    // sending anyone out for three parcels. So absorption only ever merges
    // into a batch that has room and runs in the same window, and an
    // undersized batch with nowhere legal to go stays undersized. Merging
    // blind is what let a run with a cap of 25 produce a 47-stop batch: every
    // plan left the packer under the cap and this loop piled them back up
    // again.
    if (minStopsPerBatch > 0) {
      for (const hub of hubs) {
        const hubPlans = result.filter((p) => p.hub === hub);
        // Undersized plans that no sibling can take. Parking them keeps the
        // loop moving to the next candidate rather than stopping at the first
        // one that cannot be placed.
        const stranded = new Set<(typeof hubPlans)[number]>();
        let changed = true;
        while (changed && hubPlans.length > 1) {
          changed = false;
          const small = hubPlans.find(
            (p) =>
              p.plan.stop_ids.length < minStopsPerBatch && !stranded.has(p),
          );
          if (!small) break;

          const smallWindows = this.timeWindowsOf(
            small.plan.stop_ids,
            stopById,
          );
          const host = hubPlans
            .filter(
              (p) =>
                p !== small &&
                p.plan.stop_ids.length + small.plan.stop_ids.length <=
                  maxStopsPerBatch &&
                this.timeWindowsCompatible(
                  smallWindows,
                  this.timeWindowsOf(p.plan.stop_ids, stopById),
                ),
            )
            .sort((a, b) => a.plan.stop_ids.length - b.plan.stop_ids.length)[0];

          if (!host) {
            stranded.add(small);
            changed = true;
            continue;
          }

          hubPlans.splice(hubPlans.indexOf(small), 1);
          host.plan.stop_ids.push(...small.plan.stop_ids);
          changed = true;
        }
        result = [...result.filter((p) => p.hub !== hub), ...hubPlans];
      }
    }

    return result;
  }

  private packClustersIntoBatches(
    clusters: ClusterAssignmentCandidate[],
    riderAssignments: Map<number, string | null>,
    maxStopsPerBatch: number,
    stopById: Map<string, Stop>,
  ): DraftBatchPlan[] {
    const clustersByAssignee = new Map<string, ClusterAssignmentCandidate[]>();

    for (const cluster of clusters) {
      const assignedRiderId = riderAssignments.get(cluster.label) ?? null;
      const key = assignedRiderId ?? '__unassigned__';
      const bucket = clustersByAssignee.get(key) ?? [];
      bucket.push(cluster);
      clustersByAssignee.set(key, bucket);
    }

    const batchPlans: DraftBatchPlan[] = [];

    for (const [key, assignedClusters] of clustersByAssignee.entries()) {
      const assignedRiderId = key === '__unassigned__' ? null : key;
      const sortedClusters = [...assignedClusters].sort((left, right) => {
        if (right.stop_ids.length !== left.stop_ids.length) {
          return right.stop_ids.length - left.stop_ids.length;
        }
        return left.label - right.label;
      });

      let currentStopIds: string[] = [];

      for (const cluster of sortedClusters) {
        // A rider can run a morning batch and an evening batch on the same
        // day; what they cannot do is run one batch that is both. Windows
        // start a new batch here for the same reason the cap does.
        const wouldMixWindows = !this.timeWindowsCompatible(
          this.timeWindowsOf(currentStopIds, stopById),
          this.timeWindowsOf(cluster.stop_ids, stopById),
        );

        if (
          currentStopIds.length > 0 &&
          (wouldMixWindows ||
            currentStopIds.length + cluster.stop_ids.length > maxStopsPerBatch)
        ) {
          batchPlans.push({
            assignedRiderId,
            stop_ids: currentStopIds,
          });
          currentStopIds = [];
        }

        currentStopIds.push(...cluster.stop_ids);
      }

      if (currentStopIds.length > 0) {
        batchPlans.push({
          assignedRiderId,
          stop_ids: currentStopIds,
        });
      }
    }

    return batchPlans;
  }

  private computeHubTargetBatchCounts(
    hubsWithStops: Array<{ hub: HubConst; stops: Stop[] }>,
    availableRiderCount: number,
  ): number[] {
    if (hubsWithStops.length === 0) {
      return [];
    }

    if (availableRiderCount <= 0) {
      return hubsWithStops.map(() => 0);
    }

    const totalStopCount = hubsWithStops.reduce(
      (sum, entry) => sum + entry.stops.length,
      0,
    );
    const maxFleetBatches = Math.min(availableRiderCount, totalStopCount);
    const exactTargets = hubsWithStops.map(
      ({ stops }) => (stops.length / totalStopCount) * maxFleetBatches,
    );
    const targets = hubsWithStops.map(({ stops }, idx) =>
      Math.min(stops.length, Math.max(1, Math.floor(exactTargets[idx]))),
    );
    let allocated = targets.reduce((sum, target) => sum + target, 0);

    while (allocated > maxFleetBatches) {
      const reducibleIdx = targets
        .map((target, idx) => ({ idx, target, exactTarget: exactTargets[idx] }))
        .filter((entry) => entry.target > 1)
        .sort((left, right) => {
          const leftOverage = left.target - left.exactTarget;
          const rightOverage = right.target - right.exactTarget;
          return rightOverage - leftOverage;
        })[0]?.idx;

      if (reducibleIdx === undefined) {
        break;
      }

      targets[reducibleIdx] -= 1;
      allocated -= 1;
    }

    if (allocated >= maxFleetBatches) {
      return targets;
    }

    const remainderOrder = hubsWithStops
      .map(({ stops }, idx) => {
        return {
          idx,
          remainder: exactTargets[idx] - Math.floor(exactTargets[idx]),
          stops: stops.length,
        };
      })
      .sort((left, right) => {
        if (right.remainder !== left.remainder) {
          return right.remainder - left.remainder;
        }
        return right.stops - left.stops;
      });

    while (allocated < maxFleetBatches) {
      let advanced = false;
      for (const entry of remainderOrder) {
        if (allocated >= maxFleetBatches) {
          break;
        }
        const hubStopCount = hubsWithStops[entry.idx].stops.length;
        if (targets[entry.idx] >= hubStopCount) {
          continue;
        }
        targets[entry.idx] += 1;
        allocated += 1;
        advanced = true;
      }

      if (!advanced) {
        break;
      }
    }

    return targets;
  }

  private async runClusterAsync(
    stops: Stop[],
    targetBatches = 0,
    maxStopsPerBatch = this.store.getSystemConfig<number>(
      'max_stops_per_batch',
      25,
    ),
    minStopsPerBatch = this.store.getSystemConfig<number>(
      'min_stops_per_batch',
      2,
    ),
    excludedAssignments: Array<{
      stopId: string;
      lat: number;
      lng: number;
    }> = [],
  ): Promise<ClusterOutput> {
    const inputPath = join(
      tmpdir(),
      `renier-batch-${Date.now()}-${Math.random().toString(36).slice(2)}.json`,
    );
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
          min_samples: this.store.getSystemConfig<number>(
            'dbscan_min_samples',
            2,
          ),
          min_stops_per_batch: minStopsPerBatch,
          max_stops_per_batch: maxStopsPerBatch,
          target_batches: targetBatches,
          excluded_centroids: excludedAssignments.map((e) => ({
            stop_id: e.stopId,
            lat: e.lat,
            lng: e.lng,
          })),
        },
      }),
    );

    try {
      const scriptPath = join(process.cwd(), 'python', 'cluster.py');
      const raw = await new Promise<string>((resolve, reject) => {
        execFile(
          pythonCommand(),
          [scriptPath, '--input', inputPath],
          { timeout: 30_000, shell: process.platform === 'win32' },
          (error, stdout) => {
            if (error) reject(error);
            else resolve(stdout.toString());
          },
        );
      });
      return JSON.parse(raw) as ClusterOutput;
    } catch (error) {
      this.logger.warn(
        `Python DBSCAN unavailable, using JS fallback: ${String(error)}`,
      );
      return this.runClusterFallback(stops, maxStopsPerBatch);
    } finally {
      try {
        unlinkSync(inputPath);
      } catch {
        /* ignore cleanup errors */
      }
    }
  }

  async generate(dto: GenerateBatchesDto) {
    const date = dto.date.slice(0, 10);
    await this.clearDraftBatchesForDate(date);

    const [allStops, allOrders, allRiderProfiles, allBatches, allProfiles] =
      await Promise.all([
        this.stops.list(),
        this.orders.list(),
        this.riderProfiles.list(),
        this.batches.list(),
        this.profiles.list(),
      ]);

    const orderById = new Map(
      allOrders.map((order) => [order.id, order] as const),
    );
    const batchById = new Map(allBatches.map((batch) => [batch.id, batch]));
    const stopById = new Map(allStops.map((s) => [s.id, s]));
    const profileById = new Map(
      allProfiles.map((profile) => [profile.id, profile]),
    );
    const activeRiders = allRiderProfiles.filter((rider) =>
      isAssignableRider(profileById.get(rider.profileId)),
    );
    const availableRiders =
      dto.availableRiderIds && dto.availableRiderIds.length > 0
        ? activeRiders.filter((rider) =>
            dto.availableRiderIds!.includes(rider.id),
          )
        : activeRiders.filter((rider) => rider.isAvailable);

    // A stop is only work if its order still wants it done. Matching on date
    // and "no batch yet" alone kept sweeping up the stops of cancelled orders,
    // which stay on their original date forever, and dispatching riders to
    // collect parcels the sender had already called off.
    const isDispatchable = (stop: Stop): boolean => {
      const order = orderById.get(stop.orderId);
      return order !== undefined && isBatchableStatus(order.currentStatus);
    };

    const eligibleStops = allStops.filter(
      (stop) =>
        BatchService.isStopAvailableForGeneration(stop, date, batchById) &&
        isDispatchable(stop) &&
        isInCurrentTestRunScope(stop),
    );

    const maxStopsPerBatch =
      dto.maxStopsPerBatch ??
      this.store.getSystemConfig<number>('max_stops_per_batch', 25);
    const minStopsPerBatch =
      dto.minStopsPerBatch ??
      this.store.getSystemConfig<number>('min_stops_per_batch', 2);
    const existingStopLoad = new Map<string, number>();
    const existingBatchCount = new Map<string, number>();

    for (const batch of allBatches) {
      if (
        batch.batchDate !== date ||
        !batch.assignedRiderId ||
        !batch.isConfirmed
      ) {
        continue;
      }
      const stopCount =
        allStops.filter((stop) => stop.batchId === batch.id).length ||
        batch.stopCount;
      existingStopLoad.set(
        batch.assignedRiderId,
        (existingStopLoad.get(batch.assignedRiderId) ?? 0) + stopCount,
      );
      existingBatchCount.set(
        batch.assignedRiderId,
        (existingBatchCount.get(batch.assignedRiderId) ?? 0) + 1,
      );
    }

    // Identify hubs that have eligible stops
    const hubsWithStops = (['bulacan', 'makati'] as const as HubConst[])
      .map((hub) => ({
        hub,
        stops: eligibleStops.filter((s) => s.assignedHub === hub),
      }))
      .filter(({ stops }) => stops.length > 0);
    const hubTargetBatchCounts = this.computeHubTargetBatchCounts(
      hubsWithStops,
      availableRiders.length,
    );

    // Phase 1: Run clustering for all hubs concurrently — Python processes run in parallel.
    // Batch targets come from the whole available fleet, so hub coverage is a
    // preference rather than a cap.
    const clusterOutputs = await Promise.all(
      hubsWithStops.map(({ stops }, index) =>
        this.runClusterAsync(
          stops,
          hubTargetBatchCounts[index] ?? 0,
          maxStopsPerBatch,
          minStopsPerBatch,
          dto.excludedAssignments ?? [],
        ),
      ),
    );

    // Phase 2: Process hub results sequentially to maintain correct cross-hub rider load tracking
    let allBatchPlans: Array<{ hub: HubConst; plan: DraftBatchPlan }> = [];

    for (let i = 0; i < hubsWithStops.length; i++) {
      const { hub, stops: hubStops } = hubsWithStops[i];
      const clusterOutput = clusterOutputs[i];

      const normalizedClusters = this.normalizeClusters(
        clusterOutput,
        hubStops,
      );
      // Objective 3's secondary qualifier. cluster.py already partitions, so
      // this is a no-op on the normal path; it covers the JS fallback and the
      // noise re-attachment above, which do not.
      //
      // It runs before coalescing deliberately: a same-day pickup and its
      // delivery have to ride together, so if a stop-level window override
      // ever put that pair in different windows, the pair wins. That is the
      // one place a batch can still hold two windows, and it is the right
      // trade — the parcel cannot be delivered before it is collected.
      const windowedClusters = this.partitionClustersByTimeWindow(
        normalizedClusters,
        hubStops,
      );
      const coalescedClusters = this.coalesceSameDayOrderClusters(
        windowedClusters,
        hubStops,
        orderById,
      );
      const targetBatchCount = hubTargetBatchCounts[i] ?? 0;
      const balancedClusters = this.splitCoalescedClustersToTarget(
        coalescedClusters,
        hubStops,
        orderById,
        targetBatchCount,
      );
      if (balancedClusters.length === 0) {
        continue;
      }

      const hubStopById = new Map(hubStops.map((s) => [s.id, s]));
      const clustersWithCentroid = balancedClusters.map((cluster) => {
        const clusterStops = cluster.stop_ids
          .map((id) => hubStopById.get(id))
          .filter((s): s is Stop => s != null);
        const centroidLat =
          clusterStops.length > 0
            ? clusterStops.reduce((sum, s) => sum + s.latitude, 0) /
              clusterStops.length
            : hubStops.reduce((sum, s) => sum + s.latitude, 0) /
              hubStops.length;
        const centroidLng =
          clusterStops.length > 0
            ? clusterStops.reduce((sum, s) => sum + s.longitude, 0) /
              clusterStops.length
            : hubStops.reduce((sum, s) => sum + s.longitude, 0) /
              hubStops.length;
        return { ...cluster, centroidLat, centroidLng, assignedHub: hub };
      });

      const riderAssignments = this.assignClustersToRiders(
        clustersWithCentroid,
        availableRiders,
        existingStopLoad,
        existingBatchCount,
        maxStopsPerBatch,
      );

      const batchPlans = this.packClustersIntoBatches(
        clustersWithCentroid,
        riderAssignments,
        maxStopsPerBatch,
        stopById,
      );

      for (const plan of batchPlans) {
        allBatchPlans.push({ hub, plan });
        // Update cross-hub load tracking before processing the next hub
        if (plan.assignedRiderId) {
          existingStopLoad.set(
            plan.assignedRiderId,
            (existingStopLoad.get(plan.assignedRiderId) ?? 0) +
              plan.stop_ids.length,
          );
          existingBatchCount.set(
            plan.assignedRiderId,
            (existingBatchCount.get(plan.assignedRiderId) ?? 0) + 1,
          );
        }
      }
    }

    // Phase 2b: Absorb any batches that fall below the admin-specified minimum stop count
    if (dto.minStopsPerBatch) {
      allBatchPlans = this.applyBatchConstraints(
        allBatchPlans,
        dto.minStopsPerBatch,
        maxStopsPerBatch,
        stopById,
      );
    }

    // Phase 3: Create all batches and assign stops in parallel — avoids N serial DB round-trips
    const touchedOrderIds = new Set<string>();
    const createdBatches = await Promise.all(
      allBatchPlans.map(async ({ hub, plan }, idx) => {
        const batch = await this.batches.create({
          batchDate: date,
          assignedHub: hub,
          clusterLabel: idx,
          isManuallyCreated: false,
          isConfirmed: false,
          isRouteOptimized: false,
          stopCount: plan.stop_ids.length,
          ...(plan.assignedRiderId
            ? { assignedRiderId: plan.assignedRiderId }
            : {}),
        });

        await Promise.all(
          plan.stop_ids.map(async (stopId) => {
            const stop = stopById.get(stopId);
            if (!stop) return;
            touchedOrderIds.add(stop.orderId);
            await this.stops.update(stop.id, {
              batchId: batch.id,
              routeSequenceIndex: null,
            });
          }),
        );

        return batch;
      }),
    );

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
        isDispatchable(stop) &&
        isInCurrentTestRunScope(stop),
    );

    // Enrich unassigned stops with order data so the admin can identify and manually assign them
    const pickupBatchByOrderId = new Map(
      refreshedStops
        .filter((stop) => stop.type === 'pickup')
        .map((stop) => [stop.orderId, stop.batchId] as const),
    );
    const enrichedUnassigned = unassignedStops.map((stop) =>
      describeUnassignedStop(
        stop,
        orderById.get(stop.orderId),
        pickupBatchByOrderId.get(stop.orderId),
      ),
    );

    return {
      date,
      batches: createdBatches.map((b) => ({
        ...b,
        batchCode: batchCodeFor(b),
      })),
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
    const [stopRows, allOrders, dateBatches] = await Promise.all([
      this.stops.list(),
      this.orders.list(),
      this.batches.listForDate(date),
    ]);
    const batchById = new Map(dateBatches.map((batch) => [batch.id, batch]));
    // Counted with the same rule generate() batches by, so the preview the
    // admin approves matches the batches they get.
    const batchableOrderIds = new Set(
      allOrders
        .filter((order) => isBatchableStatus(order.currentStatus))
        .map((order) => order.id),
    );
    const stops = stopRows.filter(
      (stop) =>
        BatchService.isStopAvailableForGeneration(stop, date, batchById) &&
        batchableOrderIds.has(stop.orderId) &&
        isInCurrentTestRunScope(stop),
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
    const allBatches = date
      ? await this.batches.listForDate(date.slice(0, 10))
      : await this.batches.list();
    const [stopRows, allOrders, riderProfiles, profiles] = await Promise.all([
      this.stops.list(),
      this.orders.list(),
      this.riderProfiles.list(),
      this.profiles.list(),
    ]);
    // The list is a counter as much as a listing, so it has to agree with
    // previewSummary(): a simulation run sees only its own rows, everyone else
    // only the real ones.
    const batches = scopeToCurrentTestRun(allBatches);
    const allStops = scopeToCurrentTestRun(stopRows);
    const orderById = new Map(
      allOrders.map((order) => [order.id, order] as const),
    );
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
    // A batch's stops always share its test run, so scoping the batch itself is
    // the only check the detail needs.
    const batch = await this.requireBatch(batchId);
    return this.buildBatchDetail(batch);
  }

  /**
   * Every stop on [dateValue] that is waiting for a batch: never batched, or
   * removed from one by hand. The review screen reloads this list rather than
   * remembering removals in memory, which lost them as soon as the admin left
   * the screen, leaving Redo batches as the only way to place them.
   */
  async unassignedStops(dateValue: string) {
    const date = dateValue.slice(0, 10);
    const [stopRows, allOrders] = await Promise.all([
      this.stops.list(),
      this.orders.list(),
    ]);
    const allStops = scopeToCurrentTestRun(stopRows);
    const orderById = new Map(
      allOrders.map((order) => [order.id, order] as const),
    );
    const pickupBatchByOrderId = new Map(
      allStops
        .filter((stop) => stop.type === 'pickup')
        .map((stop) => [stop.orderId, stop.batchId] as const),
    );
    // Same rule as eligibleStops(): what a batch on this date could take in.
    return allStops
      .filter((stop) => {
        const order = orderById.get(stop.orderId);
        return (
          stop.scheduledDate === date &&
          !stop.batchId &&
          order !== undefined &&
          isBatchableStatus(order.currentStatus)
        );
      })
      .sort((left, right) => left.createdAt.localeCompare(right.createdAt))
      .map((stop) =>
        describeUnassignedStop(
          stop,
          orderById.get(stop.orderId),
          pickupBatchByOrderId.get(stop.orderId),
        ),
      );
  }

  async eligibleStops(batchId: string) {
    const batch = await this.requireEditableBatch(batchId);
    const [stopRows, allOrders, profiles] = await Promise.all([
      this.stops.list(),
      this.orders.list(),
      this.profiles.list(),
    ]);
    // Same rule as generate(): an untagged batch must not be offered a
    // simulation stop, and vice versa.
    const allStops = scopeToCurrentTestRun(stopRows);
    const orderById = new Map(
      allOrders.map((order) => [order.id, order] as const),
    );
    const pickupStopByOrderId = new Map(
      allStops
        .filter((stop) => stop.type === 'pickup')
        .map((stop) => [stop.orderId, stop] as const),
    );
    const profileById = new Map(
      profiles.map((profile) => [profile.id, profile] as const),
    );

    return allStops
      .filter((stop) => {
        const order = orderById.get(stop.orderId);
        return (
          stop.scheduledDate === batch.batchDate &&
          stop.assignedHub === batch.assignedHub &&
          !stop.batchId &&
          order !== undefined &&
          isBatchableStatus(order.currentStatus)
        );
      })
      .map((stop) => {
        const order = orderById.get(stop.orderId);
        const pickupStop = pickupStopByOrderId.get(stop.orderId);
        return {
          ...stop,
          referenceCode: order?.referenceCode,
          recipientName: order?.recipientName,
          senderName: pickupStop?.contactName,
          senderContact: pickupStop?.contactNumber,
          orderedByName: order
            ? profileById.get(order.senderId)?.fullName
            : undefined,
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
    const nextRiderId =
      dto.assignedRiderId ??
      (dto.isConfirmed ? batch.assignedRiderId : undefined);
    if (nextRiderId) await this.requireAssignableRider(nextRiderId);
    const hadAssignedRiderId = batch.assignedRiderId;
    const wasConfirmed = batch.isConfirmed;

    if (dto.isConfirmed && !dto.assignedRiderId && !batch.assignedRiderId) {
      throw new BadRequestException(
        'A rider must be assigned before confirming a batch.',
      );
    }

    // Unconfirming is not a field you can set. It has to check that no rider
    // has started the batch, walk every order back to `batched`, and tell the
    // rider the work is on hold — none of which this method does. Flipping the
    // flag here would leave the orders stranded at `assigned` on a batch that
    // claims to be a draft, which is a worse state than the one the admin was
    // trying to get out of.
    if (dto.isConfirmed === false) {
      throw new BadRequestException(
        'Undo the confirmation before changing this batch.',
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
        if (
          order &&
          (isBatchableStatus(order.currentStatus) ||
            order.currentStatus === 'batched')
        ) {
          if (isBatchableStatus(order.currentStatus)) {
            await this.transitionOrder(order.id, 'batched');
          }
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

  /**
   * Undo a confirmation, returning the batch to the editable draft state.
   *
   * Confirming used to be a one-way door: every edit path guards on
   * `isConfirmed`, so an admin who confirmed the wrong batch, or confirmed it
   * onto the wrong rider, had no way back. The only workaround was cancelling
   * every order on the batch, which destroys real bookings to fix an
   * administrative slip.
   *
   * This is the inverse of the `isConfirmed: true` half of `update`: the batch
   * goes back to unconfirmed and its orders walk back from `assigned` to
   * `batched`, which is where confirming found them. Stops are left exactly as
   * they are — they still belong to the batch, and the route sequence computed
   * for them is still valid — so a re-confirm is a single call and not a
   * rebuild.
   *
   * The rider keeps the assignment. Unconfirming is how an admin reaches the
   * edit paths, and reassigning is a separate, explicit `PATCH`; clearing the
   * rider here would silently turn "let me fix the stop list" into "lose the
   * rider I picked".
   */
  async unconfirm(batchId: string) {
    const batch = await this.requireBatch(batchId);

    if (!batch.isConfirmed) {
      throw new BadRequestException(
        'This batch is not confirmed, so there is nothing to undo.',
      );
    }

    const batchStops = (await this.stops.list()).filter(
      (stop) => stop.batchId === batch.id,
    );
    const orderIds = [...new Set(batchStops.map((stop) => stop.orderId))];
    const orders = (
      await Promise.all(orderIds.map((orderId) => this.orders.getById(orderId)))
    ).filter((order): order is Order => order != null);

    if (BatchService.hasBatchStarted(batchStops, orders)) {
      throw new BadRequestException(
        'This batch is already underway, so the confirmation can\'t be undone. Cancel the affected bookings instead.',
      );
    }

    const savedBatch = await this.batches.update(batch.id, {
      isConfirmed: false,
    });

    // Only orders confirming actually moved. Anything else on the batch — a
    // cancelled order, or one left at `batched` because it was already there —
    // is not ours to rewind, and `assigned -> batched` is the one edge the
    // transition table opens for this.
    for (const order of orders) {
      if (order.currentStatus === 'assigned') {
        await this.transitionOrder(order.id, 'batched');
      }
    }

    await this.notifyBatchUnconfirmed(savedBatch);

    return savedBatch;
  }

  async split(batchId: string, dto: SplitBatchDto) {
    const batch = await this.requireEditableBatch(batchId);
    if (batch.assignedRiderId)
      await this.requireAssignableRider(batch.assignedRiderId);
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
    await this.assertSplitKeepsSameDayPairs(batchStops, stopIds);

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

  /**
   * A same-day order's pickup and delivery must ride in the same batch: the
   * rider cannot deliver a parcel they never collected, and a pickup with no
   * delivery strands it. `moveStop` guards this per stop; a split moves many
   * stops at once, so it refuses any selection that takes one half of a pair
   * sitting in this batch without the other. Rejecting rather than pulling the
   * partner along keeps the new batch exactly what the admin selected.
   */
  private async assertSplitKeepsSameDayPairs(
    batchStops: Stop[],
    selectedStopIds: Set<string>,
  ) {
    const stopsByOrderId = new Map<string, Stop[]>();
    for (const stop of batchStops) {
      const group = stopsByOrderId.get(stop.orderId) ?? [];
      group.push(stop);
      stopsByOrderId.set(stop.orderId, group);
    }

    const separatedReferences: string[] = [];
    for (const [orderId, stops] of stopsByOrderId) {
      const pickup = stops.find((stop) => stop.type === 'pickup');
      const delivery = stops.find((stop) => stop.type === 'delivery');
      if (!pickup || !delivery) continue;
      if (selectedStopIds.has(pickup.id) === selectedStopIds.has(delivery.id)) {
        continue;
      }
      const order = await this.orders.getById(orderId);
      if (!order || order.preferredPickupDate !== order.preferredDeliveryDate) {
        continue;
      }
      separatedReferences.push(order.referenceCode);
    }

    if (separatedReferences.length > 0) {
      throw new BadRequestException(
        `Same-day pickup and delivery must stay in the same batch. Select both stops or neither for ${separatedReferences.join(', ')}.`,
      );
    }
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

    const mergedRiderId =
      targetBatch.assignedRiderId ?? sourceBatch.assignedRiderId;
    if (mergedRiderId) await this.requireAssignableRider(mergedRiderId);

    for (const stop of sourceStops) {
      await this.stops.update(stop.id, {
        batchId: targetBatch.id,
        routeSequenceIndex: null,
      });
    }

    await this.batches.update(targetBatch.id, {
      assignedRiderId:
        targetBatch.assignedRiderId ?? sourceBatch.assignedRiderId,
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
        'Only draft batches can be edited.',
      );
    }
    if (targetBatch?.isConfirmed) {
      throw new BadRequestException(
        'Only draft batches can receive stops.',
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

    if (
      dto.targetBatchId === undefined &&
      dto.routeSequenceIndex === undefined
    ) {
      throw new BadRequestException(
        'No changes to save.',
      );
    }

    // Same-day order: delivery cannot be added to a batch that does not already
    // contain its pickup — the rider would have nothing to collect first.
    if (stop.type === 'delivery' && targetBatch) {
      const order = await this.orders.getById(stop.orderId);
      if (order && order.preferredPickupDate === order.preferredDeliveryDate) {
        const allStops = await this.stops.list();
        const pickupStop = allStops.find(
          (s) => s.orderId === stop.orderId && s.type === 'pickup',
        );
        if (!pickupStop || pickupStop.batchId !== targetBatch.id) {
          throw new BadRequestException(
            'For same-day bookings, the pickup must be in the batch before the delivery can be added.',
          );
        }
      }
    }

    const updatedStop = await this.stops.update(stop.id, {
      batchId:
        dto.targetBatchId === undefined ? stop.batchId : dto.targetBatchId,
      routeSequenceIndex:
        dto.routeSequenceIndex ??
        (dto.targetBatchId === undefined ? stop.routeSequenceIndex : null),
    });

    // Same-day order cascade: when a pickup is moved out of its batch (or to a
    // different batch), the corresponding delivery in the same source batch must
    // follow — the rider cannot deliver something they never picked up.
    const pickupBatchChanged =
      stop.type === 'pickup' &&
      dto.targetBatchId !== undefined &&
      dto.targetBatchId !== sourceBatch?.id;
    if (pickupBatchChanged && sourceBatch) {
      const order = await this.orders.getById(stop.orderId);
      if (order && order.preferredPickupDate === order.preferredDeliveryDate) {
        const allStops = await this.stops.list();
        const deliveryStop = allStops.find(
          (s) =>
            s.orderId === stop.orderId &&
            s.type === 'delivery' &&
            s.batchId === sourceBatch.id,
        );
        if (deliveryStop) {
          await this.stops.update(deliveryStop.id, {
            batchId: dto.targetBatchId,
            routeSequenceIndex: null,
          });
          if (targetBatch) {
            await this.refreshBatchStopCount(targetBatch.id);
          }
        }
      }
    }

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
    const deliveryCount = stops.filter(
      (stop) => stop.type === 'delivery',
    ).length;
    const relatedOrders = stops
      .map((stop) => orderById.get(stop.orderId))
      .filter((order): order is Order => order != null);
    const rider = batch.assignedRiderId
      ? riderById.get(batch.assignedRiderId)
      : undefined;
    const riderProfile = rider ? profileById.get(rider.profileId) : undefined;

    const { status, statusLabel } = BatchService.deriveBatchStatus(
      batch,
      stops,
      relatedOrders,
    );

    const centroidLat =
      stops.length > 0
        ? stops.reduce((sum, s) => sum + s.latitude, 0) / stops.length
        : undefined;
    const centroidLng =
      stops.length > 0
        ? stops.reduce((sum, s) => sum + s.longitude, 0) / stops.length
        : undefined;

    return {
      ...batch,
      batchCode: batchCodeFor(batch),
      stops,
      status,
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
