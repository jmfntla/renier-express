import { AccountDeletionController } from './account-deletion.controller';
import { AccountDeletionService } from './account-deletion.service';
import { DeletionRequest, Profile } from '../../store/types';

describe('AccountDeletionController requester responses', () => {
  const row: DeletionRequest = {
    id: 'request-id',
    profileId: 'private-profile-id',
    status: 'pending',
    reason: 'Reason',
    requestedAt: '2030-01-01T00:00:00Z',
    decidedAt: null,
    decisionNote: null,
    decidedBy: 'private-reviewer-id',
    testRunId: 'private-test-run',
  };
  const safe = {
    id: row.id,
    status: row.status,
    reason: row.reason,
    requestedAt: row.requestedAt,
    decidedAt: row.decidedAt,
    decisionNote: row.decisionNote,
  };
  it.each(['request', 'latest', 'cancel'] as const)(
    'returns only public fields for %s',
    async (method) => {
      const service = { [method]: jest.fn().mockResolvedValue(row) };
      const controller = new AccountDeletionController(
        service as unknown as AccountDeletionService,
      );
      const req = { user: { id: row.profileId } as Profile };
      const response =
        method === 'request'
          ? await controller.request(req, { currentPassword: 'secret' })
          : await controller[method](req);
      expect(response).toEqual(safe);
      expect(Object.keys(response!)).toHaveLength(6);
    },
  );
  it('preserves null when the requester has no request', async () => {
    const service = { latest: jest.fn().mockResolvedValue(null) };
    const controller = new AccountDeletionController(
      service as unknown as AccountDeletionService,
    );
    expect(
      await controller.latest({ user: { id: 'profile-id' } as Profile }),
    ).toBeNull();
  });
});
