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

/**
 * Namespace stamped on the `orderId` of every bundled row — `seed-ORD-000216`
 * for a delivery, `seed-calendar-<date>` for a closure day. It is what lets a
 * re-seed find and replace its own previous output.
 *
 * The three populations in this table stay cleanly separable by label:
 * bundled rows are `seed-…`, live rows written by a POD carry the order's
 * UUID, and rows pushed through `POST /admin/ai/training-data/import` default
 * to `imported-…`. Only the first is ever deleted here.
 */
const SEED_ORDER_ID_PREFIX = 'seed-';

/** Filenames tried in order; the first that exists wins. */
const SEED_FILES = ['deliveries_geo.json', 'ai-training-seed.json'] as const;

/**
 * Loads the bundled historical dataset into the AI training store on boot so
 * Prophet/XGBoost have data to train on without a manual import. Run by
 * AiBootstrapService, which sequences it against model restore and training.
 *
 * Idempotency is keyed on the dataset, not on the store being empty. The
 * marker `ai_dataset_seeded` records which dataset version last landed, so the
 * bundled rows go in once per version and live rows are irrelevant to the
 * decision.
 *
 * This used to gate on `count() > 0`, which quietly broke every long-lived
 * deployment: in Postgres the rows persist, so as soon as one real booking had
 * written a training row the seeder skipped on every later boot — permanently,
 * since the count only grows. Production-like environments therefore trained
 * on a few dozen live rows, or on nothing at all, and served the flat
 * rule-based fallback for both forecasting and ETA.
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
      const seed = this.loadSeed();
      if (!seed) {
        return this.trainingData.count();
      }

      const marker = this.store.getSystemConfig<string>(SEED_MARKER_KEY, '');
      if (marker === seed.version) {
        const total = await this.trainingData.count();
        this.logger.log(
          `AI dataset "${seed.version}" already seeded — ${total} training rows on record.`,
        );
        return total;
      }

      // Reached when the marker is missing (never seeded, or the write-through
      // to system_config failed on a previous boot) or when it names a
      // different dataset version. The deliberate choice for the
      // marker-missing-but-rows-present case is to RE-SEED rather than skip:
      // skipping is what the old guard did, and it is the reason a deployment
      // could never recover. Duplicates are avoided by clearing this seeder's
      // own previous output first — delete-then-insert converges on exactly
      // one copy however often it runs.
      //
      // Only `seed-…` rows go. Live POD rows (order UUID) and operator
      // imports (`imported-…`) never match the prefix, so seeding the bundled
      // dataset alongside real history is non-destructive.
      //
      // One gap is knowingly left open: rows seeded before the `seed-`
      // namespace existed are labelled `ORD-…`, which this delete does not
      // match. It only bites an environment that seeded successfully AND then
      // lost its marker, and the alternative — deleting every `ORD-…` row —
      // would silently eat an operator's imported history, which is the worse
      // failure. This is also why the dataset version string must not change
      // for a pure relabelling: an unchanged version keeps those environments
      // on the fast path above, where nothing is deleted or re-inserted.
      const removed =
        await this.trainingData.deleteByOrderIdPrefix(SEED_ORDER_ID_PREFIX);
      if (removed > 0) {
        this.logger.log(
          `Removed ${removed} rows from a previous dataset seed before re-seeding.`,
        );
      }

      let imported = 0;
      for (let i = 0; i < seed.rows.length; i += CHUNK_SIZE) {
        const chunk = seed.rows.slice(i, i + CHUNK_SIZE);
        await this.trainingData.createMany(chunk);
        imported += chunk.length;
      }

      this.store.setSystemConfig(SEED_MARKER_KEY, seed.version);
      const total = await this.trainingData.count();
      this.logger.log(
        `Seeded ${imported} AI training rows from dataset "${seed.version}" ` +
          `(${total} rows in the training store, live rows included).`,
      );
      return total;
    } catch (error) {
      // Never block application startup on seeding.
      const message = (error as Error).message;
      if (
        /uuid|foreign key|violates|ai_training_data_order_id/i.test(message)
      ) {
        this.logger.warn(
          'AI dataset seeding skipped: the ai_training_data.order_id column ' +
            'still rejects analytical rows. Run `npm run db:migrate` to apply ' +
            '0008_ai_training_data_analytical_order_id.sql, then restart to ' +
            'seed the dataset.',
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
        orderId: `${SEED_ORDER_ID_PREFIX}${(raw[idx.orderId] as string) || position}`,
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
        orderId: `${SEED_ORDER_ID_PREFIX}calendar-${date}`,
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
      orderId: `${SEED_ORDER_ID_PREFIX}${row.orderId ?? index}`,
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
