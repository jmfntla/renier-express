import { ClockService } from '../common/clock/clock.service';
import { Injectable, NotFoundException, Optional } from '@nestjs/common';
import { randomUUID } from 'crypto';
import { AppStore } from '../store/app.store';
import { withRequestTestRunId } from '../common/request-context';
import {
  DeletionRequestRepository,
  CreateDeletionRequestInput,
  DecideDeletionRequestInput,
} from './deletion-request.repository';
@Injectable()
export class InMemoryDeletionRequestRepository extends DeletionRequestRepository {
  constructor(
    private readonly store: AppStore,
    @Optional() private readonly clock: ClockService = new ClockService(store),
  ) {
    super();
  }
  async listForProfile(profileId: string) {
    return (await this.list()).filter((item) => item.profileId === profileId);
  }
  async list() {
    return this.store.listDeletionRequests();
  }
  async getById(id: string) {
    return (await this.list()).find((item) => item.id === id);
  }
  async create(input: CreateDeletionRequestInput) {
    return this.store.saveDeletionRequest({
      ...withRequestTestRunId(input),
      id: randomUUID(),
      status: 'pending',
      requestedAt: input.requestedAt ?? this.clock.now().toISOString(),
      decidedAt: null,
      decidedBy: null,
      decisionNote: null,
    });
  }
  async decide(id: string, patch: DecideDeletionRequestInput) {
    const request = await this.getById(id);
    if (!request) throw new NotFoundException('Deletion request not found');
    return this.store.saveDeletionRequest({ ...request, ...patch });
  }
}
