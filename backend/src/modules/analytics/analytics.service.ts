import { BadRequestException, Injectable } from '@nestjs/common';
import { STATUS_TRANSITIONS } from '../../common/constants/status-transitions';
import type { OrderStatus } from '../../store/types';
import { AiTrainingDataRepository } from '../../repositories/ai-training-data.repository';
import { BatchRepository } from '../../repositories/batch.repository';
import { OrderStatusHistoryRepository } from '../../repositories/order-status-history.repository';
import { OrderRepository } from '../../repositories/order.repository';
import { ProfileRepository } from '../../repositories/profile.repository';
import { RiderProfileRepository } from '../../repositories/rider-profile.repository';
import { StopRepository } from '../../repositories/stop.repository';
import { scopeToCurrentTestRun } from '../../common/test-run-scope';
import {
  addDaysToDateKey,
  philippineDateKey,
} from '../../common/utils/philippine-time';

const RECENT_ACTIVITY_LIMIT = 10;

const KNOWN_ORDER_STATUSES = Object.keys(STATUS_TRANSITIONS) as OrderStatus[];

/**
 * An omitted query parameter and one sent empty (`?to=`) mean the same thing:
 * no bound. Express hands the second one through as `''`, which sorts below
 * every date key and would otherwise make `?to=` export nothing at all.
 */
function blankToUndefined(value?: string): string | undefined {
  const trimmed = value?.trim();
  return trimmed ? trimmed : undefined;
}

/**
 * Parse the export's optional `status` filter: a comma-separated list of order
 * statuses, or nothing at all for every status.
 *
 * An unrecognised status is rejected rather than ignored. Silently dropping it
 * would hand back an export that looks complete and is not, which is the whole
 * shape of the bug this filter exists to help with.
 */
export function parseExportStatusFilter(
  raw?: string,
): OrderStatus[] | undefined {
  if (raw === undefined) {
    return undefined;
  }

  const requested = raw
    .split(',')
    .map((value) => value.trim().toLowerCase())
    .filter((value) => value.length > 0);

  if (requested.length === 0) {
    return undefined;
  }

  const unknown = requested.filter(
    (value) => !KNOWN_ORDER_STATUSES.includes(value as OrderStatus),
  );
  if (unknown.length > 0) {
    throw new BadRequestException(
      `Unknown order status: ${unknown.join(', ')}. ` +
        `Expected one of: ${KNOWN_ORDER_STATUSES.join(', ')}.`,
    );
  }

  return [...new Set(requested)] as OrderStatus[];
}

/**
 * Name the download after what it actually contains.
 *
 * The old name was `orders-all-to-today.csv` for an unparameterised export,
 * which described neither the rows it held nor the window it had quietly
 * applied. Every branch here states its real bounds, so a file sitting in a
 * downloads folder a week later still says what it is.
 */
export function exportOrdersCsvFilename(
  from?: string,
  to?: string,
  status?: string,
): string {
  const parts = ['orders'];
  const lowerBound = blankToUndefined(from);
  const upperBound = blankToUndefined(to);

  if (lowerBound && upperBound) {
    parts.push(`${lowerBound}-to-${upperBound}`);
  } else if (lowerBound) {
    parts.push(`from-${lowerBound}`);
  } else if (upperBound) {
    parts.push(`through-${upperBound}`);
  } else {
    parts.push('all');
  }

  const statuses = parseExportStatusFilter(status);
  if (statuses) {
    parts.push(`status-${statuses.join('+')}`);
  }

  return `${parts.join('-')}.csv`;
}

@Injectable()
export class AnalyticsService {
  constructor(
    private readonly orders: OrderRepository,
    private readonly stops: StopRepository,
    private readonly batches: BatchRepository,
    private readonly profiles: ProfileRepository,
    private readonly riderProfiles: RiderProfileRepository,
    private readonly trainingData: AiTrainingDataRepository,
    private readonly history: OrderStatusHistoryRepository,
  ) {}

