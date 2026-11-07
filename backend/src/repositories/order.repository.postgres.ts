import { Injectable, NotFoundException } from '@nestjs/common';
import { getCurrentTestRunId } from '../common/request-context';
import { CAPACITY_CONSUMING_ORDER_STATUSES } from '../common/constants/status-transitions';
import { PgService } from '../postgres/pg.service';
import { buildSet } from '../postgres/pg-helpers';
import {
  HubId,
  Order,
  OrderStatus,
  PaymentStatus,
  TimeWindow,
} from '../store/types';
import {
  CreateOrderInput,
  OrderRepository,
  UpdateOrderInput,
} from './order.repository';

interface OrderRow {
  anonymized_at: string | null;
  id: string;
  test_run_id: string | null;
  reference_code: string;
  sender_id: string;
  recipient_id: string | null;
  recipient_name: string;
  recipient_contact: string;
  pickup_address: string;
  pickup_latitude: number;
  pickup_longitude: number;
  dropoff_address: string;
  dropoff_latitude: number;
  dropoff_longitude: number;
  preferred_pickup_date: string;
  preferred_delivery_date: string;
  time_window_preference: TimeWindow | null;
  item_description: string;
  item_photo_path: string | null;
  item_length_cm: number | null;
  item_width_cm: number | null;
  item_height_cm: number | null;
  item_weight_kg: number | null;
  is_fragile: boolean | null;
  is_perishable: boolean | null;
  keep_upright: boolean | null;
  handling_notes: string | null;
  payment_on_delivery: boolean | null;
  cod_amount: number | null;
  delivery_fee_amount: number | null;
  total_collection_amount: number | null;
  assigned_hub: HubId | null;
  current_status: OrderStatus;
  failed_attempt_count: number;
  payment_status: PaymentStatus | null;
  intraday_expires_at: string | null;
  estimated_delivery_minutes: number | null;
  eta_source: string | null;
  eta_computed_at: string | Date | null;
  created_at: string;
  updated_at: string;
  cancelled_at: string | null;
  cancelled_by: string | null;
  cancellation_reason: string | null;
}

function rowToOrder(row: OrderRow): Order {
  return {
    anonymizedAt: row.anonymized_at ?? undefined,
    id: row.id,
    testRunId: row.test_run_id ?? undefined,
    referenceCode: row.reference_code,
    senderId: row.sender_id,
    recipientId: row.recipient_id ?? undefined,
    recipientName: row.recipient_name,
    recipientContact: row.recipient_contact,
    pickupAddress: row.pickup_address,
    pickupLatitude: row.pickup_latitude,
    pickupLongitude: row.pickup_longitude,
    dropoffAddress: row.dropoff_address,
    dropoffLatitude: row.dropoff_latitude,
    dropoffLongitude: row.dropoff_longitude,
    preferredPickupDate: toDateKey(row.preferred_pickup_date),
    preferredDeliveryDate: toDateKey(row.preferred_delivery_date),
    timeWindowPreference: row.time_window_preference ?? undefined,
    itemDescription: row.item_description,
    itemPhotoPath: row.item_photo_path ?? undefined,
    itemLengthCm: row.item_length_cm ?? undefined,
    itemWidthCm: row.item_width_cm ?? undefined,
    itemHeightCm: row.item_height_cm ?? undefined,
    itemWeightKg: row.item_weight_kg ?? undefined,
    isFragile: row.is_fragile ?? false,
    isPerishable: row.is_perishable ?? false,
    keepUpright: row.keep_upright ?? false,
    handlingNotes: row.handling_notes ?? undefined,
    paymentOnDelivery: row.payment_on_delivery ?? undefined,
    codAmount: row.cod_amount ?? undefined,
    deliveryFeeAmount: row.delivery_fee_amount ?? undefined,
    totalCollectionAmount: row.total_collection_amount ?? undefined,
    assignedHub: row.assigned_hub ?? 'makati',
    currentStatus: row.current_status,
    failedAttemptCount: row.failed_attempt_count,
    paymentStatus: row.payment_status ?? undefined,
    intradayExpiresAt: row.intraday_expires_at ?? undefined,
    estimatedDeliveryMinutes: row.estimated_delivery_minutes ?? undefined,
    etaSource: row.eta_source ?? undefined,
    // TIMESTAMPTZ comes back as a Date; the ETA read path parses this as an
    // ISO string, so normalize here rather than leaving the shape to the driver.
    etaComputedAt: toIsoOrUndefined(row.eta_computed_at),
    createdAt: row.created_at,
    updatedAt: row.updated_at,
    cancelledAt: row.cancelled_at ?? undefined,
    cancelledBy: row.cancelled_by ?? undefined,
    cancellationReason: row.cancellation_reason ?? undefined,
  };
}

