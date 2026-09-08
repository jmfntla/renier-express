import { Injectable, Logger } from '@nestjs/common';
import { readFileSync, existsSync } from 'fs';
import { join } from 'path';
import { AiTrainingDataRepository } from '../../repositories/ai-training-data.repository';
import { CreateAiTrainingDataInput } from '../../repositories/ai-training-data.repository';
import { AppStore } from '../../store/app.store';

/**
 * The compact on-disk dataset (`data/deliveries_geo.json`): a column-oriented
 * delivery table plus a full day-by-day calendar. Storing it this way keeps the
 * repo copy at ~0.5 MB instead of the ~1.4 MB the expanded row form takes.
 */
interface GeoDataset {
  meta?: { source?: string; seed?: number; version?: number };
  /** [date, bookings, ...operational columns we don't train on]. */
  days: [string, number, ...number[]][];
  cols: string[];
  rows: (string | number)[][];
}

/** The older expanded seed format, still accepted if one is dropped in. */
interface LegacySeedFile {
  version: string;
  rows: Partial<CreateAiTrainingDataInput>[];
}

const SEED_MARKER_KEY = 'ai_dataset_seeded';
const CHUNK_SIZE = 500;

/** Filenames tried in order; the first that exists wins. */
const SEED_FILES = ['deliveries_geo.json', 'ai-training-seed.json'] as const;

/**
 * Loads the bundled historical dataset into the AI training store on boot so
 * Prophet/XGBoost have data to train on without a manual import. Run by
 * AiBootstrapService, which sequences it against model restore and training.
 *
 * Idempotency: seeds only when the training store is empty. This is the safe
 * guard for BOTH persistence modes — in-memory resets each boot (so re-seeding
 * is correct), while Postgres keeps the rows (so count() > 0 skips forever and
 * never accumulates duplicates).
 */
@Injectable()
export class AiTrainingSeederService {
  private readonly logger = new Logger(AiTrainingSeederService.name);

  constructor(
    private readonly trainingData: AiTrainingDataRepository,
    private readonly store: AppStore,
  ) {}

  /** @returns the number of rows in the training store after seeding. */
  async seed(): Promise<number> {
    try {
      const existing = await this.trainingData.count();
      if (existing > 0) {
        this.logger.log(
          `Training store already has ${existing} rows — skipping dataset seed.`,
        );
        return existing;
      }

      const seed = this.loadSeed();
      if (!seed) {
        return 0;
      }

      let imported = 0;
      for (let i = 0; i < seed.rows.length; i += CHUNK_SIZE) {
        const chunk = seed.rows.slice(i, i + CHUNK_SIZE);
        await this.trainingData.createMany(chunk);
        imported += chunk.length;
      }

      this.store.setSystemConfig(SEED_MARKER_KEY, seed.version);
      this.logger.log(
        `Seeded ${imported} AI training rows from dataset "${seed.version}".`,
      );
      return imported;
    } catch (error) {
      // Never block application startup on seeding.
      const message = (error as Error).message;
      if (
        /uuid|foreign key|violates|ai_training_data_order_id/i.test(message)
      ) {
        this.logger.warn(
          'AI dataset seeding skipped: the ai_training_data.order_id column ' +
            'still rejects analytical rows. Apply ' +
            'the ai_training_data migration ' +
            'to your database, then restart to seed the dataset.',
        );
      } else {
        this.logger.warn(`AI dataset seeding skipped: ${message}`);
      }
      return 0;
    }
  }

  private loadSeed(): {
    version: string;
    rows: CreateAiTrainingDataInput[];
  } | null {
    // Resolved from cwd (backend/) to match how runPython locates scripts.
    for (const name of SEED_FILES) {
      const path = join(process.cwd(), 'data', name);
      if (!existsSync(path)) {
        continue;
      }
      const parsed = JSON.parse(readFileSync(path, 'utf-8')) as
        | GeoDataset
        | LegacySeedFile;
      const seed = Array.isArray((parsed as GeoDataset).days)
        ? this.expandGeoDataset(parsed as GeoDataset)
        : this.expandLegacySeed(parsed as LegacySeedFile);
      if (!seed.rows.length) {
        this.logger.warn(`AI training seed file ${name} has no rows.`);
        return null;
      }
      return seed;
    }
    this.logger.warn(
      `No AI training seed file found in ${join(process.cwd(), 'data')} (looked for ${SEED_FILES.join(', ')}).`,
    );
    return null;
  }

