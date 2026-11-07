import { Injectable, NotFoundException } from '@nestjs/common';
import { getCurrentTestRunId } from '../common/request-context';
import { PgService } from '../postgres/pg.service';
import { buildSet } from '../postgres/pg-helpers';
import { Profile, RegistrationStatus, UserRole } from '../store/types';
import {
  CreateProfileInput,
  ProfileRepository,
  ProfileWithHash,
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
  password_hash: string | null;
  registration_status: RegistrationStatus;
  dcph_id_photo_path: string | null;
  avatar_path: string | null;
  rejection_reason: string | null;
  invite_link_id: string | null;
  is_active: boolean;
  deleted_at: string | null;
  token_version: number;
  email_verified_at: string | null;
  pending_email: string | null;
  onboarding_completed_at: string | null;
  terms_version_accepted: string | null;
  terms_accepted_at: string | null;
  created_at: string;
  updated_at: string;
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
    deletedAt: row.deleted_at ?? undefined,
    tokenVersion: row.token_version ?? 0,
    emailVerifiedAt: row.email_verified_at ?? undefined,
    pendingEmail: row.pending_email ?? undefined,
    onboardingCompletedAt: row.onboarding_completed_at,
    termsVersionAccepted: row.terms_version_accepted,
    termsAcceptedAt: row.terms_accepted_at,
    createdAt: row.created_at,
    updatedAt: row.updated_at,
  };
}

function patchToRow(patch: UpdateProfileInput): Record<string, unknown> {
  const out: Record<string, unknown> = {};
  if (patch.role !== undefined) out.role = patch.role;
  if (patch.fullName !== undefined) out.full_name = patch.fullName;
  if (patch.contactNumber !== undefined) {
    out.contact_number = patch.contactNumber;
  }
  if (patch.email !== undefined) out.email = patch.email;
  if (patch.registrationStatus !== undefined) {
    out.registration_status = patch.registrationStatus;
  }
  if (patch.dcphIdPhotoPath !== undefined) {
    out.dcph_id_photo_path = patch.dcphIdPhotoPath ?? null;
  }
  if (patch.avatarPath !== undefined)
    out.avatar_path = patch.avatarPath ?? null;
  if (patch.rejectionReason !== undefined) {
    out.rejection_reason = patch.rejectionReason ?? null;
  }
  if (patch.inviteLinkId !== undefined) {
    out.invite_link_id = patch.inviteLinkId ?? null;
  }
  if (patch.deletedAt !== undefined) out.deleted_at = patch.deletedAt;
  if (patch.isActive !== undefined) out.is_active = patch.isActive;
  // Both are explicitly nullable: clearing them is a real operation --
  // pending_email on confirm or cancel, email_verified_at when a change of
  // address puts the account back to unproven.
  if (patch.emailVerifiedAt !== undefined) {
    out.email_verified_at = patch.emailVerifiedAt ?? null;
  }
  if (patch.pendingEmail !== undefined) {
    out.pending_email = patch.pendingEmail ?? null;
  }
  if (patch.onboardingCompletedAt !== undefined) {
    out.onboarding_completed_at = patch.onboardingCompletedAt;
  }
  if (patch.termsVersionAccepted !== undefined) {
    out.terms_version_accepted = patch.termsVersionAccepted;
  }
  if (patch.termsAcceptedAt !== undefined) {
    out.terms_accepted_at = patch.termsAcceptedAt;
  }
  out.updated_at = new Date().toISOString();
  return out;
}

@Injectable()
export class PostgresProfileRepository extends ProfileRepository {
  constructor(private readonly pg: PgService) {
    super();
  }

  async anonymize(id: string, deletedAt?: string): Promise<void> {
    await this.pg.query(
      `UPDATE profiles SET full_name='Deleted user', contact_number='', email='deleted-' || id::text || '@deleted.invalid', password_hash=NULL, pending_email=NULL, email_verified_at=NULL, avatar_path=NULL, dcph_id_photo_path=NULL, rejection_reason=NULL, is_active=false, registration_status='rejected', deleted_at=COALESCE($2::timestamptz,now()), updated_at=now() WHERE id=$1`,
      [id, deletedAt ?? null],
    );
  }

  async isImagePathReferenced(
    bucket: 'avatars' | 'dcph-ids',
    objectPath: string,
    excludingProfileId: string,
  ): Promise<boolean> {
    const column = bucket === 'avatars' ? 'avatar_path' : 'dcph_id_photo_path';
    const { rows } = await this.pg.query<{ referenced: boolean }>(
      `SELECT EXISTS (SELECT 1 FROM profiles WHERE ${column}=$1 AND id<>$2) AS referenced`,
      [objectPath, excludingProfileId],
    );
    return rows[0].referenced;
  }

