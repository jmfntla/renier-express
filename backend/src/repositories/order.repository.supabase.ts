import {
  Injectable,
  InternalServerErrorException,
  NotFoundException,
} from '@nestjs/common';
import { SupabaseClient } from '@supabase/supabase-js';
import { getCurrentTestRunId } from '../common/request-context';
import {
  philippineDateKey,
  philippineDayRangeUtc,
} from '../common/utils/philippine-time';
import { SupabaseService } from '../supabase/supabase.service';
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
  payment_on_delivery: boolean | null;
  cod_amount: number | null;
  delivery_fee_amount: number | null;
  total_collection_amount: number | null;
  assigned_hub: HubId | null;
  current_status: OrderStatus;
  failed_attempt_count: number;
  intraday_expires_at: string | null;
  payment_status: PaymentStatus | null;
  estimated_delivery_minutes: number | null;
  eta_source: string | null;
  eta_computed_at: string | null;
  created_at: string;
  updated_at: string;
  cancelled_at: string | null;
  cancelled_by: string | null;
  cancellation_reason: string | null;
}

function rowToOrder(row: OrderRow): Order {
  return {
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
    preferredPickupDate: row.preferred_pickup_date,
    preferredDeliveryDate: row.preferred_delivery_date,
    timeWindowPreference: row.time_window_preference ?? undefined,
    itemDescription: row.item_description,
    itemPhotoPath: row.item_photo_path ?? undefined,
    paymentOnDelivery: row.payment_on_delivery ?? undefined,
    codAmount: row.cod_amount ?? undefined,
    deliveryFeeAmount: row.delivery_fee_amount ?? undefined,
    totalCollectionAmount: row.total_collection_amount ?? undefined,
    assignedHub: row.assigned_hub ?? 'makati',
    currentStatus: row.current_status,
    failedAttemptCount: row.failed_attempt_count,
    intradayExpiresAt: row.intraday_expires_at ?? undefined,
    paymentStatus: row.payment_status ?? undefined,
    estimatedDeliveryMinutes: row.estimated_delivery_minutes ?? undefined,
    etaSource: row.eta_source ?? undefined,
    etaComputedAt: row.eta_computed_at ?? undefined,
    createdAt: row.created_at,
    updatedAt: row.updated_at,
    cancelledAt: row.cancelled_at ?? undefined,
    cancelledBy: row.cancelled_by ?? undefined,
    cancellationReason: row.cancellation_reason ?? undefined,
  };
}

function patchToRow(patch: UpdateOrderInput): Record<string, unknown> {
  const out: Record<string, unknown> = {};
  if (patch.referenceCode !== undefined)
    out.reference_code = patch.referenceCode;
  if (patch.senderId !== undefined) out.sender_id = patch.senderId;
  if (patch.recipientId !== undefined) out.recipient_id = patch.recipientId;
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
  if (patch.dropoffAddress !== undefined) {
    out.dropoff_address = patch.dropoffAddress;
  }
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
    out.time_window_preference = patch.timeWindowPreference;
  }
  if (patch.itemDescription !== undefined) {
    out.item_description = patch.itemDescription;
  }
  if (patch.itemPhotoPath !== undefined)
    out.item_photo_path = patch.itemPhotoPath;
  if (patch.paymentOnDelivery !== undefined)
    out.payment_on_delivery = patch.paymentOnDelivery;
  if (patch.codAmount !== undefined) out.cod_amount = patch.codAmount;
  if (patch.deliveryFeeAmount !== undefined) {
    out.delivery_fee_amount = patch.deliveryFeeAmount;
  }
  if (patch.totalCollectionAmount !== undefined) {
    out.total_collection_amount = patch.totalCollectionAmount;
  }
  if (patch.assignedHub !== undefined) out.assigned_hub = patch.assignedHub;
  if (patch.currentStatus !== undefined)
    out.current_status = patch.currentStatus;
  if (patch.failedAttemptCount !== undefined) {
    out.failed_attempt_count = patch.failedAttemptCount;
  }
  if (patch.intradayExpiresAt !== undefined) {
    out.intraday_expires_at = patch.intradayExpiresAt;
  }
  if (patch.paymentStatus !== undefined)
    out.payment_status = patch.paymentStatus;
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
  out.updated_at = new Date().toISOString();
  return out;
}