/** TIMESTAMPTZ columns come back as a JS Date (or ISO string); normalize to ISO. */
function toIsoOrUndefined(value: string | Date | null): string | undefined {
  if (value === null || value === undefined) {
    return undefined;
  }
  return value instanceof Date ? value.toISOString() : value;
}

/** DATE columns come back as a JS Date (or ISO string); normalize to YYYY-MM-DD. */
function toDateKey(value: string | Date): string {
  if (value instanceof Date) {
    return value.toISOString().slice(0, 10);
  }
  return value.slice(0, 10);
}

function patchToRow(patch: UpdateOrderInput): Record<string, unknown> {
  const out: Record<string, unknown> = {};
  if (patch.referenceCode !== undefined)
    out.reference_code = patch.referenceCode;
  if (patch.senderId !== undefined) out.sender_id = patch.senderId;
  if (patch.recipientId !== undefined)
    out.recipient_id = patch.recipientId ?? null;
  if (patch.recipientName !== undefined)
    out.recipient_name = patch.recipientName;
  if (patch.recipientContact !== undefined) {
    out.recipient_contact = patch.recipientContact;
  }
  if (patch.pickupAddress !== undefined)
    out.pickup_address = patch.pickupAddress;
  if (patch.pickupLatitude !== undefined)
    out.pickup_latitude = patch.pickupLatitude;
  if (patch.pickupLongitude !== undefined) {
    out.pickup_longitude = patch.pickupLongitude;
  }
  if (patch.dropoffAddress !== undefined)
    out.dropoff_address = patch.dropoffAddress;
  if (patch.dropoffLatitude !== undefined) {
    out.dropoff_latitude = patch.dropoffLatitude;
  }
  if (patch.dropoffLongitude !== undefined) {
    out.dropoff_longitude = patch.dropoffLongitude;
  }
  if (patch.preferredPickupDate !== undefined) {
    out.preferred_pickup_date = patch.preferredPickupDate;
  }
  if (patch.preferredDeliveryDate !== undefined) {
    out.preferred_delivery_date = patch.preferredDeliveryDate;
  }
  if (patch.timeWindowPreference !== undefined) {
    out.time_window_preference = patch.timeWindowPreference ?? null;
  }
  if (patch.itemDescription !== undefined) {
    out.item_description = patch.itemDescription;
  }
  if (patch.itemPhotoPath !== undefined)
    out.item_photo_path = patch.itemPhotoPath ?? null;
  if (patch.itemLengthCm !== undefined)
    out.item_length_cm = patch.itemLengthCm ?? null;
  if (patch.itemWidthCm !== undefined)
    out.item_width_cm = patch.itemWidthCm ?? null;
  if (patch.itemHeightCm !== undefined)
    out.item_height_cm = patch.itemHeightCm ?? null;
  if (patch.itemWeightKg !== undefined)
    out.item_weight_kg = patch.itemWeightKg ?? null;
  // The three flags are NOT NULL with a false default, so clearing one means
  // false rather than null -- the same rule payment_on_delivery follows.
  if (patch.isFragile !== undefined) out.is_fragile = patch.isFragile ?? false;
  if (patch.isPerishable !== undefined) {
    out.is_perishable = patch.isPerishable ?? false;
  }
  if (patch.keepUpright !== undefined) {
    out.keep_upright = patch.keepUpright ?? false;
  }
  if (patch.handlingNotes !== undefined) {
    out.handling_notes = patch.handlingNotes ?? null;
  }
  if (patch.paymentOnDelivery !== undefined) {
    // NOT NULL, so a null here means "clear it", which the column cannot
    // express. Fall back to the column default rather than failing the write.
    out.payment_on_delivery = patch.paymentOnDelivery ?? false;
  }
  if (patch.codAmount !== undefined) out.cod_amount = patch.codAmount ?? null;
  if (patch.deliveryFeeAmount !== undefined) {
    out.delivery_fee_amount = patch.deliveryFeeAmount ?? null;
  }
  if (patch.totalCollectionAmount !== undefined) {
    out.total_collection_amount = patch.totalCollectionAmount ?? null;
  }
  if (patch.assignedHub !== undefined) out.assigned_hub = patch.assignedHub;
  if (patch.currentStatus !== undefined)
    out.current_status = patch.currentStatus;
  if (patch.failedAttemptCount !== undefined) {
    out.failed_attempt_count = patch.failedAttemptCount;
  }
  if (patch.paymentStatus !== undefined)
    out.payment_status = patch.paymentStatus ?? null;
  if (patch.intradayExpiresAt !== undefined) {
    out.intraday_expires_at = patch.intradayExpiresAt;
  }
  if (patch.estimatedDeliveryMinutes !== undefined) {
    out.estimated_delivery_minutes = patch.estimatedDeliveryMinutes;
  }
  if (patch.etaSource !== undefined) out.eta_source = patch.etaSource;
  if (patch.etaComputedAt !== undefined) {
    out.eta_computed_at = patch.etaComputedAt;
  }
  if (patch.cancelledAt !== undefined) out.cancelled_at = patch.cancelledAt;
  if (patch.cancelledBy !== undefined) out.cancelled_by = patch.cancelledBy;
  if (patch.cancellationReason !== undefined) {
    out.cancellation_reason = patch.cancellationReason;
  }
  if (patch.anonymizedAt !== undefined) out.anonymized_at = patch.anonymizedAt;
  out.updated_at = new Date().toISOString();
  return out;
}

