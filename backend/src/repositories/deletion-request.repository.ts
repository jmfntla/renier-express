import { DeletionRequest, DeletionRequestStatus } from '../store/types';
export type CreateDeletionRequestInput = Pick<
  DeletionRequest,
  'profileId' | 'reason' | 'testRunId'
> & { requestedAt?: string };
export type DecideDeletionRequestInput = {
  status: DeletionRequestStatus;
  decidedAt: string;
  decidedBy: string;
  decisionNote: string | null;
};
export abstract class DeletionRequestRepository {
  abstract listForProfile(profileId: string): Promise<DeletionRequest[]>;
  abstract list(): Promise<DeletionRequest[]>;
  abstract getById(id: string): Promise<DeletionRequest | undefined>;
  abstract create(input: CreateDeletionRequestInput): Promise<DeletionRequest>;
  abstract decide(
    id: string,
    patch: DecideDeletionRequestInput,
  ): Promise<DeletionRequest>;
}
