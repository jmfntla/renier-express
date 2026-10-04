import { Injectable, Logger, OnApplicationBootstrap } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { resolvePersistenceMode } from '../../common/utils/persistence-mode';
import { PgService } from '../../postgres/pg.service';
import { detachJournalTriggers, restorePointsAvailable } from './restore-point';

/**
 * Makes sure an environment with simulation switched off is not journalling.
 *
 * The journal triggers are schema state: they outlive the process that
 * attached them. If staging is promoted, a dump is restored elsewhere, or
 * `SIMULATION_ENABLED` is simply flipped to false while a restore point is
 * still open, nothing in `SimulationModule` runs to clean up — the module is
 * not registered at all. The triggers would keep writing a before-image of
 * every row change into `simulation_journal` forever.
 *
 * So this is registered by `AppModule` unconditionally, outside
 * `SimulationModule`, and detaches the triggers whenever the flag is off. It
 * is the same shape as `ClockService` forcing the offset to zero: the feature
 * being disabled has to mean disabled, not merely unreachable.
 *
 * Any open restore point is marked released rather than rolled back. An
 * automatic rollback at boot would revert real work on the strength of an
 * environment variable, which is not a decision a process start should make.
 */
@Injectable()
export class SimulationJournalGuardService implements OnApplicationBootstrap {
  private readonly logger = new Logger(SimulationJournalGuardService.name);

  constructor(
    private readonly pg: PgService,
    private readonly configService: ConfigService,
  ) {}

  async onApplicationBootstrap(): Promise<void> {
    if (process.env.SIMULATION_ENABLED === 'true') {
      return;
    }
    if (resolvePersistenceMode(this.configService) !== 'postgres') {
      return;
    }

    try {
      if (!(await restorePointsAvailable(this.pg))) {
        return;
      }

      const dropped = await detachJournalTriggers(this.pg);
      const { rowCount } = await this.pg.query(
        `UPDATE simulation_restore_points
            SET status = 'released',
                closed_by = 'boot:simulation-disabled',
                closed_at = now()
          WHERE status = 'open'`,
      );
      if (rowCount) {
        await this.pg.query('DELETE FROM simulation_journal');
      }

      if (dropped > 0 || rowCount) {
        this.logger.warn(
          `SIMULATION_ENABLED is not "true", so simulation journalling was ` +
            `switched off: ${dropped} trigger(s) detached, ${rowCount ?? 0} ` +
            'open restore point(s) released. Their journals were discarded, ' +
            'so the changes they covered stand.',
        );
      }
    } catch (error) {
      this.logger.warn(
        `Could not verify that simulation journalling is off: ${
          (error as Error).message
        }`,
      );
    }
  }
}
