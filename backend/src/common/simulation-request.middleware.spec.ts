import { AppStore } from '../store/app.store';
import { ClockService, SIMULATION_OFFSET_KEY } from './clock/clock.service';
import { getCurrentTestRunId } from './request-context';
import {
  SIMULATED_CLOCK_HEADER,
  simulationRequestMiddleware,
} from './simulation-request.middleware';

/**
 * Both halves of this middleware are easy to get wrong in a way nothing else
 * notices.
 *
 * The clock header is the only thing that makes a moved simulated clock
 * visible to the mobile app; drop it and the panel still reports the new time
 * while every screen shows the real one.
 *
 * The run-tag scoping is the opposite risk. It is a switch that makes every
 * list match `test_run_id = <tag>` instead of `test_run_id IS NULL`, so in an
 * environment with no simulation data a caller who sends the header sees
 * nothing at all. It must not be reachable with the flag off.
 */
describe('simulationRequestMiddleware', () => {
  let store: AppStore;
  let clock: ClockService;

  function run(
    enabled: boolean,
    headers: Record<string, string | string[]> = {},
  ): { headersSet: Record<string, string>; seenTestRunId?: string } {
    const headersSet: Record<string, string> = {};
    let seenTestRunId: string | undefined;

    const middleware = simulationRequestMiddleware(clock, enabled);
    middleware(
      { headers } as never,
      {
        setHeader: (name: string, value: string) => {
          headersSet[name] = value;
        },
      } as never,
      (() => {
        seenTestRunId = getCurrentTestRunId();
      }) as never,
    );

    return { headersSet, seenTestRunId };
  }

  beforeEach(() => {
    process.env.SIMULATION_ENABLED = 'true';
    store = new AppStore();
    clock = new ClockService(store);
  });

  afterEach(() => {
    delete process.env.SIMULATION_ENABLED;
  });

  it('reports the current clock offset on every response', () => {
    store.setSystemConfig(SIMULATION_OFFSET_KEY, 259_200_000);
    expect(run(true).headersSet[SIMULATED_CLOCK_HEADER]).toBe('259200000');
  });

  it('reports a zero offset rather than omitting the header', () => {
    // A client that only ever sees the header when the clock has moved has no
    // way to find out it has moved back.
    expect(run(true).headersSet[SIMULATED_CLOCK_HEADER]).toBe('0');
  });

  it('sends no clock header at all when simulation is off', () => {
    expect(run(false).headersSet).toEqual({});
  });

  it('scopes the request to the run tag it was given', () => {
    expect(run(true, { 'x-test-run-id': 'sim-abcdefgh' }).seenTestRunId).toBe(
      'sim-abcdefgh',
    );
  });

  it('treats a blank run tag as absent', () => {
    expect(run(true, { 'x-test-run-id': '   ' }).seenTestRunId).toBeUndefined();
  });

  it('takes the first value when the header is repeated', () => {
    expect(
      run(true, { 'x-test-run-id': ['sim-first1', 'sim-second'] })
        .seenTestRunId,
    ).toBe('sim-first1');
  });

  it('ignores the run tag entirely when simulation is off', () => {
    // The consequence if this regresses: anyone can blank every list in
    // production by sending one header.
    expect(
      run(false, { 'x-test-run-id': 'sim-abcdefgh' }).seenTestRunId,
    ).toBeUndefined();
  });
});
