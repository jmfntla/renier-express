import { Injectable, NotFoundException } from '@nestjs/common';
import { AppStore } from '../store/app.store';
import { InviteLink } from '../store/types';
import {
  CreateInviteLinkInput,
  InviteLinkRepository,
} from './invite-link.repository';

@Injectable()
export class InMemoryInviteLinkRepository extends InviteLinkRepository {
  constructor(private readonly store: AppStore) {
    super();
  }

  create(input: CreateInviteLinkInput): Promise<InviteLink> {
    return Promise.resolve(this.store.createInviteLink(input));
  }

  list(): Promise<InviteLink[]> {
    return Promise.resolve(this.store.listInviteLinks());
  }

  findByToken(token: string): Promise<InviteLink | undefined> {
    return Promise.resolve(this.store.findInviteByToken(token));
  }

  markUsed(id: string, usedBy: string): Promise<InviteLink> {
    const invite = this.store.findInviteById(id);
    if (!invite) {
      throw new NotFoundException('Invite not found');
    }
    invite.usedBy = usedBy;
    invite.usedAt = new Date().toISOString();
    this.store.saveInvite(invite);
    return Promise.resolve(invite);
  }
}