@Injectable()
export class PostgresOrderRepository extends OrderRepository {
  constructor(private readonly pg: PgService) {
    super();
  }

  async list(): Promise<Order[]> {
    const { rows } = await this.pg.query<OrderRow>(
      'SELECT * FROM orders ORDER BY created_at DESC',
    );
    return rows.map(rowToOrder);
  }

  async listPage(query: {
    limit: number;
    offset: number;
    search?: string;
    senderId?: string;
  }): Promise<{ items: Order[]; total: number }> {
    const conditions: string[] = [];
    const params: unknown[] = [];

    // The admin order list is also a counter, so it has to hide the same rows
    // batching hides: a simulation run sees only its own, everyone else only
    // the real ones. The total is counted with the same WHERE clause.
    const currentTestRunId = getCurrentTestRunId();
    if (currentTestRunId) {
      params.push(currentTestRunId);
      conditions.push(`test_run_id = $${params.length}`);
    } else {
      conditions.push('test_run_id IS NULL');
    }

    if (query.senderId) {
      params.push(query.senderId);
      conditions.push(`sender_id = $${params.length}`);
    }
    const search = query.search?.trim();
    if (search) {
      params.push(`%${search}%`);
      const placeholder = `$${params.length}`;
      conditions.push(
        `(reference_code ILIKE ${placeholder} OR recipient_name ILIKE ${placeholder} OR dropoff_address ILIKE ${placeholder})`,
      );
    }
    const where = conditions.length ? `WHERE ${conditions.join(' AND ')}` : '';

    const [page, count] = await Promise.all([
      this.pg.query<OrderRow>(
        `SELECT * FROM orders ${where} ORDER BY created_at DESC LIMIT $${
          params.length + 1
        } OFFSET $${params.length + 2}`,
        [...params, query.limit, query.offset],
      ),
      this.pg.query<{ total: string }>(
        `SELECT COUNT(*)::text AS total FROM orders ${where}`,
        params,
      ),
    ]);

    return {
      items: page.rows.map(rowToOrder),
      total: Number(count.rows[0]?.total ?? 0),
    };
  }

