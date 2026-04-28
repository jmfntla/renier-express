import {
  Injectable,
  InternalServerErrorException,
  NotFoundException,
} from '@nestjs/common';
import { SupabaseClient } from '@supabase/supabase-js';
import { SupabaseService } from '../supabase/supabase.service';
import { InviteLink } from '../store/types';
import {
  CreateInviteLinkInput,
  InviteLinkRepository,
} from './invite-link.repository';

interface InviteLinkRow {
  id: string;
  created_by: string | null;
  token: string;
  expires_at: string;
  used_by: string | null;
  used_at: string | null;
  created_at: string;
}

function rowToInvite(row: InviteLinkRow): InviteLink {
  return {
    id: row.id,
    createdBy: row.created_by ?? '',
    token: row.token,
    expiresAt: row.expires_at,
    usedBy: row.used_by ?? undefined,
    usedAt: row.used_at ?? undefined,
    createdAt: row.created_at,
  };
}

@Injectable()
export class SupabaseInviteLinkRepository extends InviteLinkRepository {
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

  async create(input: CreateInviteLinkInput): Promise<InviteLink> {
    const { data, error } = await this.client
      .from('invite_links')
      .insert({
        created_by: input.createdBy,
        token: input.token,
        expires_at: input.expiresAt,
        used_by: input.usedBy ?? null,
        used_at: input.usedAt ?? null,
      })
      .select('*')
      .single<InviteLinkRow>();
    if (error || !data) {
      throw new InternalServerErrorException(
        `create invite: ${error?.message ?? 'unknown error'}`,
      );
    }
    return rowToInvite(data);
  }

  async findByToken(token: string): Promise<InviteLink | undefined> {
    const { data, error } = await this.client
      .from('invite_links')
      .select('*')
      .eq('token', token)
      .maybeSingle<InviteLinkRow>();
    if (error) {
      throw new InternalServerErrorException(
        `find invite: ${error.message}`,
      );
    }
    return data ? rowToInvite(data) : undefined;
  }

  async markUsed(id: string, usedBy: string): Promise<InviteLink> {
    const { data, error } = await this.client
      .from('invite_links')
      .update({ used_by: usedBy, used_at: new Date().toISOString() })
      .eq('id', id)
      .select('*')
      .maybeSingle<InviteLinkRow>();
    if (error) {
      throw new InternalServerErrorException(
        `mark invite used: ${error.message}`,
      );
    }
    if (!data) {
      throw new NotFoundException('Invite not found');
    }
    return rowToInvite(data);
  }
}
