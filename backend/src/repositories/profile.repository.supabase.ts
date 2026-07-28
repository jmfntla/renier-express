import {
  Injectable,
  InternalServerErrorException,
  NotFoundException,
} from '@nestjs/common';
import { SupabaseClient } from '@supabase/supabase-js';
import { getCurrentTestRunId } from '../common/request-context';
import { SupabaseService } from '../supabase/supabase.service';
import { Profile, RegistrationStatus, UserRole } from '../store/types';
import {
  CreateProfileInput,
  ProfileRepository,
  UpdateProfileInput,
} from './profile.repository';

interface ProfileRow {
  id: string;
  auth_id: string | null;
  test_run_id: string | null;
  role: UserRole;
  full_name: string;
  contact_number: string;
  email: string;
  registration_status: RegistrationStatus;
  dcph_id_photo_path?: string | null;
  avatar_path?: string | null;
  rejection_reason: string | null;
  invite_link_id: string | null;
  is_active: boolean;
  created_at: string;
  updated_at: string;
}

function isMissingColumnError(error: { message: string }, column: string) {
  return (
    error.message.includes(`'${column}' column`) ||
    error.message.includes(`"${column}" column`) ||
    error.message.includes(`Could not find the '${column}' column`) ||
    error.message.includes(`Could not find the "${column}" column`)
  );
}

function missingDcphIdPhotoPathPatchMessage() {
  return (
    'DCPH ID photo registration requires the live database profile photo patch. ' +
    'Apply backend/supabase/patches/2026-05-08-profile-dcph-id-photo-path.sql and restart the backend.'
  );
}

function rowToProfile(row: ProfileRow): Profile {
  return {
    id: row.id,
    authId: row.auth_id ?? '',
    testRunId: row.test_run_id ?? undefined,
    role: row.role,
    fullName: row.full_name,
    contactNumber: row.contact_number,
    email: row.email,
    password: '',
    registrationStatus: row.registration_status,
    dcphIdPhotoPath: row.dcph_id_photo_path ?? undefined,
    avatarPath: row.avatar_path ?? undefined,
    rejectionReason: row.rejection_reason ?? undefined,
    inviteLinkId: row.invite_link_id ?? undefined,
    isActive: row.is_active,
    createdAt: row.created_at,
    updatedAt: row.updated_at,
  };
}

function patchToRow(patch: UpdateProfileInput): Record<string, unknown> {
  const out: Record<string, unknown> = {};
  if (patch.role !== undefined) out.role = patch.role;
  if (patch.fullName !== undefined) out.full_name = patch.fullName;
  if (patch.contactNumber !== undefined)
    out.contact_number = patch.contactNumber;
  if (patch.email !== undefined) out.email = patch.email;
  if (patch.registrationStatus !== undefined)
    out.registration_status = patch.registrationStatus;
  if (patch.dcphIdPhotoPath !== undefined)
    out.dcph_id_photo_path = patch.dcphIdPhotoPath ?? null;
  if (patch.avatarPath !== undefined)
    out.avatar_path = patch.avatarPath ?? null;
  if (patch.rejectionReason !== undefined)
    out.rejection_reason = patch.rejectionReason ?? null;
  if (patch.inviteLinkId !== undefined)
    out.invite_link_id = patch.inviteLinkId ?? null;
  if (patch.isActive !== undefined) out.is_active = patch.isActive;
  out.updated_at = new Date().toISOString();
  return out;
}

@Injectable()
export class SupabaseProfileRepository extends ProfileRepository {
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

  async list(): Promise<Profile[]> {
    const { data, error } = await this.client
      .from('profiles')
      .select('*')
      .returns<ProfileRow[]>();
    if (error) {
      throw new InternalServerErrorException(`list profiles: ${error.message}`);
    }
    return (data ?? []).map(rowToProfile);
  }

  async listByRegistrationStatus(
    status: RegistrationStatus,
  ): Promise<Profile[]> {
    const { data, error } = await this.client
      .from('profiles')
      .select('*')
      .eq('registration_status', status)
      .returns<ProfileRow[]>();
    if (error) {
      throw new InternalServerErrorException(
        `list profiles by status: ${error.message}`,
      );
    }
    return (data ?? []).map(rowToProfile);
  }

  async getById(id: string): Promise<Profile | undefined> {
    const { data, error } = await this.client
      .from('profiles')
      .select('*')
      .eq('id', id)
      .maybeSingle<ProfileRow>();
    if (error) {
      throw new InternalServerErrorException(
        `get profile by id: ${error.message}`,
      );
    }
    return data ? rowToProfile(data) : undefined;
  }

  async getByAuthId(authId: string): Promise<Profile | undefined> {
    const { data, error } = await this.client
      .from('profiles')
      .select('*')
      .eq('auth_id', authId)
      .maybeSingle<ProfileRow>();
    if (error) {
      throw new InternalServerErrorException(
        `get profile by auth_id: ${error.message}`,
      );
    }
    return data ? rowToProfile(data) : undefined;
  }

  async getByEmail(email: string): Promise<Profile | undefined> {
    const { data, error } = await this.client
      .from('profiles')
      .select('*')
      .ilike('email', email)
      .maybeSingle<ProfileRow>();
    if (error) {
      throw new InternalServerErrorException(
        `get profile by email: ${error.message}`,
      );
    }
    return data ? rowToProfile(data) : undefined;
  }

  async create(input: CreateProfileInput): Promise<Profile> {
    const payload: Record<string, unknown> = {
      auth_id: input.authId,
      test_run_id: input.testRunId ?? getCurrentTestRunId() ?? null,
      role: input.role,
      full_name: input.fullName,
      contact_number: input.contactNumber,
      email: input.email,
      registration_status: input.registrationStatus,
      rejection_reason: input.rejectionReason ?? null,
      invite_link_id: input.inviteLinkId ?? null,
      is_active: input.isActive,
    };
    if (input.dcphIdPhotoPath !== undefined) {
      payload.dcph_id_photo_path = input.dcphIdPhotoPath;
    }

    const { data, error } = await this.client
      .from('profiles')
      .insert(payload)
      .select('*')
      .single<ProfileRow>();
    if (error || !data) {
      if (
        error &&
        Object.prototype.hasOwnProperty.call(payload, 'dcph_id_photo_path') &&
        isMissingColumnError(error, 'dcph_id_photo_path')
      ) {
        throw new InternalServerErrorException(
          missingDcphIdPhotoPathPatchMessage(),
        );
      }
      throw new InternalServerErrorException(
        `create profile: ${error?.message ?? 'unknown error'}`,
      );
    }
    return rowToProfile(data);
  }

  async update(id: string, patch: UpdateProfileInput): Promise<Profile> {
    const payload = patchToRow(patch);
    const { data, error } = await this.client
      .from('profiles')
      .update(payload)
      .eq('id', id)
      .select('*')
      .maybeSingle<ProfileRow>();
    if (error) {
      if (
        Object.prototype.hasOwnProperty.call(payload, 'dcph_id_photo_path') &&
        isMissingColumnError(error, 'dcph_id_photo_path')
      ) {
        throw new InternalServerErrorException(
          missingDcphIdPhotoPathPatchMessage(),
        );
      }
      throw new InternalServerErrorException(
        `update profile: ${error.message}`,
      );
    }
    if (!data) {
      throw new NotFoundException('Profile not found');
    }
    return rowToProfile(data);
  }
}