  async listForSender(senderId: string): Promise<Order[]> {
    const { rows } = await this.pg.query<OrderRow>(
      'SELECT * FROM orders WHERE sender_id = $1 ORDER BY created_at DESC',
      [senderId],
    );
    return rows.map(rowToOrder);
  }

  async getById(id: string): Promise<Order | undefined> {
    const { rows } = await this.pg.query<OrderRow>(
      'SELECT * FROM orders WHERE id = $1',
      [id],
    );
    return rows[0] ? rowToOrder(rows[0]) : undefined;
  }

  async create(input: CreateOrderInput): Promise<Order> {
    const { rows } = await this.pg.query<OrderRow>(
      `INSERT INTO orders
         (reference_code, sender_id, recipient_id, recipient_name, recipient_contact,
          pickup_address, pickup_latitude, pickup_longitude,
          dropoff_address, dropoff_latitude, dropoff_longitude,
          preferred_pickup_date, preferred_delivery_date, time_window_preference,
          item_description, item_photo_path, item_length_cm, item_width_cm,
          item_height_cm, item_weight_kg, is_fragile, is_perishable, keep_upright,
          handling_notes, payment_on_delivery, cod_amount,
          delivery_fee_amount, total_collection_amount, assigned_hub, current_status,
          failed_attempt_count, intraday_expires_at, payment_status, test_run_id,
          cancelled_at, cancelled_by, cancellation_reason)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15,$16,$17,$18,$19,$20,
               $21,$22,$23,$24,$25,$26,$27,$28,$29,$30,$31,$32,$33,$34,$35,$36,$37)
       RETURNING *`,
      [
        input.referenceCode,
        input.senderId,
        input.recipientId ?? null,
        input.recipientName,
        input.recipientContact,
        input.pickupAddress,
        input.pickupLatitude,
        input.pickupLongitude,
        input.dropoffAddress,
        input.dropoffLatitude,
        input.dropoffLongitude,
        input.preferredPickupDate,
        input.preferredDeliveryDate,
        input.timeWindowPreference ?? null,
        input.itemDescription,
        input.itemPhotoPath ?? null,
        input.itemLengthCm ?? null,
        input.itemWidthCm ?? null,
        input.itemHeightCm ?? null,
        input.itemWeightKg ?? null,
        input.isFragile ?? false,
        input.isPerishable ?? false,
        input.keepUpright ?? false,
        input.handlingNotes ?? null,
        // payment_on_delivery is NOT NULL DEFAULT false, but the field is
        // optional on CreateOrderInput. Passing null violated the constraint;
        // memory mode simply left it falsy, so postgres mode disagreed.
        input.paymentOnDelivery ?? false,
        input.codAmount ?? null,
        input.deliveryFeeAmount ?? null,
        input.totalCollectionAmount ?? null,
        input.assignedHub,
        input.currentStatus,
        input.failedAttemptCount,
        input.intradayExpiresAt ?? null,
        input.paymentStatus ?? null,
        input.testRunId ?? getCurrentTestRunId() ?? null,
        input.cancelledAt ?? null,
        input.cancelledBy ?? null,
        input.cancellationReason ?? null,
      ],
    );
    return rowToOrder(rows[0]);
  }

