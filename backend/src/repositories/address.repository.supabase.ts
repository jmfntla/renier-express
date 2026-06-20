import {
  Injectable,
  InternalServerErrorException,
  NotFoundException,
} from '@nestjs/common';
import { SupabaseClient } from '@supabase/supabase-js';
import { SupabaseService } from '../supabase/supabase.service';
import { Address } from '../store/types';
import {
  AddressRepository,
  CreateAddressInput,
  UpdateAddressInput,
} from './address.repository';

interface AddressRow {
  id: string;
  profile_id: string;
  label: string;
  formatted_address: string;
  latitude: number;
  longitude: number;
  place_id: string | null;
  notes: string | null;
  is_default: boolean;
  person_name: string | null;
  contact_number: string | null;
  address_type: string | null;
  created_at: string;
}

function rowToAddress(row: AddressRow): Address {
  return {
    id: row.id,
    profileId: row.profile_id,
    label: row.label,
    formattedAddress: row.formatted_address,
    latitude: row.latitude,
    longitude: row.longitude,
    placeId: row.place_id ?? undefined,
    notes: row.notes ?? undefined,
    isDefault: row.is_default,
    personName: row.person_name ?? undefined,
    contactNumber: row.contact_number ?? undefined,
    addressType: (row.address_type as 'sender' | 'recipient') ?? undefined,
    createdAt: row.created_at,
  };
}

function patchToRow(patch: UpdateAddressInput): Record<string, unknown> {
  const out: Record<string, unknown> = {};
  if (patch.label !== undefined) out.label = patch.label;
  if (patch.formattedAddress !== undefined) {
    out.formatted_address = patch.formattedAddress;
  }
  if (patch.latitude !== undefined) out.latitude = patch.latitude;
  if (patch.longitude !== undefined) out.longitude = patch.longitude;
  if (patch.placeId !== undefined) out.place_id = patch.placeId ?? null;
  if (patch.notes !== undefined) out.notes = patch.notes ?? null;
  if (patch.isDefault !== undefined) out.is_default = patch.isDefault;
  if (patch.personName !== undefined) out.person_name = patch.personName ?? null;
  if (patch.contactNumber !== undefined) out.contact_number = patch.contactNumber ?? null;
  if (patch.addressType !== undefined) out.address_type = patch.addressType ?? null;
  return out;
}

@Injectable()
export class SupabaseAddressRepository extends AddressRepository {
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

  async listForProfile(profileId: string): Promise<Address[]> {
    const { data, error } = await this.client
      .from('addresses')
      .select('*')
      .eq('profile_id', profileId)
      .order('created_at', { ascending: true })
      .returns<AddressRow[]>();
    if (error) {
      throw new InternalServerErrorException(
        `list addresses: ${error.message}`,
      );
    }
    return (data ?? []).map(rowToAddress);
  }

  async getById(id: string): Promise<Address | undefined> {
    const { data, error } = await this.client
      .from('addresses')
      .select('*')
      .eq('id', id)
      .maybeSingle<AddressRow>();
    if (error) {
      throw new InternalServerErrorException(`get address: ${error.message}`);
    }
    return data ? rowToAddress(data) : undefined;
  }

  async create(input: CreateAddressInput): Promise<Address> {
    const { data, error } = await this.client
      .from('addresses')
      .insert({
        profile_id: input.profileId,
        label: input.label,
        formatted_address: input.formattedAddress,
        latitude: input.latitude,
        longitude: input.longitude,
        place_id: input.placeId ?? null,
        notes: input.notes ?? null,
        is_default: input.isDefault,
        person_name: input.personName ?? null,
        contact_number: input.contactNumber ?? null,
        address_type: input.addressType ?? null,
      })
      .select('*')
      .single<AddressRow>();
    if (error || !data) {
      throw new InternalServerErrorException(
        `create address: ${error?.message ?? 'unknown error'}`,
      );
    }
    return rowToAddress(data);
  }

  async update(id: string, patch: UpdateAddressInput): Promise<Address> {
    const { data, error } = await this.client
      .from('addresses')
      .update(patchToRow(patch))
      .eq('id', id)
      .select('*')
      .maybeSingle<AddressRow>();
    if (error) {
      throw new InternalServerErrorException(
        `update address: ${error.message}`,
      );
    }
    if (!data) {
      throw new NotFoundException('Address not found');
    }
    return rowToAddress(data);
  }

  async delete(id: string): Promise<boolean> {
    const { data, error } = await this.client
      .from('addresses')
      .delete()
      .eq('id', id)
      .select('id')
      .maybeSingle<{ id: string }>();
    if (error) {
      throw new InternalServerErrorException(
        `delete address: ${error.message}`,
      );
    }
    return data !== null;
  }
}
