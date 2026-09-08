import { Injectable, Logger, OnApplicationBootstrap } from '@nestjs/common';
import { AppStore } from '../../store/app.store';
import { AiService } from './ai.service';
import { AiTrainingSeederService } from './ai-training-seeder.service';
import { MODEL_FILES, ModelStorageService } from './model-storage.service';

/**
 * Brings the ML stack up ready-to-serve on every boot, in one ordered pass:
 *
 *  1. restore any model artifact mirrored to object storage on a previous run;
 *  2. seed the bundled historical dataset if the training store is empty;
 *  3. train whatever is still missing, from that data.
 *
 * Step 3 is what makes a deployment self-sufficient. Model artifacts live on
 * the container's ephemeral disk, so a redeploy without object storage
 * configured used to come back with no model at all and every prediction
 * silently falling back to the static rule. Training from the committed
 * dataset costs a few seconds of background work and needs no infrastructure,
 * so a fresh environment is never in a "collecting data" state — object
 * storage is now an optimisation (skip the retrain, keep the accuracy learned
 * from live deliveries) rather than the only thing standing between a deploy
 * and a working model.
 *
 * The work runs detached: Prophet takes long enough that blocking boot would
 * risk a platform health-check timeout. Until it lands, predictions fall back
 * as they always have.
 */
@Injectable()
export class AiBootstrapService implements OnApplicationBootstrap {
  private readonly logger = new Logger(AiBootstrapService.name);

  constructor(
    private readonly store: AppStore,
    private readonly aiService: AiService,
    private readonly seeder: AiTrainingSeederService,
    private readonly modelStorage: ModelStorageService,
  ) {}

  onApplicationBootstrap(): void {
    if (!this.shouldRun()) {
      return;
    }
    void this.run();
  }

  /**
   * Skipped under jest: the e2e suites boot the whole AppModule, and neither
   * seeding thousands of rows nor shelling out to Python belongs in a test
   * run. `AI_BOOTSTRAP=off` opts a deployment out too.
   */
  private shouldRun(): boolean {
    if (process.env.AI_BOOTSTRAP?.toLowerCase() === 'off') {
      this.logger.log('AI bootstrap disabled by AI_BOOTSTRAP=off.');
      return false;
    }
    return process.env.NODE_ENV !== 'test';
  }

  private async run(): Promise<void> {
    try {
      // Training records its metrics and enabled flags through setSystemConfig;
      // running before hydration would both read stale defaults and drop those
      // writes on the floor, because the persistence delegate is attached at
      // the end of the same boot phase.
      await this.store.whenConfigReady();

      await this.modelStorage.restoreAll();
      await this.seeder.seed();

      const missing = MODEL_FILES.filter(
        (file) => !this.modelStorage.hasLocalModel(file),
      );
      if (!missing.length) {
        this.logger.log('Both models are present — no bootstrap training.');
        return;
      }

      this.logger.log(
        `Bootstrap training: ${missing.join(', ')} missing, training from the seeded dataset.`,
      );
      const target = missing.includes('prophet_model.pkl')
        ? missing.includes('xgboost_model.pkl')
          ? 'all'
          : 'prophet'
        : 'xgboost';
      const result = await this.aiService.retrain(target);
      this.logger.log(`Bootstrap training finished: ${JSON.stringify(result)}`);
    } catch (error) {
      // A cold model is a degraded service, not a broken one: predictions fall
      // back to the static rule until the next retrain.
      this.logger.warn(`AI bootstrap failed: ${(error as Error).message}`);
    }
  }
}
