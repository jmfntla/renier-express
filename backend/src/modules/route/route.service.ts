import { Injectable, Logger, NotFoundException } from '@nestjs/common';
import { execFileSync } from 'child_process';
import { writeFileSync, unlinkSync } from 'fs';
import { join } from 'path';
import { tmpdir } from 'os';
import { BatchRepository } from '../../repositories/batch.repository';
import { OrderRepository } from '../../repositories/order.repository';
import { RiderProfileRepository } from '../../repositories/rider-profile.repository';
import { StopRepository } from '../../repositories/stop.repository';
import { Profile, Stop } from '../../store/types';
import { NotificationService } from '../notification/notification.service';
import { philippineDateKey } from '../../common/utils/philippine-time';

interface RouteCandidateStop {
  id: string;
  orderId: string;
  type: Stop['type'];
  latitude: number;
  longitude: number;
}

interface RoutePlan {
  orderedStopIds: string[];
  totalDistanceKm: number;
  estimatedDurationHours: number;
}

interface RoutePrecedencePair {
  pickupStopId: string;
  deliveryStopId: string;
}

@Injectable()
export class RouteService {
  private readonly logger = new Logger(RouteService.name);

  private static batchCodeFor(batch: {
    batchDate: string;
    assignedHub: string;
    clusterLabel: number;
  }): string {
    const datePart = batch.batchDate.replace(/-/g, '').slice(0, 8);
    const hubPart = batch.assignedHub === 'makati' ? 'MKT' : 'BUL';
    const seqPart = String(batch.clusterLabel + 1).padStart(2, '0');
    return `RE-${datePart}-${hubPart}-${seqPart}`;
  }

  constructor(
    private readonly batches: BatchRepository,
    private readonly orders: OrderRepository,
    private readonly stops: StopRepository,
    private readonly riderProfiles: RiderProfileRepository,
    private readonly notificationService: NotificationService,
  ) {}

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

  private buildFallbackOptimization(
    stops: RouteCandidateStop[],
    depot: { latitude: number; longitude: number },
  ) {
    const remaining = [...stops];
    const orderedStopIds: string[] = [];
    let currentLat = depot.latitude;
    let currentLng = depot.longitude;

    while (remaining.length > 0) {
      let closestIndex = -1;
      let closestDistance = Number.POSITIVE_INFINITY;

      for (let index = 0; index < remaining.length; index += 1) {
        const stop = remaining[index];
        const pickupStillPending =
          stop.type === 'delivery' &&
          remaining.some(
            (candidate) =>
              candidate.orderId === stop.orderId && candidate.type === 'pickup',
          );
        if (pickupStillPending) {
          continue;
        }

        const distance = this.haversineKm(
          currentLat,
          currentLng,
          stop.latitude,
          stop.longitude,
        );
        if (distance < closestDistance) {
          closestDistance = distance;
          closestIndex = index;
        }
      }

      if (closestIndex == -1) {
        closestIndex = 0;
      }

      const nextStop = remaining.splice(closestIndex, 1)[0];
      orderedStopIds.push(nextStop.id);
      currentLat = nextStop.latitude;
      currentLng = nextStop.longitude;
    }

    return {
      ordered_stop_ids: orderedStopIds,
      total_distance_km: 0,
      estimated_duration_hours: 0,
    };
  }

  private buildDepot(assignedHub: string) {
    return assignedHub === 'bulacan'
      ? { latitude: 14.7946, longitude: 120.8799, label: 'Bulacan Hub' }
      : { latitude: 14.5547, longitude: 121.0244, label: 'Makati Hub' };
  }

  private buildPrecedencePairs(
    stops: RouteCandidateStop[],
  ): RoutePrecedencePair[] {
    const pairs: RoutePrecedencePair[] = [];
    const stopByOrderId = new Map<
      string,
      { pickupStopId?: string; deliveryStopId?: string }
    >();

    for (const stop of stops) {
      const current = stopByOrderId.get(stop.orderId) ?? {};
      if (stop.type === 'pickup') {
        current.pickupStopId = stop.id;
      } else if (stop.type === 'delivery') {
        current.deliveryStopId = stop.id;
      }
      stopByOrderId.set(stop.orderId, current);
    }

    for (const value of stopByOrderId.values()) {
      if (value.pickupStopId && value.deliveryStopId) {
        pairs.push({
          pickupStopId: value.pickupStopId,
          deliveryStopId: value.deliveryStopId,
        });
      }
    }

    return pairs;
  }

