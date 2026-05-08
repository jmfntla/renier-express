import { Injectable, InternalServerErrorException } from '@nestjs/common';
import { SupabaseClient } from '@supabase/supabase-js';
import { getCurrentTestRunId } from '../common/request-context';
import { SupabaseService } from '../supabase/supabase.service';
import { ProofOfPickup } from '../store/types';
import {
  CreateProofOfPickupInput,
  ProofOfPickupRepository,
} from './proof-of-pickup.repository';

interface ProofOfPickupRow {
  id: string;
  test_run_id: string | null;
  order_id: string;
  stop_id: string;
  rider_id: string;
  photo_path?: string | null;
  photo_url?: string | null;
  remarks: string | null;
  captured_at: string;
  latitude: number | null;
  longitude: number | null;
  created_at: string;
}

function rowToPickupProof(row: ProofOfPickupRow): ProofOfPickup {
  return {
    id: row.id,
    testRunId: row.test_run_id ?? undefined,
    orderId: row.order_id,
    stopId: row.stop_id,
    riderId: row.rider_id,
    photoPath: row.photo_path ?? row.photo_url ?? '',
    remarks: row.remarks ?? undefined,
    capturedAt: row.captured_at,
    latitude: row.latitude ?? undefined,
    longitude: row.longitude ?? undefined,
    createdAt: row.created_at,
  };
}

function isMissingRelationError(error: { message: string }) {
  return (
    error.message.includes('proof_of_pickup') &&
    (error.message.includes('does not exist') ||
      error.message.includes('Could not find the table'))
  );
}

function isMissingColumnError(error: { message: string }, column: string) {
  return (
    error.message.includes(`'${column}' column`) ||
    error.message.includes(`"${column}" column`) ||
    error.message.includes(`Could not find the '${column}' column`) ||
    error.message.includes(`Could not find the "${column}" column`)
  );
}

@Injectable()
export class SupabaseProofOfPickupRepository extends ProofOfPickupRepository {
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

  async getForOrder(orderId: string): Promise<ProofOfPickup | undefined> {
    const { data, error } = await this.client
      .from('proof_of_pickup')
      .select('*')
      .eq('order_id', orderId)
      .maybeSingle<ProofOfPickupRow>();
    if (error) {
      if (isMissingRelationError(error)) {
        throw new InternalServerErrorException(
          'Proof of Pickup requires the live database pickup-proof schema patch. Apply backend/supabase/patches/2026-05-08-proof-of-pickup.sql and restart the backend.',
        );
      }
      throw new InternalServerErrorException(
        `get pickup proof: ${error.message}`,
      );
    }
    return data ? rowToPickupProof(data) : undefined;
  }

  async create(input: CreateProofOfPickupInput): Promise<ProofOfPickup> {
    const payload: Record<string, unknown> = {
      order_id: input.orderId,
      stop_id: input.stopId,
      rider_id: input.riderId,
      test_run_id: input.testRunId ?? getCurrentTestRunId() ?? null,
      photo_path: input.photoPath,
      photo_url: input.photoPath,
      remarks: input.remarks ?? null,
      captured_at: input.capturedAt,
      latitude: input.latitude ?? null,
      longitude: input.longitude ?? null,
    };

    let { data, error } = await this.client
      .from('proof_of_pickup')
      .insert(payload)
      .select('*')
      .single<ProofOfPickupRow>();

    if (error && isMissingColumnError(error, 'photo_url')) {
      delete payload['photo_url'];
      const retry = await this.client
        .from('proof_of_pickup')
        .insert(payload)
        .select('*')
        .single<ProofOfPickupRow>();
      data = retry.data;
      error = retry.error;
    }

    if (error) {
      if (isMissingRelationError(error)) {
        throw new InternalServerErrorException(
          'Proof of Pickup requires the live database pickup-proof schema patch. Apply backend/supabase/patches/2026-05-08-proof-of-pickup.sql and restart the backend.',
        );
      }
      throw new InternalServerErrorException(
        `create pickup proof: ${error.message}`,
      );
    }

    if (!data) {
      throw new InternalServerErrorException(
        'create pickup proof: unknown error',
      );
    }
    return rowToPickupProof(data);
  }
}
