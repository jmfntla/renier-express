import { Injectable, InternalServerErrorException } from '@nestjs/common';
import { SupabaseClient } from '@supabase/supabase-js';
import { getCurrentTestRunId } from '../common/request-context';
import { SupabaseService } from '../supabase/supabase.service';
import { PaymentStatus, ProofOfDelivery } from '../store/types';
import {
  CreateProofOfDeliveryInput,
  ProofOfDeliveryRepository,
} from './proof-of-delivery.repository';

interface ProofOfDeliveryRow {
  id: string;
  test_run_id: string | null;
  order_id: string;
  stop_id: string;
  rider_id: string;
  photo_path?: string | null;
  signature_path?: string | null;
  photo_url?: string | null;
  signature_url?: string | null;
  remarks: string | null;
  payment_status: PaymentStatus;
  amount_collected: number | null;
  captured_at: string;
  latitude: number | null;
  longitude: number | null;
  created_at: string;
}

function rowToPod(row: ProofOfDeliveryRow): ProofOfDelivery {
  return {
    id: row.id,
    testRunId: row.test_run_id ?? undefined,
    orderId: row.order_id,
    stopId: row.stop_id,
    riderId: row.rider_id,
    photoPath: row.photo_path ?? row.photo_url ?? '',
    signaturePath: row.signature_path ?? row.signature_url ?? '',
    remarks: row.remarks ?? undefined,
    paymentStatus: row.payment_status,
    amountCollected: row.amount_collected ?? undefined,
    capturedAt: row.captured_at,
    latitude: row.latitude ?? undefined,
    longitude: row.longitude ?? undefined,
    createdAt: row.created_at,
  };
}

function isMissingColumnError(error: { message: string }, column: string) {
  return (
    error.message.includes(`'${column}' column`) ||
    error.message.includes(`"${column}" column`) ||
    error.message.includes(`Could not find the '${column}' column`) ||
    error.message.includes(`Could not find the "${column}" column`)
  );
}

const OPTIONAL_POD_COLUMNS = ['photo_url', 'signature_url', 'photo_path', 'signature_path', 'amount_collected'] as const;

function stripMissingOptionalColumn(
  payload: Record<string, unknown>,
  error: { message: string },
): boolean {
  for (const column of OPTIONAL_POD_COLUMNS) {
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

@Injectable()
export class SupabaseProofOfDeliveryRepository extends ProofOfDeliveryRepository {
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

  async getForOrder(orderId: string): Promise<ProofOfDelivery | undefined> {
    const { data, error } = await this.client
      .from('proof_of_delivery')
      .select('*')
      .eq('order_id', orderId)
      .maybeSingle<ProofOfDeliveryRow>();
    if (error) {
      throw new InternalServerErrorException(`get pod: ${error.message}`);
    }
    return data ? rowToPod(data) : undefined;
  }

  async create(input: CreateProofOfDeliveryInput): Promise<ProofOfDelivery> {
    const payload: Record<string, unknown> = {
      order_id: input.orderId,
      stop_id: input.stopId,
      rider_id: input.riderId,
      test_run_id: input.testRunId ?? getCurrentTestRunId() ?? null,
      photo_path: input.photoPath,
      signature_path: input.signaturePath,
      photo_url: input.photoPath,
      signature_url: input.signaturePath,
      remarks: input.remarks ?? null,
      payment_status: input.paymentStatus,
      amount_collected: input.amountCollected ?? null,
      captured_at: input.capturedAt,
      latitude: input.latitude ?? null,
      longitude: input.longitude ?? null,
    };

    let { data, error } = await this.client
      .from('proof_of_delivery')
      .insert(payload)
      .select('*')
      .single<ProofOfDeliveryRow>();

    while (error) {
      if (
        Object.prototype.hasOwnProperty.call(payload, 'amount_collected') &&
        isMissingColumnError(error, 'amount_collected')
      ) {
        throw new InternalServerErrorException(
          'Cash on Delivery reconciliation requires the live database COD schema patch. Apply backend/supabase/patches/2026-05-08-cod-fields.sql and restart the backend.',
        );
      }
      if (!stripMissingOptionalColumn(payload, error)) {
        break;
      }
      const retry = await this.client
        .from('proof_of_delivery')
        .insert(payload)
        .select('*')
        .single<ProofOfDeliveryRow>();
      data = retry.data;
      error = retry.error;
    }

    if (error || !data) {
      throw new InternalServerErrorException(
        `create pod: ${error?.message ?? 'unknown error'}`,
      );
    }
    return rowToPod(data);
  }
}