function isMissingColumnError(error: { message: string }, column: string) {
  return (
    error.message.includes(`'${column}' column`) ||
    error.message.includes(`"${column}" column`) ||
    error.message.includes(`Could not find the '${column}' column`) ||
    error.message.includes(`Could not find the "${column}" column`)
  );
}

const OPTIONAL_ORDER_COLUMNS = [
  'item_photo_path',
  'payment_on_delivery',
  'cod_amount',
  'delivery_fee_amount',
  'total_collection_amount',
  'intraday_expires_at',
  'estimated_delivery_minutes',
  'eta_source',
  'eta_computed_at',
] as const;

function stripMissingOptionalColumn(
  payload: Record<string, unknown>,
  error: { message: string },
): boolean {
  for (const column of OPTIONAL_ORDER_COLUMNS) {
    if (
      Object.prototype.hasOwnProperty.call(payload, column) &&
      isMissingColumnError(error, column)
    ) {
      delete payload[column];
      return true;
    }
  }
  return false;
}

function usesCodFields(payload: Record<string, unknown>): boolean {
  return (
    payload.payment_on_delivery === true ||
    payload.cod_amount != null ||
    payload.delivery_fee_amount != null ||
    payload.total_collection_amount != null
  );
}

function isCodColumn(column: string): boolean {
  return [
    'payment_on_delivery',
    'cod_amount',
    'delivery_fee_amount',
    'total_collection_amount',
  ].includes(column);
}

@Injectable()
export class SupabaseOrderRepository extends OrderRepository {
  constructor(private readonly supabase: SupabaseService) {
    super();
    if (!supabase.client) {
      throw new InternalServerErrorException(
        'Supabase client is not configured.',
      );
    }
  }

  private get client(): SupabaseClient {
    return this.supabase.client!;
  }

  async list(): Promise<Order[]> {
    const { data, error } = await this.client
      .from('orders')
      .select('*')
      .order('created_at', { ascending: false })
      .returns<OrderRow[]>();
    if (error) {
      throw new InternalServerErrorException(`list orders: ${error.message}`);
    }
    return (data ?? []).map(rowToOrder);
  }

  async listForSender(senderId: string): Promise<Order[]> {
    const { data, error } = await this.client
      .from('orders')
      .select('*')
      .eq('sender_id', senderId)
      .order('created_at', { ascending: false })
      .returns<OrderRow[]>();
    if (error) {
      throw new InternalServerErrorException(
        `list sender orders: ${error.message}`,
      );
    }
    return (data ?? []).map(rowToOrder);
  }

  async getById(id: string): Promise<Order | undefined> {
    const { data, error } = await this.client
      .from('orders')
      .select('*')
      .eq('id', id)
      .maybeSingle<OrderRow>();
    if (error) {
      throw new InternalServerErrorException(`get order: ${error.message}`);
    }
    return data ? rowToOrder(data) : undefined;
  }

