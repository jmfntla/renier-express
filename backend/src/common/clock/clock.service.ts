import { Injectable, Logger } from '@nestjs/common';
import { AppStore } from '../../store/app.store';

/**
 * The system's notion of "now".
 *
 * Business logic must read time from here rather than calling `new Date()`, so
 * a tester can move the clock forward and watch cutoffs, expiries and day
 * rollovers actually fire instead of waiting for them in real time.
 *
 * Scope is deliberate. This wraps *business* time — booking cutoffs, batch and
 * scheduled dates, intra-day expiry, GPS retention, reference-code date keys.
 * It does not wrap *infrastructure* time: JWT `iat`/`exp`, bcrypt, migrations
 * and DB column defaults keep using the real clock. Jumping token expiry
 * forward with the business date would either sign you out mid-test or mint a
 * token valid for months, and neither is a thing anyone wants to debug.
 *
 * The offset is global to the process and persisted in `system_config`, so a
 * restart mid-test does not silently snap time back. `SIMULATION_ENABLED`
 * gates it: when the flag is off the offset is forced to zero regardless of
 * what is stored, so a stale row can never bend time in production.
 */

export const SIMULATION_OFFSET_KEY = 'simulation_offset_ms';
export const SIMULATION_OFFSET_BY_KEY = 'simulation_offset_by';
export const SIMULATION_OFFSET_AT_KEY = 'simulation_offset_at';

export type ClockAdvanceHandler = () => Promise<string | void> | string | void;

export interface ClockAdvanceResult {
  name: string;
  ok: boolean;
  detail?: string;
}

export interface ClockState {
  enabled: boolean;
  realNow: string;
  simulatedNow: string;
  offsetMs: number;
  offsetLabel: string;
  changedBy?: string;
  changedAt?: string;
}

@Injectable()
export class ClockService {
  private readonly logger = new Logger(ClockService.name);
  private readonly handlers = new Map<string, ClockAdvanceHandler>();

  constructor(private readonly store: AppStore) {}

  /** Simulation is opt-in per environment and off unless explicitly enabled. */
  get enabled(): boolean {
    return process.env.SIMULATION_ENABLED === 'true';
  }

  get offsetMs(): number {
    if (!this.enabled) {
      return 0;
    }
    const raw = this.store.getSystemConfig<number>(SIMULATION_OFFSET_KEY, 0);
    return Number.isFinite(raw) ? Number(raw) : 0;
  }

  /** The current business time. Equals the wall clock when the offset is 0. */
  now(): Date {
    const offset = this.offsetMs;
    return offset === 0 ? new Date() : new Date(Date.now() + offset);
  }

  realNow(): Date {
    return new Date();
  }

  /**
   * Modules register catch-up work here. Jumping three days forward would
   * otherwise skip thousands of sweep intervals, leaving intra-day requests
   * that should have expired sitting in a pending state forever.
   */
  onAdvance(name: string, handler: ClockAdvanceHandler): void {
    this.handlers.set(name, handler);
  }

  async runAdvanceHandlers(): Promise<ClockAdvanceResult[]> {
    const results: ClockAdvanceResult[] = [];
    for (const [name, handler] of this.handlers) {
      try {
        const detail = await handler();
        results.push({ name, ok: true, detail: detail ?? undefined });
      } catch (error) {
        results.push({ name, ok: false, detail: (error as Error).message });
        this.logger.warn(`Clock catch-up "${name}" failed: ${error}`);
      }
    }
    return results;
  }

  private writeOffset(offsetMs: number, actor?: string): void {
    this.store.setSystemConfig(SIMULATION_OFFSET_KEY, offsetMs);
    this.store.setSystemConfig(SIMULATION_OFFSET_BY_KEY, actor ?? 'unknown');
    this.store.setSystemConfig(
      SIMULATION_OFFSET_AT_KEY,
      new Date().toISOString(),
    );
    this.logger.warn(
      `Simulated clock offset set to ${formatOffset(offsetMs)} by ${actor ?? 'unknown'}.`,
    );
  }

  setOffsetMs(offsetMs: number, actor?: string): void {
    this.writeOffset(Math.trunc(offsetMs), actor);
  }

  advanceMs(deltaMs: number, actor?: string): void {
    this.writeOffset(this.offsetMs + Math.trunc(deltaMs), actor);
  }

  setTo(target: Date, actor?: string): void {
    this.writeOffset(target.getTime() - Date.now(), actor);
  }

  reset(actor?: string): void {
    this.writeOffset(0, actor);
  }

  state(): ClockState {
    const offsetMs = this.offsetMs;
    return {
      enabled: this.enabled,
      realNow: new Date().toISOString(),
      simulatedNow: this.now().toISOString(),
      offsetMs,
      offsetLabel: formatOffset(offsetMs),
      changedBy: this.store.getSystemConfig<string | undefined>(
        SIMULATION_OFFSET_BY_KEY,
        undefined,
      ),
      changedAt: this.store.getSystemConfig<string | undefined>(
        SIMULATION_OFFSET_AT_KEY,
        undefined,
      ),
    };
  }
}

/** `+3d 04:15` / `-2h 00:30` / `none` — readable at a glance in the banner. */
export function formatOffset(offsetMs: number): string {
  if (offsetMs === 0) {
    return 'none';
  }
  const sign = offsetMs < 0 ? '-' : '+';
  const total = Math.abs(offsetMs);
  const days = Math.floor(total / 86_400_000);
  const hours = Math.floor((total % 86_400_000) / 3_600_000);
  const minutes = Math.floor((total % 3_600_000) / 60_000);
  const clock = `${String(hours).padStart(2, '0')}:${String(minutes).padStart(2, '0')}`;
  return days > 0 ? `${sign}${days}d ${clock}` : `${sign}${clock}`;
}
