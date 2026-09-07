import { InviteLink } from '../store/types';

export type CreateInviteLinkInput = Omit<InviteLink, 'id' | 'createdAt'>;

export abstract class InviteLinkRepository {
  abstract create(input: CreateInviteLinkInput): Promise<InviteLink>;
  abstract list(): Promise<InviteLink[]>;
  abstract findByToken(token: string): Promise<InviteLink | undefined>;
  abstract markUsed(id: string, usedBy: string): Promise<InviteLink>;
}