  /**
   * Expands the column-oriented dataset into training rows.
   *
   * Two things matter here beyond the mechanical unpacking:
   *
   *  - `areaCluster` is rebuilt as the order in which a delivery territory
   *    first appears on its day, which is the analogue of the DBSCAN cluster
   *    label a live batch carries (both are small per-dispatch ordinals, not
   *    stable territory ids).
   *  - Days with **no** deliveries still get a row. 66 of the 365 days in the
   *    dataset are closures — 52 of them Sundays — and dropping them left
   *    Prophet with a gap rather than a zero, so it never learned that the
   *    business does not deliver on Sundays.
   */
  private expandGeoDataset(dataset: GeoDataset): {
    version: string;
    rows: CreateAiTrainingDataInput[];
  } {
    const col = (name: string) => dataset.cols.indexOf(name);
    const idx = {
      day: col('dayIdx'),
      territory: col('terrIdx'),
      stopSeq: col('stopSeq'),
      batchSize: col('batchSize'),
      hour: col('hour'),
      duration: col('durationMin'),
      distance: col('distanceKm'),
      orderId: col('orderId'),
    };

    const rows: CreateAiTrainingDataInput[] = [];
    // dayIdx -> (territory -> cluster ordinal), assigned on first sighting.
    const clustersByDay = new Map<number, Map<number, number>>();
    const daysWithDeliveries = new Set<number>();

    dataset.rows.forEach((raw, position) => {
      const dayIdx = raw[idx.day] as number;
      const day = dataset.days[dayIdx];
      if (!day) {
        return;
      }
      daysWithDeliveries.add(dayIdx);

      let clusters = clustersByDay.get(dayIdx);
      if (!clusters) {
        clusters = new Map<number, number>();
        clustersByDay.set(dayIdx, clusters);
      }
      const territory = raw[idx.territory] as number;
      if (!clusters.has(territory)) {
        clusters.set(territory, clusters.size);
      }

      const [date, bookings] = day;
      rows.push({
        orderId: (raw[idx.orderId] as string) || `seed-${position}`,
        bookingDate: date,
        bookingCountForDate: bookings,
        distanceKm: raw[idx.distance] as number,
        dayOfWeek: dayOfWeekFromDate(date),
        hourOfDay: raw[idx.hour] as number,
        areaCluster: clusters.get(territory),
        batchSize: raw[idx.batchSize] as number,
        stopSequencePosition: raw[idx.stopSeq] as number,
        actualDeliveryDurationMinutes: raw[idx.duration] as number,
      });
    });

    // Calendar-only rows for the closure days. No duration, so the XGBoost
    // trainer (which requires a positive target) ignores them entirely.
    dataset.days.forEach(([date, bookings], dayIdx) => {
      if (daysWithDeliveries.has(dayIdx)) {
        return;
      }
      rows.push({
        orderId: `seed-calendar-${date}`,
        bookingDate: date,
        bookingCountForDate: bookings,
        dayOfWeek: dayOfWeekFromDate(date),
      });
    });

    const meta = dataset.meta ?? {};
    return {
      version: `geo-v${meta.version ?? 1}-seed${meta.seed ?? 0}-${dataset.rows.length}`,
      rows,
    };
  }

  private expandLegacySeed(seed: LegacySeedFile): {
    version: string;
    rows: CreateAiTrainingDataInput[];
  } {
    const rows = (seed.rows ?? []).map((row, index) => ({
      orderId: row.orderId ?? `seed-${index}`,
      bookingDate: row.bookingDate ?? '',
      bookingCountForDate: row.bookingCountForDate ?? 1,
      distanceKm: row.distanceKm,
      dayOfWeek: row.dayOfWeek,
      hourOfDay: row.hourOfDay,
      areaCluster: row.areaCluster,
      batchSize: row.batchSize,
      stopSequencePosition: row.stopSequencePosition,
      actualDeliveryDurationMinutes: row.actualDeliveryDurationMinutes,
    }));
    return { version: seed.version ?? 'legacy', rows };
  }
}

/** Sunday = 0, matching `philippineDayOfWeek` used for live feature rows. */
function dayOfWeekFromDate(date: string): number {
  return new Date(`${date}T00:00:00Z`).getUTCDay();
}