  async list(): Promise<Profile[]> {
    const { rows } = await this.pg.query<ProfileRow>(
      'SELECT * FROM profiles ORDER BY created_at DESC',
    );
    return rows.map(rowToProfile);
  }

  async listByRegistrationStatus(
    status: RegistrationStatus,
  ): Promise<Profile[]> {
    const { rows } = await this.pg.query<ProfileRow>(
      'SELECT * FROM profiles WHERE registration_status = $1 AND deleted_at IS NULL ORDER BY created_at DESC',
      [status],
    );
    return rows.map(rowToProfile);
  }

  async listByRole(role: UserRole): Promise<Profile[]> {
    const { rows } = await this.pg.query<ProfileRow>(
      'SELECT * FROM profiles WHERE role = $1 AND deleted_at IS NULL ORDER BY created_at ASC',
      [role],
    );
    return rows.map(rowToProfile);
  }

  async getById(id: string): Promise<Profile | undefined> {
    const { rows } = await this.pg.query<ProfileRow>(
      'SELECT * FROM profiles WHERE id = $1',
      [id],
    );
    return rows[0] ? rowToProfile(rows[0]) : undefined;
  }

  async getByAuthId(authId: string): Promise<Profile | undefined> {
    const { rows } = await this.pg.query<ProfileRow>(
      'SELECT * FROM profiles WHERE auth_id = $1',
      [authId],
    );
    return rows[0] ? rowToProfile(rows[0]) : undefined;
  }

  async getByEmail(email: string): Promise<Profile | undefined> {
    const { rows } = await this.pg.query<ProfileRow>(
      'SELECT * FROM profiles WHERE lower(email) = lower($1) LIMIT 1',
      [email],
    );
    return rows[0] ? rowToProfile(rows[0]) : undefined;
  }

  async getByEmailWithHash(
    email: string,
  ): Promise<ProfileWithHash | undefined> {
    const { rows } = await this.pg.query<ProfileRow>(
      'SELECT * FROM profiles WHERE lower(email) = lower($1) LIMIT 1',
      [email],
    );
    if (!rows[0]) {
      return undefined;
    }
    return {
      profile: rowToProfile(rows[0]),
      passwordHash: rows[0].password_hash,
    };
  }

  async bumpTokenVersion(id: string): Promise<number> {
    const { rows } = await this.pg.query<{ token_version: number }>(
      `UPDATE profiles SET token_version = token_version + 1, updated_at = now()
       WHERE id = $1 RETURNING token_version`,
      [id],
    );
    return rows[0]?.token_version ?? 0;
  }

  async setPasswordHash(id: string, passwordHash: string): Promise<void> {
    await this.pg.query(
      'UPDATE profiles SET password_hash = $1, updated_at = now() WHERE id = $2',
      [passwordHash, id],
    );
  }

  async create(input: CreateProfileInput): Promise<Profile> {
    const { rows } = await this.pg.query<ProfileRow>(
      `INSERT INTO profiles
         (auth_id, test_run_id, role, full_name, contact_number, email,
          password_hash, registration_status, dcph_id_photo_path, avatar_path,
          rejection_reason, invite_link_id, is_active, email_verified_at,
          onboarding_completed_at, deleted_at, terms_version_accepted,
          terms_accepted_at)
       VALUES ($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12,$13,$14,$15,$16,$17,$18)
       RETURNING *`,
      [
        input.authId,
        input.testRunId ?? getCurrentTestRunId() ?? null,
        input.role,
        input.fullName,
        input.contactNumber,
        input.email,
        input.passwordHash ?? null,
        input.registrationStatus,
        input.dcphIdPhotoPath ?? null,
        input.avatarPath ?? null,
        input.rejectionReason ?? null,
        input.inviteLinkId ?? null,
        input.isActive,
        input.emailVerifiedAt ?? null,
        input.onboardingCompletedAt ?? null,
        input.deletedAt ?? null,
        input.termsVersionAccepted ?? null,
        input.termsAcceptedAt ?? null,
      ],
    );
    return rowToProfile(rows[0]);
  }

  async update(id: string, patch: UpdateProfileInput): Promise<Profile> {
    const { clause, values } = buildSet(patchToRow(patch));
    const { rows } = await this.pg.query<ProfileRow>(
      `UPDATE profiles SET ${clause} WHERE id = $${values.length + 1} RETURNING *`,
      [...values, id],
    );
    if (!rows[0]) {
      throw new NotFoundException('Profile not found');
    }
    return rowToProfile(rows[0]);
  }
}