  async create(input: CreateOrderInput): Promise<Order> {
    const payload: Record<string, unknown> = {
      reference_code: input.referenceCode,
      sender_id: input.senderId,
      recipient_id: input.recipientId ?? null,
      recipient_name: input.recipientName,
      recipient_contact: input.recipientContact,
      pickup_address: input.pickupAddress,
      pickup_latitude: input.pickupLatitude,
      pickup_longitude: input.pickupLongitude,
      dropoff_address: input.dropoffAddress,
      dropoff_latitude: input.dropoffLatitude,
      dropoff_longitude: input.dropoffLongitude,
      preferred_pickup_date: input.preferredPickupDate,
      preferred_delivery_date: input.preferredDeliveryDate,
      time_window_preference: input.timeWindowPreference ?? null,
      item_description: input.itemDescription,
      item_photo_path: input.itemPhotoPath ?? null,
      payment_on_delivery: input.paymentOnDelivery ?? null,
      cod_amount: input.codAmount ?? null,
      delivery_fee_amount: input.deliveryFeeAmount ?? null,
      total_collection_amount: input.totalCollectionAmount ?? null,
      assigned_hub: input.assignedHub,
      current_status: input.currentStatus,
      failed_attempt_count: input.failedAttemptCount,
      intraday_expires_at: input.intradayExpiresAt ?? null,
      payment_status: input.paymentStatus ?? null,
      test_run_id: input.testRunId ?? getCurrentTestRunId() ?? null,
      cancelled_at: input.cancelledAt ?? null,
      cancelled_by: input.cancelledBy ?? null,
      cancellation_reason: input.cancellationReason ?? null,
    };

    let { data, error } = await this.client
      .from('orders')
      .insert(payload)
      .select('*')
      .single<OrderRow>();

    while (error) {
      const missingCodColumn = OPTIONAL_ORDER_COLUMNS.find(
        (column) => isCodColumn(column) && isMissingColumnError(error!, column),
      );
      if (missingCodColumn && usesCodFields(payload)) {
        throw new InternalServerErrorException(
          'Cash on Delivery requires the live database COD schema patch. Apply backend/supabase/patches/2026-05-08-cod-fields.sql and restart the backend.',
        );
      }
      if (!stripMissingOptionalColumn(payload, error)) {
        break;
      }
      const retry = await this.client
        .from('orders')
        .insert(payload)
        .select('*')
        .single<OrderRow>();
      data = retry.data;
      error = retry.error;
    }

    if (error || !data) {
      throw new InternalServerErrorException(
        `create order: ${error?.message ?? 'unknown error'}`,
      );
    }
    return rowToOrder(data);
  }

  async update(id: string, patch: UpdateOrderInput): Promise<Order> {
    const payload = patchToRow(patch);
    let { data, error } = await this.client
      .from('orders')
      .update(payload)
      .eq('id', id)
      .select('*')
      .maybeSingle<OrderRow>();

    while (error) {
      const missingCodColumn = OPTIONAL_ORDER_COLUMNS.find(
        (column) => isCodColumn(column) && isMissingColumnError(error!, column),
      );
      if (missingCodColumn && usesCodFields(payload)) {
        throw new InternalServerErrorException(
          'Cash on Delivery requires the live database COD schema patch. Apply backend/supabase/patches/2026-05-08-cod-fields.sql and restart the backend.',
        );
      }
      if (!stripMissingOptionalColumn(payload, error)) {
        break;
      }
      const retry = await this.client
        .from('orders')
        .update(payload)
        .eq('id', id)
        .select('*')
        .maybeSingle<OrderRow>();
      data = retry.data;
      error = retry.error;
    }

    if (error) {
      throw new InternalServerErrorException(`update order: ${error.message}`);
    }
    if (!data) {
      throw new NotFoundException('Order not found');
    }
    return rowToOrder(data);
  }

  async countForDeliveryDate(date: string): Promise<number> {
    const { count, error } = await this.client
      .from('orders')
      .select('id', { count: 'exact', head: true })
      .eq('preferred_delivery_date', date);
    if (error) {
      throw new InternalServerErrorException(
        `count delivery date orders: ${error.message}`,
      );
    }
    return count ?? 0;
  }

  async countCreatedOnDate(date: Date): Promise<number> {
    const { start, end } = philippineDayRangeUtc(philippineDateKey(date));

    const { count, error } = await this.client
      .from('orders')
      .select('id', { count: 'exact', head: true })
      .gte('created_at', start.toISOString())
      .lt('created_at', end.toISOString());
    if (error) {
      throw new InternalServerErrorException(
        `count created orders: ${error.message}`,
      );
    }
    return count ?? 0;
  }
}