  async update(id: string, patch: UpdateOrderInput): Promise<Order> {
    const { clause, values } = buildSet(patchToRow(patch));
    const { rows } = await this.pg.query<OrderRow>(
      `UPDATE orders SET ${clause} WHERE id = $${values.length + 1} RETURNING *`,
      [...values, id],
    );
    if (!rows[0]) {
      throw new NotFoundException('Order not found');
    }
    return rowToOrder(rows[0]);
  }

  /**
   * Counts only the orders that actually hold a slot on the date, so a
   * cancellation gives its slot back instead of shrinking the day forever
   * (F41). The filter lives in `CAPACITY_CONSUMING_ORDER_STATUSES` so this
   * implementation and the in-memory one cannot drift apart.
   */
  async countForDeliveryDate(date: string): Promise<number> {
    const { rows } = await this.pg.query<{ count: number }>(
      `SELECT count(*)::int AS count FROM orders
        WHERE preferred_delivery_date = $1
          AND current_status::text = ANY($2::text[])`,
      [date, CAPACITY_CONSUMING_ORDER_STATUSES],
    );
    return rows[0]?.count ?? 0;
  }

  async countRetainable(cutoff: string): Promise<number> {
    const { rows } = await this.pg.query<{ count: number }>(
      `SELECT count(*)::int AS count FROM orders WHERE created_at < $1 AND anonymized_at IS NULL AND current_status IN ('delivered','cancelled','returned_to_sender')`,
      [cutoff],
    );
    return rows[0].count;
  }

  async retentionBatch(
    cutoff: string,
    excludedIds: string[] = [],
    onlyId?: string,
  ): Promise<Order[]> {
    const { rows } = await this.pg.query<OrderRow>(
      `SELECT * FROM orders WHERE created_at < $1 AND anonymized_at IS NULL AND current_status IN ('delivered','cancelled','returned_to_sender') AND NOT (id = ANY($2::uuid[])) AND ($3::uuid IS NULL OR id = $3::uuid) ORDER BY id LIMIT 500 FOR UPDATE SKIP LOCKED`,
      [cutoff, excludedIds, onlyId ?? null],
    );
    return rows.map(rowToOrder);
  }

  async anonymizeBatch(ids: string[], at: string): Promise<number> {
    const { rowCount } = await this.pg.query(
      `UPDATE orders SET recipient_name = 'Anonymized', recipient_contact = '',
      pickup_address = 'Anonymized', dropoff_address = 'Anonymized', item_description = 'Anonymized',
      handling_notes = NULL, cancellation_reason = NULL, recipient_id = NULL,
      pickup_latitude = round(pickup_latitude::numeric, 2), pickup_longitude = round(pickup_longitude::numeric, 2),
      dropoff_latitude = round(dropoff_latitude::numeric, 2), dropoff_longitude = round(dropoff_longitude::numeric, 2),
      anonymized_at = $2 WHERE id = ANY($1::uuid[]) AND anonymized_at IS NULL`,
      [ids, at],
    );
    return rowCount ?? 0;
  }
  async retentionPhotoBatch(after: string): Promise<Order[]> {
    const { rows } = await this.pg.query<OrderRow>(
      `SELECT * FROM orders WHERE anonymized_at IS NOT NULL AND item_photo_path <> ''
       AND ($1::uuid IS NULL OR id > $1::uuid) ORDER BY id LIMIT 50`,
      [after || null],
    );
    return rows.map(rowToOrder);
  }
  async clearRetainedPhoto(id: string, path: string): Promise<boolean> {
    const { rowCount } = await this.pg.query(
      "UPDATE orders SET item_photo_path = '' WHERE id = $1 AND item_photo_path = $2 AND anonymized_at IS NOT NULL",
      [id, path],
    );
    return (rowCount ?? 0) > 0;
  }
}
