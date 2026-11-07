import { batchCodeFor } from './batch-code';
it.each([['makati', 'MKT'], ['bulacan', 'BUL'], ['other', 'BUL']])('formats %s', (assignedHub, hub) => {
  expect(batchCodeFor({ batchDate: '2026-11-07', assignedHub, clusterLabel: 0 })).toBe(`RE-20261107-${hub}-01`);
});
