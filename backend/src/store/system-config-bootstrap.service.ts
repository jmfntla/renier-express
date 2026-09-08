import { Injectable, Logger, OnApplicationBootstrap } from '@nestjs/common';
import { AppStore } from './app.store';
import { SystemConfigRepository } from '../repositories/system-config.repository';

/**
 * Makes the system_config store durable in postgres mode:
 *  - on boot, hydrates AppStore with the persisted config (DB overrides the
 *    seeded defaults), so trained-model state (enabled flags, metrics, the
 *    forecast) and business settings survive restarts;
 *  - attaches a write-through delegate so every subsequent setSystemConfig is
 *    persisted.
 *
 * In memory mode the repository is a no-op, so behaviour is unchanged.
 */
@Injectable()
export class SystemConfigBootstrapService implements OnApplicationBootstrap {
  private readonly logger = new Logger(SystemConfigBootstrapService.name);

  constructor(
    private readonly store: AppStore,
    private readonly config: SystemConfigRepository,
  ) {
    // Arms the gate other bootstrap services await. Constructors run before
    // every lifecycle hook, so this is set well before anyone can check it.
    this.store.beginConfigHydration();
  }

  async onApplicationBootstrap(): Promise<void> {
    try {
      const persisted = await this.config.getAll();
      const count = Object.keys(persisted).length;
      this.store.hydrateSystemConfig(persisted);
      if (count > 0) {
        this.logger.log(`Hydrated ${count} system config keys from the database.`);
      }
    } catch (error) {
      this.logger.warn(
        `System config hydration skipped: ${(error as Error).message}`,
      );
    }

    this.store.setConfigPersistenceDelegate((key, value) => {
      void this.config.set(key, value).catch((error) => {
        this.logger.warn(
          `Persisting system config "${key}" failed: ${(error as Error).message}`,
        );
      });
    });

    this.store.completeConfigHydration();
  }
}