  private normalizeOrderedStopIds(
    orderedStopIds: string[],
    allStopIds: string[],
  ): string[] {
    const seen = new Set<string>();
    const normalized: string[] = [];

    for (const stopId of orderedStopIds) {
      if (!allStopIds.includes(stopId) || seen.has(stopId)) {
        continue;
      }
      normalized.push(stopId);
      seen.add(stopId);
    }

    for (const stopId of allStopIds) {
      if (!seen.has(stopId)) {
        normalized.push(stopId);
      }
    }

    return normalized;
  }

  private enforcePrecedence(
    orderedStopIds: string[],
    pairs: RoutePrecedencePair[],
  ): string[] {
    const adjusted = [...orderedStopIds];
    let changed = true;

    while (changed) {
      changed = false;
      for (const pair of pairs) {
        const pickupIndex = adjusted.indexOf(pair.pickupStopId);
        const deliveryIndex = adjusted.indexOf(pair.deliveryStopId);
        if (
          pickupIndex === -1 ||
          deliveryIndex === -1 ||
          pickupIndex < deliveryIndex
        ) {
          continue;
        }

        const [pickupStopId] = adjusted.splice(pickupIndex, 1);
        const targetIndex = adjusted.indexOf(pair.deliveryStopId);
        adjusted.splice(targetIndex, 0, pickupStopId);
        changed = true;
      }
    }

    return adjusted;
  }

  private recalculateRouteMetrics(
    orderedStopIds: string[],
    stopById: Map<string, RouteCandidateStop>,
    depot: { latitude: number; longitude: number },
  ) {
    let totalDistanceKm = 0;
    let currentLat = depot.latitude;
    let currentLng = depot.longitude;

    for (const stopId of orderedStopIds) {
      const stop = stopById.get(stopId);
      if (!stop) {
        continue;
      }
      totalDistanceKm += this.haversineKm(
        currentLat,
        currentLng,
        stop.latitude,
        stop.longitude,
      );
      currentLat = stop.latitude;
      currentLng = stop.longitude;
    }

    const estimatedDurationHours =
      totalDistanceKm / 20 + orderedStopIds.length * 0.08;

    return {
      totalDistanceKm: Number(totalDistanceKm.toFixed(2)),
      estimatedDurationHours: Number(estimatedDurationHours.toFixed(2)),
    };
  }

  private async buildRoutePlan(
    batchIdOrBatch:
      | string
      | {
          id: string;
          assignedHub: string;
          assignedRiderId?: string;
          batchDate: string;
        },
  ): Promise<{
    batchDate: string;
    assignedRiderId?: string;
    orderedStopIds: string[];
    totalDistanceKm: number;
    estimatedDurationHours: number;
    orderIds: string[];
  }> {
    let batch: {
      id: string;
      assignedHub: string;
      assignedRiderId?: string;
      batchDate: string;
    };
    if (typeof batchIdOrBatch === 'string') {
      const found = await this.batches.getById(batchIdOrBatch);
      if (!found) {
        throw new NotFoundException('Batch not found');
      }
      batch = found;
    } else {
      batch = batchIdOrBatch;
    }

    const stops = (await this.stops.list()).filter(
      (stop) => stop.batchId === batch.id,
    );
    const depot = this.buildDepot(batch.assignedHub);
    const routeStops: RouteCandidateStop[] = stops.map((stop) => ({
      id: stop.id,
      orderId: stop.orderId,
      type: stop.type,
      latitude: stop.latitude,
      longitude: stop.longitude,
    }));
    const precedencePairs = this.buildPrecedencePairs(routeStops);
    const inputPath = join(tmpdir(), `renier-route-${Date.now()}.json`);

    writeFileSync(
      inputPath,
      JSON.stringify({
        hub: { lat: depot.latitude, lng: depot.longitude },
        stops: routeStops.map((stop) => ({
          id: stop.id,
          lat: stop.latitude,
          lng: stop.longitude,
        })),
        precedence_pairs: precedencePairs,
      }),
    );

    let rawOutput: {
      ordered_stop_ids: string[];
      total_distance_km: number;
      estimated_duration_hours: number;
    };

    try {
      const scriptPath = join(process.cwd(), 'python', 'optimize.py');
      const pythonCommand = process.platform === 'win32' ? 'python' : 'python3';
      const raw = execFileSync(
        pythonCommand,
        [scriptPath, '--input', inputPath],
        {
          encoding: 'utf8',
          shell: process.platform === 'win32',
        },
      );
      rawOutput = JSON.parse(raw) as {
        ordered_stop_ids: string[];
        total_distance_km: number;
        estimated_duration_hours: number;
      };
    } catch (error) {
      this.logger.warn(
        `Python route optimization unavailable for batch ${batch.id}, using JS fallback: ${String(error)}`,
      );
      rawOutput = this.buildFallbackOptimization(routeStops, depot);
    } finally {
      try {
        unlinkSync(inputPath);
      } catch {
        // Ignore cleanup failures for temp input files.
      }
    }

    const stopById = new Map(
      routeStops.map((stop) => [stop.id, stop] as const),
    );
    const normalizedOrder = this.normalizeOrderedStopIds(
      rawOutput.ordered_stop_ids,
      routeStops.map((stop) => stop.id),
    );
    const precedenceSafeOrder = this.enforcePrecedence(
      normalizedOrder,
      precedencePairs,
    );
    const metrics = this.recalculateRouteMetrics(
      precedenceSafeOrder,
      stopById,
      depot,
    );

    return {
      batchDate: batch.batchDate,
      assignedRiderId: batch.assignedRiderId,
      orderedStopIds: precedenceSafeOrder,
      totalDistanceKm: metrics.totalDistanceKm,
      estimatedDurationHours: metrics.estimatedDurationHours,
      orderIds: [...new Set(stops.map((stop) => stop.orderId))],
    };
  }