  async dashboard(from?: string, to?: string) {
    const [
      orderRows,
      stopRows,
      batchRows,
      allRiders,
      allProfiles,
      trainingDataCount,
      recentHistory,
    ] = await Promise.all([
      this.orders.list(),
      this.stops.list(),
      this.batches.list(),
      this.riderProfiles.list(),
      this.profiles.list(),
      // Not scoped: the bundled ML dataset is deliberately untagged and shared.
      this.trainingData.count(),
      // Ten rows, ordered by the database. This used to be the entire
      // order_status_history table, loaded and sorted in Node.
      this.history.listRecent(RECENT_ACTIVITY_LIMIT),
    ]);

    // Every counter below has to agree with what batching will actually do, so
    // simulation rows stay invisible to ordinary requests.
    const orders = scopeToCurrentTestRun(orderRows);
    const stops = scopeToCurrentTestRun(stopRows);
    const batches = scopeToCurrentTestRun(batchRows);

    const today = philippineDateKey();
    const effectiveTo = to ?? today;
    const effectiveFrom = from ?? addDaysToDateKey(effectiveTo, -6);
    const weeklyDates = Array.from({ length: 7 }, (_, index) =>
      addDaysToDateKey(effectiveTo, index - 6),
    );

    const scopedOrders =
      from || to
        ? orders.filter(
            (order) =>
              order.preferredDeliveryDate >= effectiveFrom &&
              order.preferredDeliveryDate <= effectiveTo,
          )
        : orders;

    const deliveryStopByOrderId = new Map(
      stops
        .filter((stop) => stop.type === 'delivery')
        .map((stop) => [stop.orderId, stop] as const),
    );
    const batchById = new Map(
      batches.map((batch) => [batch.id, batch] as const),
    );
    const riderById = new Map(
      allRiders.map((rider) => [rider.id, rider] as const),
    );
    const profileById = new Map(
      allProfiles.map((profile) => [profile.id, profile] as const),
    );
    const stopCountByBatchId = new Map<string, number>();
    for (const stop of stops) {
      if (stop.batchId) {
        stopCountByBatchId.set(
          stop.batchId,
          (stopCountByBatchId.get(stop.batchId) ?? 0) + 1,
        );
      }
    }

    const leaderboard = new Map<
      string,
      { riderProfileId: string; riderName: string; completedDeliveries: number }
    >();

    for (const order of scopedOrders.filter(
      (item) => item.currentStatus === 'delivered',
    )) {
      const deliveryStop = deliveryStopByOrderId.get(order.id);
      if (!deliveryStop?.batchId) {
        continue;
      }

      const batch = batchById.get(deliveryStop.batchId);
      if (!batch?.assignedRiderId) {
        continue;
      }

      const riderProfile = riderById.get(batch.assignedRiderId);
      const riderUser = riderProfile
        ? profileById.get(riderProfile.profileId)
        : undefined;
      if (!riderProfile || !riderUser) {
        continue;
      }

      const current = leaderboard.get(riderProfile.id) ?? {
        riderProfileId: riderProfile.id,
        riderName: riderUser.fullName,
        completedDeliveries: 0,
      };
      current.completedDeliveries += 1;
      leaderboard.set(riderProfile.id, current);
    }

    const todaysDeliveryOrders = orders.filter(
      (order) => order.preferredDeliveryDate === today,
    );
    const todaysBatches = batches.filter((batch) => batch.batchDate === today);
    // Precomputed in one pass rather than scanning every stop per batch.
    const openStopCountByBatchId = new Map<string, number>();
    for (const stop of stops) {
      if (stop.batchId && !stop.isCompleted) {
        openStopCountByBatchId.set(
          stop.batchId,
          (openStopCountByBatchId.get(stop.batchId) ?? 0) + 1,
        );
      }
    }
    const activeBatches = todaysBatches.filter(
      (batch) => (openStopCountByBatchId.get(batch.id) ?? 0) > 0,
    ).length;
    const pendingBookings = orders.filter((order) => {
      if (order.preferredDeliveryDate < today) {
        return false;
      }
      const deliveryStop = deliveryStopByOrderId.get(order.id);
      if (!deliveryStop?.batchId) {
        return order.currentStatus === 'confirmed';
      }

      const batch = batchById.get(deliveryStop.batchId);
      return (
        batch != null &&
        !batch.isConfirmed &&
        ['confirmed', 'batched'].includes(order.currentStatus)
      );
    }).length;

    const orderById = new Map(
      orders.map((order) => [order.id, order] as const),
    );
    const recentActivity = recentHistory.map((entry) => {
      const order = orderById.get(entry.orderId);
      return {
        id: entry.id,
        orderId: entry.orderId,
        referenceCode: order?.referenceCode ?? '',
        fromStatus: entry.fromStatus,
        toStatus: entry.toStatus,
        remarks: entry.remarks,
        createdAt: entry.createdAt,
      };
    });

    const recentBatches = batches.filter(
      (batch) =>
        batch.batchDate >= effectiveFrom && batch.batchDate <= effectiveTo,
    );
    const averageStopsPerBatch =
      recentBatches.length === 0
        ? 0
        : Math.round(
            (recentBatches.reduce(
              (sum, batch) =>
                sum + (stopCountByBatchId.get(batch.id) ?? batch.stopCount),
              0,
            ) /
              recentBatches.length) *
              10,
          ) / 10;

    // One pass over stops, not one pass per rider: this was O(riders × stops).
    const completionsByRider = new Map<string, number>();
    for (const stop of stops) {
      if (
        stop.type !== 'delivery' ||
        !stop.isCompleted ||
        !stop.completedAt ||
        stop.completedAt.slice(0, 10) < effectiveFrom ||
        stop.completedAt.slice(0, 10) > effectiveTo
      ) {
        continue;
      }
      // Prefer the rider recorded on the stop itself; fall back to the batch
      // assignment for rows completed before that column existed.
      const riderId =
        stop.completedByRiderId ??
        (stop.batchId
          ? batchById.get(stop.batchId)?.assignedRiderId
          : undefined);
      if (!riderId) {
        continue;
      }
      completionsByRider.set(
        riderId,
        (completionsByRider.get(riderId) ?? 0) + 1,
      );
    }

    const riderActivity = [...leaderboard.values()].map((item) => ({
      riderProfileId: item.riderProfileId,
      riderName: item.riderName,
      completedDeliveries: completionsByRider.get(item.riderProfileId) ?? 0,
    }));

    const completedOrders = scopedOrders.filter(
      (order) => order.currentStatus === 'delivered',
    ).length;
    const inTransitOrders = scopedOrders.filter((order) =>
      ['in_transit', 'out_for_delivery'].includes(order.currentStatus),
    ).length;
    const failedOrders = scopedOrders.filter(
      (order) => order.currentStatus === 'failed_attempt',
    ).length;

    return {
      totalDeliveriesToday: todaysDeliveryOrders.length,
      activeBatches,
      availableRiders: allRiders.filter((rider) => rider.isAvailable).length,
      pendingBookings,
      recentActivity,
      batchEfficiency: {
        averageStopsPerBatch,
        batchCount: recentBatches.length,
      },
      riderActivity,
      totalOrders: scopedOrders.length,
      completedOrders,
      inTransitOrders,
      failedOrders,
      trainingDataCount,
      todaysSummary: {
        date: today,
        ordersToday: orders.filter(
          (order) => order.preferredDeliveryDate === today,
        ).length,
        completedToday: orders.filter(
          (order) =>
            order.preferredDeliveryDate === today &&
            order.currentStatus === 'delivered',
        ).length,
        inTransitToday: orders.filter(
          (order) =>
            order.preferredDeliveryDate === today &&
            ['in_transit', 'out_for_delivery'].includes(order.currentStatus),
        ).length,
        failedToday: orders.filter(
          (order) =>
            order.preferredDeliveryDate === today &&
            order.currentStatus === 'failed_attempt',
        ).length,
      },
      completionRatePercent:
        scopedOrders.length === 0
          ? 0
          : Math.round((completedOrders / scopedOrders.length) * 100),
      weeklyVolume: weeklyDates.map((date) => ({
        date,
        orderCount: orders.filter(
          (order) => order.preferredDeliveryDate === date,
        ).length,
      })),
      riderLeaderboard: [...leaderboard.values()].sort(
        (left, right) => right.completedDeliveries - left.completedDeliveries,
      ),
      dateRange: { from: effectiveFrom, to: effectiveTo },
    };
  }

