import { Injectable, InternalServerErrorException } from '@nestjs/common';
import { SupabaseClient } from '@supabase/supabase-js';
import { SupabaseService } from '../supabase/supabase.service';
import { PaymentStatus, ProofOfDelivery } from '../store/types';
import {
  CreateProofOfDeliveryInput,
  ProofOfDeliveryRepository,
} from './proof-of-delivery.repository';

interface ProofOfDeliveryRow {
  id: string;
  order_id: string;
  stop_id: string;
  rider_id: string;
  photo_path: string;
  signature_path: string;
  remarks: string | null;
  payment_status: PaymentStatus;
  captured_at: string;
  latitude: number | null;
  longitude: number | null;
  created_at: string;
}

function rowToPod(row: ProofOfDeliveryRow): ProofOfDelivery {
  return {
    id: row.id,
    orderId: row.order_id,
    stopId: row.stop_id,
    riderId: row.rider_id,
    photoPath: row.photo_path,
    signaturePath: row.signature_path,
    remarks: row.remarks ?? undefined,
    paymentStatus: row.payment_status,
    capturedAt: row.captured_at,
    latitude: row.latitude ?? undefined,
    longitude: row.longitude ?? undefined,
    createdAt: row.created_at,
  };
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
    const { data, error } = await this.client
      .from('proof_of_delivery')
      .insert({
        order_id: input.orderId,
        stop_id: input.stopId,
        rider_id: input.riderId,
        photo_path: input.photoPath,
        signature_path: input.signaturePath,
        remarks: input.remarks ?? null,
        payment_status: input.paymentStatus,
        captured_at: input.capturedAt,
        latitude: input.latitude ?? null,
        longitude: input.longitude ?? null,
      })
      .select('*')
      .single<ProofOfDeliveryRow>();
    if (error || !data) {
      throw new InternalServerErrorException(
        `create pod: ${error?.message ?? 'unknown error'}`,
      );
    }
    return rowToPod(data);
  }
}
