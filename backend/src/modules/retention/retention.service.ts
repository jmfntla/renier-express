import {
  ConflictException,
  Injectable,
  InternalServerErrorException,
  Logger,
  OnModuleDestroy,
  OnModuleInit,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { ClockService } from '../../common/clock/clock.service';
import { resolvePersistenceMode } from '../../common/utils/persistence-mode';
import { PgService } from '../../postgres/pg.service';
import { AppStore } from '../../store/app.store';
import { SystemConfigRepository } from '../../repositories/system-config.repository';
import { NotificationRepository } from '../../repositories/notification.repository';
import { AuthCodeRepository } from '../../repositories/auth-code.repository';
import { DeviceTokenRepository } from '../../repositories/device-token.repository';
import { ProofOfDeliveryRepository } from '../../repositories/proof-of-delivery.repository';
import { ProofOfPickupRepository } from '../../repositories/proof-of-pickup.repository';
import { OrderRepository } from '../../repositories/order.repository';
import { StopRepository } from '../../repositories/stop.repository';
import { OrderStatusHistoryRepository } from '../../repositories/order-status-history.repository';
import { UnitOfWork } from '../../repositories/unit-of-work';
import { EncryptedArchiveRepository } from '../../repositories/encrypted-archive.repository';
import {
  ArchiveCipher,
  ArchiveSubjectType,
} from '../../common/crypto/archive-cipher';
import {
  EvidenceArchivePayload,
  OrderArchivePayload,
} from '../../common/crypto/archive-payload';
import { Order, ProofOfDelivery, ProofOfPickup } from '../../store/types';
import {
  InvalidRetentionPathError,
  isValidRetentionPath,
  UploadService,
} from '../upload/upload.service';
import {
  RETENTION_BOUNDS,
  RETENTION_SETTINGS,
  UpdateRetentionDto,
} from './retention.dto';

const CLASS_NAMES = [
  'notifications',
  'authCodes',
  'deviceTokens',
  'evidence',
  'orders',
] as const;

export interface RetentionRun {
  startedAt: string;
  finishedAt: string;
  enabled: boolean;
  skippedReason?: string;
  classes: {
    notifications: { deleted: number; failed?: string; skippedReason?: string };
    authCodes: { deleted: number; failed?: string; skippedReason?: string };
    deviceTokens: { deleted: number; failed?: string; skippedReason?: string };
    evidence: {
      objectsDeleted: number;
      rowsCleared: number;
      skippedInvalidPath: number;
      skippedReason?: string;
      failed?: string;
    };
    orders: {
      anonymized: number;
      photosDeleted: number;
      skippedInvalidPath: number;
      failed: number;
      photoFailure?: string;
      skippedReason?: string;
    };
  };
}

@Injectable()
export class RetentionService implements OnModuleInit, OnModuleDestroy {
  private readonly logger = new Logger(RetentionService.name);
  private timer?: NodeJS.Timeout;
  private running = false;
  constructor(
    private readonly store: AppStore,
    private readonly clock: ClockService,
    private readonly config: ConfigService,
    private readonly pg: PgService,
    private readonly uow: UnitOfWork,
    private readonly notifications: NotificationRepository,
    private readonly authCodes: AuthCodeRepository,
    private readonly deviceTokens: DeviceTokenRepository,
    private readonly pod: ProofOfDeliveryRepository,
    private readonly pickup: ProofOfPickupRepository,
    private readonly orders: OrderRepository,
    private readonly stops: StopRepository,
    private readonly history: OrderStatusHistoryRepository,
    private readonly upload: UploadService,
    private readonly systemConfig: SystemConfigRepository,
    private readonly cipher: ArchiveCipher,
    private readonly archives: EncryptedArchiveRepository,
  ) {}

  onModuleInit() {
    if (process.env.JEST_WORKER_ID !== undefined) return;
    this.timer = setInterval(
      () => {
        if (!this.running)
          void this.run().catch((error) =>
            this.logger.warn(`Retention failed: ${error}`),
          );
      },
      6 * 60 * 60 * 1000,
    );
    this.timer.unref();
  }
  onModuleDestroy() {
    if (this.timer) clearInterval(this.timer);
  }

  private isPostgres() {
    return resolvePersistenceMode(this.config) === 'postgres';
  }
  private async readConfig(): Promise<Record<string, unknown>> {
    const keys = ['retention_enabled', ...Object.keys(RETENTION_SETTINGS)];
    if (this.isPostgres()) return this.systemConfig.getMany(keys);
    return Object.fromEntries(
      keys.map((key) => [
        key,
        this.store.getSystemConfig<unknown>(key, undefined),
      ]),
    );
  }
  private async enabled(): Promise<boolean> {
    return (await this.readConfig()).retention_enabled === true;
  }
  async getSettings() {
    const values = await this.readConfig();
    const metadataKeys = ['retention_last_run', 'retention_last_check'];
    const metadata = this.isPostgres()
      ? await this.systemConfig.getMany(metadataKeys)
      : Object.fromEntries(
          metadataKeys.map((key) => [
            key,
            this.store.getSystemConfig<unknown>(key, null),
          ]),
        );
    const settings = { ...RETENTION_SETTINGS };
    for (const key of Object.keys(settings) as (keyof typeof settings)[]) {
      const bounds = RETENTION_BOUNDS[key];
      const value = values[key] === undefined ? bounds.default : values[key];
      if (
        typeof value === 'number' &&
        Number.isInteger(value) &&
        value >= bounds.min &&
        value <= bounds.max
      )
        settings[key] = value;
      else {
        this.logger.warn(
          `Invalid retention setting ${key}; using default ${bounds.default}`,
        );
        settings[key] = bounds.default;
      }
    }
    return {
      enabled: values.retention_enabled === true,
      settings,
      lastCheck: (metadata.retention_last_check ?? null) as {
        at: string;
        skippedReason: string;
      } | null,
      lastRun: (metadata.retention_last_run ?? null) as RetentionRun | null,
    };
  }
  private async persist(values: Record<string, unknown>): Promise<void> {
    if (this.isPostgres()) {
      await this.uow.run(async () => {
        for (const [key, value] of Object.entries(values))
          await this.systemConfig.set(key, value);
      });
      // Avoid the fire-and-forget write-through delegate: these writes committed.
      this.store.hydrateSystemConfig(values);
    } else {
      for (const [key, value] of Object.entries(values))
        this.store.setSystemConfig(key, value);
    }
  }
  async update(dto: UpdateRetentionDto) {
    const values: Record<string, unknown> = {};
    if (dto.enabled !== undefined) values.retention_enabled = dto.enabled;
    for (const key of Object.keys(
      RETENTION_SETTINGS,
    ) as (keyof typeof RETENTION_SETTINGS)[]) {
      if (dto[key] !== undefined) values[key] = dto[key];
    }
    try {
      await this.persist(values);
    } catch (error) {
      this.logger.warn(`Retention settings save failed: ${error}`);
      throw new InternalServerErrorException(
        'Could not save the retention settings.',
      );
    }
    return this.getSettings();
  }
  private async cutoffs() {
    const { settings: s } = await this.getSettings();
    const now = this.clock.realNow();
    const ago = (value: number, hours = false) =>
      new Date(
        now.getTime() - value * (hours ? 3600000 : 86400000),
      ).toISOString();
    return {
      now: now.toISOString(),
      notifications: ago(s.retention_notifications_delete_after_days),
      authCodes: ago(s.retention_auth_codes_delete_after_hours, true),
      deviceTokens: ago(s.retention_device_tokens_delete_after_days),
      evidence: ago(s.retention_evidence_delete_after_days),
      orders: ago(s.retention_orders_anonymize_after_days),
    };
  }
  async preview() {
    const c = await this.cutoffs();
    return {
      notifications: await this.notifications.countExpired(c.notifications),
      authCodes: await this.authCodes.countExpired(c.authCodes),
      deviceTokens: await this.deviceTokens.countExpired(c.deviceTokens),
      evidence:
        (await this.pod.countEvidence(c.evidence)) +
        (await this.pickup.countEvidence(c.evidence)),
      orders: await this.orders.countRetainable(c.orders),
    };
  }
  private async restorePointOpen(): Promise<boolean> {
    if (!this.isPostgres()) return false;
    const exists = await this.pg.query<{ present: boolean }>(
      "SELECT to_regprocedure('renier_sim_open_point_id()') IS NOT NULL AS present",
    );
    if (!exists.rows[0].present) return false;
    const { rows } = await this.pg.query<{ id: string | null }>(
      'SELECT renier_sim_open_point_id() AS id',
    );
    return rows[0].id !== null;
  }
  private async canContinue(record: RetentionRun): Promise<boolean> {
    if (record.skippedReason) return false;
    try {
      if (!(await this.enabled())) {
        record.skippedReason = 'disabled';
        return false;
      }
    } catch (error) {
      record.skippedReason = 'config_read_failed';
      throw error;
    }
    try {
      if (await this.restorePointOpen()) {
        record.skippedReason = 'restore_point_open';
        this.logger.log('Retention paused: restore_point_open');
        return false;
      }
    } catch (error) {
      record.skippedReason = 'restore_point_check_failed';
      this.logger.warn(
        `Retention paused: restore point check failed: ${error}`,
      );
      return false;
    }
    return true;
  }
  private markRemaining(record: RetentionRun, start: number) {
    if (record.skippedReason)
      for (const name of CLASS_NAMES.slice(start))
        record.classes[name].skippedReason = record.skippedReason;
  }
  async runNow() {
    if (!(await this.enabled()))
      throw new ConflictException('Data retention is switched off.');
    return this.run();
  }
  async run(): Promise<RetentionRun> {
    if (this.running)
      throw new ConflictException('Data retention is already running.');
    this.running = true;
    const record: RetentionRun = {
      startedAt: this.clock.realNow().toISOString(),
      finishedAt: '',
      enabled: false,
      classes: {
        notifications: { deleted: 0 },
        authCodes: { deleted: 0 },
        deviceTokens: { deleted: 0 },
        evidence: { objectsDeleted: 0, rowsCleared: 0, skippedInvalidPath: 0 },
        orders: {
          anonymized: 0,
          photosDeleted: 0,
          skippedInvalidPath: 0,
          failed: 0,
        },
      },
    };
    try {
      try {
        record.enabled = await this.enabled();
      } catch (error) {
        record.skippedReason = 'config_read_failed';
        this.markRemaining(record, 0);
        throw error;
      }
      if (!record.enabled) {
        record.skippedReason = 'disabled';
        this.markRemaining(record, 0);
        return record;
      }
      if (!(await this.canContinue(record))) {
        this.markRemaining(record, 0);
        return record;
      }
      for (let index = 0; index < CLASS_NAMES.length; index++) {
        const name = CLASS_NAMES[index];
        if (!(await this.canContinue(record))) {
          this.markRemaining(record, index);
          break;
        }
        try {
          let c: Awaited<ReturnType<RetentionService['cutoffs']>>;
          try {
            c = await this.cutoffs();
          } catch (error) {
            record.skippedReason = 'config_read_failed';
            throw error;
          }
          if (name === 'evidence') await this.sweepEvidence(c.evidence, record);
          else if (name === 'orders')
            await this.sweepOrders(c.orders, c.now, record);
          else {
            const repo = this[name];
            while (await this.canContinue(record)) {
              const count = await this.uow.run(() =>
                repo.pruneExpired(c[name], 500),
              );
              record.classes[name].deleted += count;
              if (count < 500) break;
            }
          }
        } catch (error) {
          if (record.skippedReason === 'config_read_failed') {
            this.markRemaining(record, index);
            throw error;
          }
          if (name === 'orders') record.classes.orders.failed++;
          else record.classes[name].failed = 'Processing failed';
          this.logger.warn(`Retention ${name} failed: ${error}`);
        }
        if (record.skippedReason) {
          this.markRemaining(record, index);
          break;
        }
      }
      return record;
    } finally {
      record.finishedAt = this.clock.realNow().toISOString();
      try {
        if (record.enabled && record.skippedReason !== 'config_read_failed')
          await this.persist({ retention_last_run: record });
        else
          await this.persist({
            retention_last_check: {
              at: record.finishedAt,
              skippedReason: record.skippedReason ?? 'disabled',
            },
          });
      } catch (error) {
        this.logger.warn(`Could not persist retention run/check: ${error}`);
      } finally {
        this.running = false;
      }
    }
  }
  /**
   * Personal text is only ever overwritten after it has been sealed in the
   * archive, so without a key the classes that overwrite text do not run.
   */
  private archiveKeyMissing(
    result: { skippedReason?: string },
    name: 'evidence' | 'orders',
  ): boolean {
    if (this.cipher.isConfigured()) return false;
    result.skippedReason = 'archive_key_missing';
    this.logger.warn(`Retention ${name} paused: archive_key_missing`);
    return true;
  }
  private async seal(
    subjectType: ArchiveSubjectType,
    subjectId: string,
    orderId: string,
    payload: OrderArchivePayload | EvidenceArchivePayload,
  ): Promise<void> {
    const sealed = this.cipher.seal(
      subjectType,
      subjectId,
      payload,
      orderId,
    );
    await this.archives.insertIfAbsent({
      subjectType,
      subjectId,
      orderId,
      ...sealed,
    });
  }
  /** Seals a proof's remarks and coordinates before clearEvidence blanks them. */
  private async archiveEvidence(
    kind: 'pod' | 'pickup',
    row: ProofOfDelivery | ProofOfPickup,
  ): Promise<void> {
    const payload: EvidenceArchivePayload = {
      remarks: row.remarks ?? null,
      latitude: row.latitude ?? null,
      longitude: row.longitude ?? null,
    };
    if (
      payload.remarks === null &&
      payload.latitude === null &&
      payload.longitude === null
    )
      return;
    await this.seal(
      kind === 'pod' ? 'proof_of_delivery' : 'proof_of_pickup',
      row.id,
      row.orderId,
      payload,
    );
  }
  /**
   * Seals everything anonymize() is about to overwrite. Runs in the same
   * transaction as the overwrite, on rows locked by retentionBatch and the
   * lock reads below, so an archive failure leaves every original in place.
   */
  private async archiveOrders(rows: Order[]): Promise<void> {
    const ids = rows.map((row) => row.id);
    const stops = await this.stops.lockForRetention(ids);
    const history = await this.history.lockRemarksForRetention(ids);
    const pods = await this.pod.lockRemarksForRetention(ids);
    const pickups = await this.pickup.lockRemarksForRetention(ids);
    const joinRemarks =
      (proofs: { orderId: string; remarks?: string }[]) =>
      (orderId: string): string | null => {
        const remarks = proofs
          .filter((proof) => proof.orderId === orderId && proof.remarks != null)
          .map((proof) => proof.remarks as string);
        return remarks.length ? remarks.join('\n') : null;
      };
    const podRemarks = joinRemarks(pods);
    const pickupRemarks = joinRemarks(pickups);
    for (const order of rows) {
      const payload: OrderArchivePayload = {
        order: {
          recipientName: order.recipientName,
          recipientContact: order.recipientContact,
          recipientId: order.recipientId ?? null,
          pickupAddress: order.pickupAddress,
          dropoffAddress: order.dropoffAddress,
          pickupLatitude: order.pickupLatitude,
          pickupLongitude: order.pickupLongitude,
          dropoffLatitude: order.dropoffLatitude,
          dropoffLongitude: order.dropoffLongitude,
          itemDescription: order.itemDescription,
          handlingNotes: order.handlingNotes ?? null,
          cancellationReason: order.cancellationReason ?? null,
        },
        stops: stops
          .filter((stop) => stop.orderId === order.id)
          .map((stop) => ({
            stopId: stop.id,
            stopType: stop.type,
            contactName: stop.contactName,
            contactNumber: stop.contactNumber,
            address: stop.address,
            riderRemarks: stop.riderRemarks ?? null,
            latitude: stop.latitude,
            longitude: stop.longitude,
          })),
        statusHistory: history
          .filter((entry) => entry.orderId === order.id)
          .map((entry) => ({
            id: entry.id,
            toStatus: entry.toStatus,
            createdAt: entry.createdAt,
            remarks: entry.remarks ?? null,
          })),
        proofOfDeliveryRemarks: podRemarks(order.id),
        proofOfPickupRemarks: pickupRemarks(order.id),
      };
      await this.seal('order', order.id, order.id, payload);
    }
  }
  private async sweepEvidence(cutoff: string, record: RetentionRun) {
    const result = record.classes.evidence;
    if (this.archiveKeyMissing(result, 'evidence')) return;
    if (!this.upload.isStorageConfigured()) {
      result.skippedReason = 'storage_not_configured';
      return;
    }
    for (const kind of ['pod', 'pickup'] as const) {
      let after = '';
      while (
        (await this.canContinue(record)) &&
        this.upload.isStorageConfigured()
      ) {
        const repo = this[kind];
        const rows = await repo.evidenceBatch(cutoff, after);
        const cleared: { id: string; photo?: string; signature?: string }[] =
          [];
        for (const row of rows) {
          const signaturePath =
            'signaturePath' in row && typeof row.signaturePath === 'string'
              ? row.signaturePath
              : '';
          const invalid = [row.photoPath, signaturePath].filter(
            (path) => path && !isValidRetentionPath(path),
          );
          if (invalid.length) {
            result.skippedInvalidPath += invalid.length;
            continue;
          }
          let photo: string | undefined, signature: string | undefined;
          if (
            row.photoPath &&
            (await this.deleteObject(
              kind === 'pod' ? 'pod-photos' : 'pickup-photos',
              row.photoPath,
              result,
            ))
          )
            photo = row.photoPath;
          if (
            signaturePath &&
            (await this.deleteObject('signatures', signaturePath, result))
          )
            signature = signaturePath;
          if (photo || signature)
            cleared.push({ id: row.id, photo, signature });
        }
        result.rowsCleared += await this.uow.run(async () => {
          let count = 0;
          for (const row of cleared) {
            // Re-read under lock what clearEvidence is about to overwrite and
            // seal it first, in the same transaction.
            const current = await repo.lockForRetention(row.id);
            if (!current) continue;
            const currentSignature =
              'signaturePath' in current ? current.signaturePath : undefined;
            const willClear =
              (row.photo !== undefined && current.photoPath === row.photo) ||
              (row.signature !== undefined &&
                currentSignature === row.signature);
            if (!willClear) continue;
            await this.archiveEvidence(kind, current);
            if (await repo.clearEvidence(row.id, row.photo, row.signature))
              count++;
          }
          return count;
        });
        if (rows.length < 50) break;
        after = rows[rows.length - 1].id;
      }
    }
  }
  private async deleteObject(
    bucket: 'pod-photos' | 'signatures' | 'pickup-photos' | 'item-photos',
    path: string,
    result: {
      failed?: string | number;
      photoFailure?: string;
      objectsDeleted?: number;
      skippedInvalidPath: number;
    },
  ): Promise<boolean> {
    try {
      await this.upload.deleteRetentionObject(bucket, path);
      if (result.objectsDeleted !== undefined) result.objectsDeleted++;
      return true;
    } catch (error) {
      if (error instanceof InvalidRetentionPathError)
        result.skippedInvalidPath++;
      else if (typeof result.failed === 'number')
        result.photoFailure = 'Object deletion failed';
      else result.failed = 'Object deletion failed';
      this.logger.warn(`Retention object deletion failed: ${error}`);
      return false;
    }
  }
  private async anonymize(rows: Order[], at: string): Promise<number> {
    if (!rows.length) return 0;
    const ids = rows.map((row) => row.id);
    await this.archiveOrders(rows);
    await this.stops.anonymizeForOrders(ids);
    await this.history.clearRemarksForOrders(ids);
    await this.pod.clearRemarksForOrders(ids);
    await this.pickup.clearRemarksForOrders(ids);
    return this.orders.anonymizeBatch(ids, at);
  }
  private async sweepOrders(cutoff: string, at: string, record: RetentionRun) {
    const result = record.classes.orders;
    if (this.archiveKeyMissing(result, 'orders')) return;
    const excluded = new Set<string>();
    try {
      while (await this.canContinue(record)) {
        let ids: string[] = [];
        try {
          result.anonymized += await this.uow.run(async () => {
            const rows = await this.orders.retentionBatch(cutoff, [
              ...excluded,
            ]);
            ids = rows.map((row) => row.id);
            return this.anonymize(rows, at);
          });
          if (!ids.length) break;
        } catch (error) {
          this.logger.warn(
            `Retention order batch failed; retrying individually: ${error}`,
          );
          if (!ids.length) {
            result.failed++;
            break;
          }
          for (const id of ids) {
            if (!(await this.canContinue(record))) break;
            try {
              result.anonymized += await this.uow.run(async () => {
                const rows = await this.orders.retentionBatch(
                  cutoff,
                  [...excluded],
                  id,
                );
                return this.anonymize(rows, at);
              });
            } catch (error) {
              excluded.add(id);
              result.failed++;
              this.logger.warn(
                `Retention order skipped for this run: ${error}`,
              );
            }
          }
        }
      }
    } catch (error) {
      if (record.skippedReason === 'config_read_failed') throw error;
      result.failed++;
      this.logger.warn(`Retention order anonymization failed: ${error}`);
    }
    // A broken order must not prevent retries for previously anonymized photos.
    try {
      await this.sweepOrderPhotos(record);
    } catch (error) {
      if (record.skippedReason === 'config_read_failed') throw error;
      result.photoFailure = 'Photo processing failed';
      this.logger.warn(`Retention item photos failed: ${error}`);
    }
  }
  private async sweepOrderPhotos(record: RetentionRun) {
    const result = record.classes.orders;
    let after = '';
    while (
      (await this.canContinue(record)) &&
      this.upload.isStorageConfigured()
    ) {
      const rows = await this.orders.retentionPhotoBatch(after);
      const deleted: { id: string; path: string }[] = [];
      for (const row of rows) {
        if (!row.itemPhotoPath) continue;
        if (!isValidRetentionPath(row.itemPhotoPath)) {
          result.skippedInvalidPath++;
          continue;
        }
        if (await this.deleteObject('item-photos', row.itemPhotoPath, result))
          deleted.push({ id: row.id, path: row.itemPhotoPath });
      }
      result.photosDeleted += deleted.length;
      await this.uow.run(async () => {
        for (const row of deleted)
          await this.orders.clearRetainedPhoto(row.id, row.path);
      });
      if (rows.length < 50) break;
      after = rows[rows.length - 1].id;
    }
  }
}
