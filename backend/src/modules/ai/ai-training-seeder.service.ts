import { Injectable, Logger, OnApplicationBootstrap } from '@nestjs/common';
import { readFileSync, existsSync } from 'fs';
import { join } from 'path';
import { AiTrainingDataRepository } from '../../repositories/ai-training-data.repository';
import { CreateAiTrainingDataInput } from '../../repositories/ai-training-data.repository';
import { AppStore } from '../../store/app.store';

interface SeedRow {
  orderId?: string;
  bookingDate: string;
  bookingCountForDate?: number;
  distanceKm?: number;
  dayOfWeek?: number;
  hourOfDay?: number;
  areaCluster?: number;
  batchSize?: number;
  stopSequencePosition?: number;
  actualDeliveryDurationMinutes?: number;
}

interface SeedFile {
  version: string;
  rows: SeedRow[];
}

const SEED_MARKER_KEY = 'ai_dataset_seeded';
const CHUNK_SIZE = 500;

/**
 * Loads the bundled historical dataset into the AI training store on boot so
 * Prophet/XGBoost have data to train on without a manual import.
 *
 * Idempotency: seeds only when the training store is empty. This is the safe
 * guard for BOTH persistence modes — in-memory resets each boot (so re-seeding
 * is correct), while Postgres keeps the rows (so count() > 0 skips forever and
 * never accumulates duplicates). setSystemConfig is in-memory only, so the
 * marker is written for observability, not as the primary guard.
 */
@Injectable()
export class AiTrainingSeederService implements OnApplicationBootstrap {
  private readonly logger = new Logger(AiTrainingSeederService.name);

  constructor(
    private readonly trainingData: AiTrainingDataRepository,
    private readonly store: AppStore,
  ) {}

  async onApplicationBootstrap(): Promise<void> {
    try {
      const existing = await this.trainingData.count();
      if (existing > 0) {
        this.logger.log(
          `Training store already has ${existing} rows — skipping dataset seed.`,
        );
        return;
      }

      const seed = this.loadSeedFile();
      if (!seed) {
        return;
      }

      let imported = 0;
      for (let i = 0; i < seed.rows.length; i += CHUNK_SIZE) {
        const chunk = seed.rows.slice(i, i + CHUNK_SIZE);
        await this.trainingData.createMany(
          chunk.map((row, idx) => this.toInput(row, i + idx)),
        );
        imported += chunk.length;
      }

      this.store.setSystemConfig(SEED_MARKER_KEY, seed.version);
      this.logger.log(
        `Seeded ${imported} AI training rows from dataset "${seed.version}".`,
      );
    } catch (error) {
      // Never block application startup on seeding.
      const message = (error as Error).message;
      if (/uuid|foreign key|violates|ai_training_data_order_id/i.test(message)) {
        this.logger.warn(
          'AI dataset seeding skipped: the ai_training_data.order_id column ' +
            'still rejects analytical rows. Apply ' +
            'backend/supabase/patches/2026-07-29-ai-training-analytical-order-id.sql ' +
            'to your database, then restart to seed the dataset.',
        );
      } else {
        this.logger.warn(`AI dataset seeding skipped: ${message}`);
      }
    }
  }

  private loadSeedFile(): SeedFile | null {
    // Resolved from cwd (backend/) to match how runPython locates scripts.
    const path = join(process.cwd(), 'data', 'ai-training-seed.json');
    if (!existsSync(path)) {
      this.logger.warn(`AI training seed file not found at ${path}.`);
      return null;
    }
    const parsed = JSON.parse(readFileSync(path, 'utf-8')) as SeedFile;
    if (!Array.isArray(parsed.rows) || parsed.rows.length === 0) {
      this.logger.warn('AI training seed file has no rows.');
      return null;
    }
    return parsed;
  }

  private toInput(row: SeedRow, index: number): CreateAiTrainingDataInput {
    return {
      orderId: row.orderId ?? `seed-${index}`,
      bookingDate: row.bookingDate,
      bookingCountForDate: row.bookingCountForDate ?? 1,
      distanceKm: row.distanceKm,
      dayOfWeek: row.dayOfWeek,
      hourOfDay: row.hourOfDay,
      areaCluster: row.areaCluster,
      batchSize: row.batchSize,
      stopSequencePosition: row.stopSequencePosition,
      actualDeliveryDurationMinutes: row.actualDeliveryDurationMinutes,
    };
  }
}
