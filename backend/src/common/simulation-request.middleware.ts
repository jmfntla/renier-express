import type { NextFunction, Request, Response } from 'express';
import { ClockService } from './clock/clock.service';
import { runWithRequestContext } from './request-context';

/**
 * Business-time drift from the wall clock, in milliseconds, on every response.
 *
 * Mirrored in `mobile/lib/services/api_client.dart` as
 * `ApiClient.simulatedClockHeader`.
 */
export const SIMULATED_CLOCK_HEADER = 'X-Simulated-Clock-Offset-Ms';

/**
 * The two simulation concerns that have to sit in front of every route.
 *
 * Both used to be inline in `bootstrap()`, where nothing could reach them. The
 * run-tag half in particular is a scoping switch that silences every list it
 * touches, and "is it gated?" is not a question to answer by reading main.ts.
 *
 * 1. **Announce the clock.** The response says how far business time is from
 *    the wall clock, so a client can follow the simulated clock instead of
 *    trusting its own device. Without it, moving the clock changed nothing a
 *    tester could see: the mobile app derives "today" — every date filter,
 *    every picker default, the rider's route day — from the handset, so an
 *    admin who jumped the server three days forward still saw the real date
 *    everywhere. Only sent while simulation is enabled; in production the
 *    offset is always zero and the header would be noise on every response.
 *
 * 2. **Scope reads to a run.** `X-Test-Run-Id` makes the repositories match
 *    `test_run_id = <tag>` instead of `test_run_id IS NULL`. That is a testing
 *    affordance and is gated with the rest of them: left ungated, any caller
 *    in production can send one header and have every list come back empty,
 *    because no real row carries a tag.
 */
export function simulationRequestMiddleware(
  clock: ClockService,
  simulationEnabled: boolean,
) {
  return (request: Request, response: Response, next: NextFunction): void => {
    if (!simulationEnabled) {
      next();
      return;
    }

    response.setHeader(SIMULATED_CLOCK_HEADER, String(clock.offsetMs));

    const raw = request.headers['x-test-run-id'];
    const testRunId = Array.isArray(raw) ? raw[0] : raw;
    runWithRequestContext({ testRunId: testRunId?.trim() || undefined }, next);
  };
}