  async seedDraftRoute(
    batchIdOrBatch:
      | string
      | {
          id: string;
          assignedHub: string;
          assignedRiderId?: string;
          batchDate: string;
        },
  ): Promise<RoutePlan> {
    const plan = await this.buildRoutePlan(batchIdOrBatch);

    for (let index = 0; index < plan.orderedStopIds.length; index += 1) {
      await this.stops.update(plan.orderedStopIds[index], {
        routeSequenceIndex: index,
      });
    }

    return {
      orderedStopIds: plan.orderedStopIds,
      totalDistanceKm: plan.totalDistanceKm,
      estimatedDurationHours: plan.estimatedDurationHours,
    };
  }

  async optimize(batchId: string) {
    const plan = await this.buildRoutePlan(batchId);

    for (let index = 0; index < plan.orderedStopIds.length; index += 1) {
      await this.stops.update(plan.orderedStopIds[index], {
        routeSequenceIndex: index,
      });
    }
    await this.batches.update(batchId, {
      isRouteOptimized: true,
      totalDistanceKm: plan.totalDistanceKm,
      estimatedDurationHours: plan.estimatedDurationHours,
    });

    if (plan.assignedRiderId) {
      const riderProfile = await this.riderProfiles.getById(
        plan.assignedRiderId,
      );
      if (riderProfile) {
        this.notificationService.notify(
          riderProfile.profileId,
          'Route optimized',
          `Your route for batch ${batchId} is ready.`,
          { batchId, orderedStopIds: plan.orderedStopIds },
          true,
        );
      }
    }

    for (const orderId of plan.orderIds) {
      const order = await this.orders.getById(orderId);
      if (!order) {
        continue;
      }

      this.notificationService.notify(
        order.senderId,
        'Route scheduled',
        `Order ${order.referenceCode} is on an optimized route for ${plan.batchDate}.`,
        { orderId: order.id, batchId },
      );
    }

    return {
      batchId,
      orderedStopIds: plan.orderedStopIds,
      totalDistanceKm: plan.totalDistanceKm,
      estimatedDurationHours: plan.estimatedDurationHours,
    };
  }

  async riderToday(user: Profile) {
    const rider = await this.riderProfiles.getByProfileId(user.id);
    if (!rider) {
      throw new NotFoundException('Rider profile not found');
    }

    const override = process.env['DEV_DATE_OVERRIDE']?.trim();
    const today =
      override && /^\d{4}-\d{2}-\d{2}$/.test(override)
        ? override
        : philippineDateKey();
    const batches = await this.batches.listForRider(rider.id, today);
    const allStops = await this.stops.list();
    const allOrders = await this.orders.list();
    const ordersById = new Map(allOrders.map((order) => [order.id, order]));

    return batches.map((batch) => ({
      ...batch,
      batchCode: RouteService.batchCodeFor(batch),
      stops: allStops
        .filter((stop) => stop.batchId === batch.id)
        .sort(
          (a, b) =>
            (a.routeSequenceIndex ?? 999) - (b.routeSequenceIndex ?? 999),
        )
        .map((stop) => {
          const order = ordersById.get(stop.orderId);
          return {
            ...stop,
            orderStatus: order?.currentStatus,
            referenceCode: order?.referenceCode,
          };
        }),
    }));
  }
}