  async riderDetail(riderId: string, from?: string, to?: string) {
    const today = philippineDateKey();
    const effectiveTo = to ?? today;
    const effectiveFrom = from ?? addDaysToDateKey(effectiveTo, -6);

    const [orderRows, stopRows, batchRows, allRiders, allProfiles] =
      await Promise.all([
        this.orders.list(),
        this.stops.list(),
        this.batches.list(),
        this.riderProfiles.list(),
        this.profiles.list(),
      ]);

    const orders = scopeToCurrentTestRun(orderRows);
    const stops = scopeToCurrentTestRun(stopRows);
    const batches = scopeToCurrentTestRun(batchRows);

    const riderProfile = allRiders.find((r) => r.id === riderId);
    if (!riderProfile) {
      return null;
    }
    const riderUser = allProfiles.find((p) => p.id === riderProfile.profileId);

    const riderBatches = batches.filter((b) => b.assignedRiderId === riderId);
    const riderBatchIds = new Set(riderBatches.map((b) => b.id));

    const riderDeliveryStops = stops.filter(
      (s) =>
        s.type === 'delivery' &&
        s.batchId != null &&
        riderBatchIds.has(s.batchId) &&
        s.completedAt != null &&
        s.completedAt.slice(0, 10) >= effectiveFrom &&
        s.completedAt.slice(0, 10) <= effectiveTo,
    );

    const completedDeliveries = riderDeliveryStops.filter(
      (s) => s.isCompleted,
    ).length;

    const riderOrderIds = new Set(riderDeliveryStops.map((s) => s.orderId));
    const failedAttempts = orders.filter(
      (o) => riderOrderIds.has(o.id) && o.currentStatus === 'failed_attempt',
    ).length;

    const totalAttempts = completedDeliveries + failedAttempts;
    const completionRate =
      totalAttempts === 0
        ? 0
        : Math.round((completedDeliveries / totalAttempts) * 100);

    // Per-day breakdown for the range
    const dateRange: string[] = [];
    let cursor = effectiveFrom;
    while (cursor <= effectiveTo) {
      dateRange.push(cursor);
      cursor = addDaysToDateKey(cursor, 1);
    }

    const deliveriesByDate = dateRange.map((date) => ({
      date,
      count: riderDeliveryStops.filter(
        (s) => s.isCompleted && s.completedAt?.slice(0, 10) === date,
      ).length,
    }));

    const batchesAssigned = riderBatches.filter(
      (b) => b.batchDate >= effectiveFrom && b.batchDate <= effectiveTo,
    ).length;

    return {
      riderProfileId: riderId,
      riderName: riderUser?.fullName ?? 'Unknown Rider',
      completedDeliveries,
      failedAttempts,
      completionRate,
      deliveriesByDate,
      batchesAssigned,
      dateRange: { from: effectiveFrom, to: effectiveTo },
    };
  }

