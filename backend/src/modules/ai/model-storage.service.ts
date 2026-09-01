import { Injectable, Logger, OnApplicationBootstrap } from '@nestjs/common';
import {
  GetObjectCommand,
  PutObjectCommand,
  S3Client,
} from '@aws-sdk/client-s3';
import { createWriteStream, existsSync, mkdirSync, readFileSync } from 'fs';
import { join } from 'path';
import { Readable } from 'stream';
import { pipeline } from 'stream/promises';

/** The joblib artifacts written by python/forecast.py and python/estimate.py. */
export const MODEL_FILES = ['prophet_model.pkl', 'xgboost_model.pkl'] as const;
export type ModelFile = (typeof MODEL_FILES)[number];

const MODEL_KEY_PREFIX = 'ml-models';

/**
 * Keeps trained ML models across deploys.
 *
 * The Python scripts joblib-dump into `python/models/`, which lives on the
 * container's ephemeral filesystem and is excluded from the image. Without
 * this the models vanished on every redeploy while `ai_prophet_enabled` /
 * `ai_xgboost_enabled` stayed true in `system_config`, so the admin screen
 * reported "trained" while every prediction failed with "model not found".
 *
 * Models are mirrored into the same S3-compatible bucket the app already uses
 * for uploads (Cloudflare R2 on Railway), under an `ml-models/` prefix:
 * uploaded after a successful retrain, restored on boot when missing locally.
 * With no `S3_BUCKET` configured every method is a no-op and behaviour falls
 * back to local-disk-only, as before.
 */
@Injectable()
export class ModelStorageService implements OnApplicationBootstrap {
  private readonly logger = new Logger(ModelStorageService.name);
  private _s3?: S3Client;

  get modelsDir(): string {
    return join(process.cwd(), 'python', 'models');
  }

  localPath(file: ModelFile): string {
    return join(this.modelsDir, file);
  }

  hasLocalModel(file: ModelFile): boolean {
    return existsSync(this.localPath(file));
  }

  private get enabled(): boolean {
    return Boolean(process.env.S3_BUCKET);
  }

  private get bucket(): string {
    return process.env.S3_BUCKET as string;
  }

  private get s3(): S3Client {
    if (!this._s3) {
      this._s3 = new S3Client({
        region: process.env.S3_REGION ?? 'auto',
        endpoint: process.env.S3_ENDPOINT,
        forcePathStyle:
          (process.env.S3_FORCE_PATH_STYLE ?? 'true').toLowerCase() !== 'false',
        credentials: {
          accessKeyId: process.env.S3_ACCESS_KEY_ID ?? '',
          secretAccessKey: process.env.S3_SECRET_ACCESS_KEY ?? '',
        },
      });
    }
    return this._s3;
  }

  async onApplicationBootstrap(): Promise<void> {
    await this.restoreAll();
  }

  /** Pulls any model that is missing locally back down from object storage. */
  async restoreAll(): Promise<void> {
    if (!this.enabled) {
      return;
    }
    mkdirSync(this.modelsDir, { recursive: true });

    for (const file of MODEL_FILES) {
      if (this.hasLocalModel(file)) {
        continue;
      }
      try {
        const response = await this.s3.send(
          new GetObjectCommand({
            Bucket: this.bucket,
            Key: `${MODEL_KEY_PREFIX}/${file}`,
          }),
        );
        const body = response.Body;
        if (!(body instanceof Readable)) {
          continue;
        }
        await pipeline(body, createWriteStream(this.localPath(file)));
        this.logger.log(`Restored ${file} from object storage.`);
      } catch (error) {
        // A missing object is the normal cold-start case: nothing has been
        // trained yet. Anything else is worth a line in the logs.
        this.logger.log(
          `No stored ${file} to restore (${this.describeError(error)}).`,
        );
      }
    }
  }

  /** Mirrors a freshly trained model into object storage. */
  async persist(file: ModelFile): Promise<void> {
    if (!this.enabled || !this.hasLocalModel(file)) {
      return;
    }
    try {
      await this.s3.send(
        new PutObjectCommand({
          Bucket: this.bucket,
          Key: `${MODEL_KEY_PREFIX}/${file}`,
          Body: readFileSync(this.localPath(file)),
          ContentType: 'application/octet-stream',
        }),
      );
      this.logger.log(`Persisted ${file} to object storage.`);
    } catch (error) {
      this.logger.warn(
        `Could not persist ${file}; it will be lost on redeploy. ${this.describeError(error)}`,
      );
    }
  }

  private describeError(error: unknown): string {
    return error instanceof Error ? error.message : String(error);
  }
}
