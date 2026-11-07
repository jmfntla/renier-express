import { Injectable, NotFoundException } from '@nestjs/common';
import { PgService } from '../postgres/pg.service';
import { buildSet } from '../postgres/pg-helpers';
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
  if (patch.personName !== undefined)
    out.person_name = patch.personName ?? null;
  if (patch.contactNumber !== undefined) {
    out.contact_number = patch.contactNumber ?? null;
  }
  if (patch.addressType !== undefined) {
    out.address_type = patch.addressType ?? null;
  }
  return out;
}

@Injectable()
export class PostgresAddressRepository extends AddressRepository {
  async deleteForProfile(profileId: string): Promise<void> {
    await this.pg.query('DELETE FROM addresses WHERE profile_id = $1', [
      profileId,
    ]);
  }

  constructor(private readonly pg: PgService) {
    super();
  }

  async listForProfile(profileId: string): Promise<Address[]> {
    const { rows } = await this.pg.query<AddressRow>(
      'SELECT * FROM addresses WHERE profile_id = $1 ORDER BY created_at ASC',
      [profileId],
    );
    return rows.map(rowToAddress);
  }

  async getById(id: string): Promise<Address | undefined> {
    const { rows } = await this.pg.query<AddressRow>(
      'SELECT * FROM addresses WHERE id = $1',
      [id],
    );
    return rows[0] ? rowToAddress(rows[0]) : undefined;
  }

  async create(input: CreateAddressInput): Promise<Address> {
    const { rows } = await this.pg.query<AddressRow>(
      `INSERT INTO addresses
         (profile_id, label, formatted_address, latitude, longitude, place_id,
          notes, is_default, person_name, contact_number, address_type)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11)
       RETURNING *`,
      [
        input.profileId,
        input.label,
        input.formattedAddress,
        input.latitude,
        input.longitude,
        input.placeId ?? null,
        input.notes ?? null,
        input.isDefault,
        input.personName ?? null,
        input.contactNumber ?? null,
        input.addressType ?? null,
      ],
    );
    return rowToAddress(rows[0]);
  }

  async update(id: string, patch: UpdateAddressInput): Promise<Address> {
    const row = patchToRow(patch);
    if (Object.keys(row).length === 0) {
      const existing = await this.getById(id);
      if (!existing) throw new NotFoundException('Address not found');
      return existing;
    }
    const { clause, values } = buildSet(row);
    const { rows } = await this.pg.query<AddressRow>(
      `UPDATE addresses SET ${clause} WHERE id = $${values.length + 1} RETURNING *`,
      [...values, id],
    );
    if (!rows[0]) {
      throw new NotFoundException('Address not found');
    }
    return rowToAddress(rows[0]);
  }

  async delete(id: string): Promise<boolean> {
    const { rows } = await this.pg.query<{ id: string }>(
      'DELETE FROM addresses WHERE id = $1 RETURNING id',
      [id],
    );
    return rows.length > 0;
  }
}