  async exportOrdersCsv(
    from?: string,
    to?: string,
    status?: string,
  ): Promise<string> {
    // `preferredDeliveryDate` is a *scheduled* date, not a record of something
    // that already happened, and bookings are made days ahead. A default
    // window that ends today therefore hides most of the table: an admin
    // exporting tomorrow's delivery manifest got an empty file with nothing to
    // say it had been filtered. With no bounds given the export now covers
    // every order the caller can see, and each bound supplied on its own
    // leaves the other end open.
    const lowerBound = blankToUndefined(from);
    const upperBound = blankToUndefined(to);
    const statuses = parseExportStatusFilter(status);

    const [orderRows, allProfiles] = await Promise.all([
      this.orders.list(),
      this.profiles.list(),
    ]);

    const orders = scopeToCurrentTestRun(orderRows);

    const profileById = new Map(allProfiles.map((p) => [p.id, p] as const));

    // Cancelled orders stay in by default: an unfiltered export has to
    // reconcile with the admin order list, which shows them. They are the rows
    // a manifest least wants to see, though, so `status` is how a caller asks
    // for a working subset - `?status=confirmed,batched,assigned` for the run
    // sheet, leaving the raw export honest about the whole table.
    const filtered = orders.filter(
      (o) =>
        (lowerBound === undefined || o.preferredDeliveryDate >= lowerBound) &&
        (upperBound === undefined || o.preferredDeliveryDate <= upperBound) &&
        (statuses === undefined || statuses.includes(o.currentStatus)),
    );

    const escape = (value: string | undefined | null): string => {
      const str = String(value ?? '');
      if (str.includes(',') || str.includes('"') || str.includes('\n')) {
        return `"${str.replace(/"/g, '""')}"`;
      }
      return str;
    };

    const header = [
      'Reference Code',
      'Status',
      'Preferred Date',
      'Sender',
      'Recipient Name',
      'Recipient Contact',
      'Pickup Address',
      'Dropoff Address',
      'Payment',
      'COD Amount',
      'Delivery Fee',
      'Created At',
    ].join(',');

    const rows = filtered.map((order) => {
      const sender = profileById.get(order.senderId);
      return [
        escape(order.referenceCode),
        escape(order.currentStatus),
        escape(order.preferredDeliveryDate),
        escape(sender?.fullName),
        escape(order.recipientName),
        escape(order.recipientContact),
        escape(order.pickupAddress),
        escape(order.dropoffAddress),
        escape(order.paymentOnDelivery ? 'COD' : 'Prepaid'),
        escape(order.codAmount != null ? String(order.codAmount) : ''),
        escape(
          order.deliveryFeeAmount != null
            ? String(order.deliveryFeeAmount)
            : '',
        ),
        escape(order.createdAt),
      ].join(',');
    });

    return [header, ...rows].join('\n');
  }
}
