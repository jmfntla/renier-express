import {
  BadRequestException,
  ConflictException,
  Injectable,
  Logger,
  NotFoundException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { ClockService } from '../../common/clock/clock.service';
import { resolvePersistenceMode } from '../../common/utils/persistence-mode';
import { PgService } from '../../postgres/pg.service';
import { NotificationPreferencesRepository } from '../../repositories/notification-preferences.repository';
import { SystemConfigRepository } from '../../repositories/system-config.repository';
import { AppStore } from '../../store/app.store';
import {
  RestorePoint,
  RollbackResult,
  getOpenRestorePoint,
  getRestorePoint,
  listRestorePoints,
  openRestorePoint,
  releaseRestorePoint,
  rollbackRestorePoint,
} from './restore-point';

/**
 * Start and end markers for a simulation session.
 *
 * Tag teardown answers "delete what the seeder wrote". This answers the other
 * half: "put the database back the way it was before I started poking at it".
 * Anything done between opening a restore point and rolling it back is
 * reverted, whoever did it and however — the seeder, the admin app, a rider's
 * handset, Swagger, a psql session. See `restore-point.ts` for the mechanism.
 */
@Injectable()
export class RestorePointService {
  private readonly logger = new Logger(RestorePointService.name);

  constructor(
    private readonly pg: PgService,
    private readonly clock: ClockService,
    private readonly configService: ConfigService,
    private readonly store: AppStore,
    private readonly systemConfig: SystemConfigRepository,
    private readonly notificationPreferences: NotificationPreferencesRepository,
  ) {}

  private assertPostgres(): void {
    if (resolvePersistenceMode(this.configService) !== 'postgres') {
      throw new BadRequestException(
        'Restore points require PERSISTENCE_MODE=postgres. The in-memory ' +
          'store has no journal, so a restart is the only rollback it has.',
      );
    }
  }

  /** Postgres raises 55006 for "a window is already open" / "not open". */
  private translate(error: unknown): never {
    const code = (error as { code?: string } | null)?.code;
    const message =
      (error as Error).message ?? 'Restore point operation failed';
    if (code === '55006') {
      throw new ConflictException(message);
    }
    if (code === '22023') {
      throw new BadRequestException(message);
    }
    if (code === '42883' || code === '42P01') {
      throw new BadRequestException(
        'The restore-point tables are missing. Apply ' +
          'db/migrations/0011_simulation_restore_points.sql (it runs on boot ' +
          'when MIGRATE_ON_BOOT is on).',
      );
    }
    throw error as Error;
  }

  async list(): Promise<RestorePoint[]> {
    this.assertPostgres();
    try {
      return await listRestorePoints(this.pg);
    } catch (error) {
      this.translate(error);
    }
  }

  /** The open window, or undefined. Safe to call in any persistence mode. */
  async open(): Promise<RestorePoint | undefined> {
    if (resolvePersistenceMode(this.configService) !== 'postgres') {
      return undefined;
    }
    try {
      return await getOpenRestorePoint(this.pg);
    } catch (error) {
      // Surfacing this as a failure would take the whole control panel down
      // over a missing migration, which is the moment the operator most needs
      // the rest of the panel.
      this.logger.warn(
        `Could not read the open restore point: ${(error as Error).message}`,
      );
      return undefined;
    }
  }

  async start(label: string, actor: string): Promise<RestorePoint> {
    this.assertPostgres();
    try {
      const point = await openRestorePoint(
        this.pg,
        label,
        actor,
        this.clock.offsetMs,
      );
      this.logger.warn(
        `Restore point "${point.label}" opened by ${actor}. Every row change ` +
          'from now on is journalled until it is rolled back or released.',
      );
      return point;
    } catch (error) {
      this.translate(error);
    }
  }

  async rollback(
    id: string,
    confirmLabel: string,
    actor: string,
  ): Promise<{ point: RestorePoint; result: RollbackResult }> {
    this.assertPostgres();
    const existing = await this.require(id);
    if (existing.status !== 'open') {
      throw new ConflictException(
        `Restore point "${existing.label}" is already ${existing.status}.`,
      );
    }
    if (confirmLabel !== existing.label) {
      throw new BadRequestException(
        'confirmLabel must match the restore point label exactly.',
      );
    }

    let result: RollbackResult;
    try {
      result = await rollbackRestorePoint(this.pg, id, actor);
    } catch (error) {
      this.translate(error);
    }

    await this.rebuildCachedTables();
    this.restoreClock(existing, actor);

    this.logger.warn(
      `Restore point "${existing.label}" rolled back by ${actor}: ` +
        `${result.reverted} row change(s) reverted.`,
    );
    if (!result.foreignKeysSuspended) {
      this.logger.warn(
        'The rollback ran without suspending foreign-key triggers (the ' +
          'database role is not a superuser). Verify the restored state.',
      );
    }

    const point = (await this.require(id)) ?? existing;
    return { point, result };
  }

  async release(
    id: string,
    actor: string,
  ): Promise<{ point: RestorePoint; discarded: number }> {
    this.assertPostgres();
    const existing = await this.require(id);
    if (existing.status !== 'open') {
      throw new ConflictException(
        `Restore point "${existing.label}" is already ${existing.status}.`,
      );
    }

    let discarded: number;
    try {
      ({ discarded } = await releaseRestorePoint(this.pg, id, actor));
    } catch (error) {
      this.translate(error);
    }

    this.logger.warn(
      `Restore point "${existing.label}" released by ${actor}: ` +
        `${discarded} journalled change(s) discarded and kept as-is.`,
    );
    return { point: (await this.require(id)) ?? existing, discarded };
  }

  /**
   * Two tables are cached in process, and the rollback went around the cache.
   *
   * `system_config` and `notification_preferences` are read from `AppStore`
   * and only written through to the database, so reverting the rows leaves the
   * process serving the values the rollback just undid. The simulated clock is
   * the one you notice: the offset row is gone, the panel keeps reporting
   * `+3d`, and nothing short of a restart disagrees.
   *
   * Rebuilt rather than merged — a key the window *created* has to disappear,
   * which a merge cannot express.
   */
  private async rebuildCachedTables(): Promise<void> {
    try {
      this.store.rehydrateSystemConfigFrom(await this.systemConfig.getAll());
      this.store.rehydrateNotificationPreferencesFrom(
        await this.notificationPreferences.getAll(),
      );
    } catch (error) {
      // The database is already correct at this point, so this is a stale
      // cache rather than a failed rollback. Say so and let it stand; a
      // restart clears it.
      this.logger.warn(
        'Rollback applied, but the in-process config cache could not be ' +
          `rebuilt: ${(error as Error).message}. Restart the API to clear it.`,
      );
    }
  }

  /**
   * Puts the simulated clock back to where the window opened, from the offset
   * the restore point recorded rather than from the journal.
   *
   * The journal cannot be relied on for this one. `AppStore.setSystemConfig`
   * persists through a fire-and-forget delegate, so the row behind a clock
   * move lands some moments after the move itself — and a rollback that
   * arrives in between drops the journal triggers before the write appears,
   * which means it is never recorded and never reverted. The operator then
   * sees a rollback report success while every date on screen stays three days
   * out.
   *
   * The restore point knows what the clock read when it opened. Using that is
   * both simpler and not a race. Written only when it actually differs, so a
   * journal that did capture the move is left exactly as it restored it.
   */
  private restoreClock(point: RestorePoint, actor: string): void {
    if (this.clock.offsetMs === point.clockOffsetMs) {
      return;
    }
    this.logger.warn(
      `Clock offset was ${this.clock.offsetMs}ms after the rollback but the ` +
        `restore point opened at ${point.clockOffsetMs}ms; setting it back.`,
    );
    this.clock.setOffsetMs(point.clockOffsetMs, `${actor} (rollback)`);
  }

  private async require(id: string): Promise<RestorePoint> {
    let point: RestorePoint | undefined;
    try {
      point = await getRestorePoint(this.pg, id);
    } catch (error) {
      this.translate(error);
    }
    if (!point) {
      throw new NotFoundException('Restore point not found');
    }
    return point;
  }
}
