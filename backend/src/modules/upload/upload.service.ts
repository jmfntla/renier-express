import {
  BadRequestException,
  Injectable,
  InternalServerErrorException,
  NotImplementedException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import {
  GetObjectCommand,
  PutObjectCommand,
  S3Client,
} from '@aws-sdk/client-s3';
import { getSignedUrl } from '@aws-sdk/s3-request-presigner';
import {
  PersistenceMode,
  resolvePersistenceMode,
} from '../../common/utils/persistence-mode';
import { SupabaseService } from '../../supabase/supabase.service';
import { ImageBucket } from './dto/upload-image.dto';

export interface UploadInput {
  bucket: string;
  buffer: Buffer;
  contentType: string;
  ext: string;
  orderId?: string;
  stopId?: string;
}

export interface UploadResult {
  bucket: string;
  objectPath: string;
  signedUrl: string;
}

const SIGNED_URL_TTL_SECONDS = 60 * 60;
const MAX_IMAGE_BYTES = 5 * 1024 * 1024;
const MAX_SIGNATURE_BYTES = 1 * 1024 * 1024;

const ALLOWED_IMAGE_TYPES = new Set(['image/jpeg', 'image/jpg']);
const ALLOWED_SIGNATURE_TYPES = new Set(['image/png']);

/**
 * Object storage for POD/pickup photos, signatures, item photos, DCPH IDs and
 * avatars.
 *
 * Provider is chosen by configuration, not just persistence mode:
 *  - if `S3_BUCKET` is set → S3-compatible (Cloudflare R2 / Railway bucket /
 *    MinIO). This is the postgres/Railway path.
 *  - else if supabase mode → Supabase Storage (legacy).
 *  - else (dev/memory, unconfigured) → uploads throw, signed URLs return
 *    undefined (graceful degradation, unchanged).
 *
 * The logical `bucket` (e.g. `pod-photos`) becomes the S3 key prefix inside the
 * single configured bucket, so stored object paths in the DB stay identical.
 */
@Injectable()
export class UploadService {
  private readonly mode: PersistenceMode;
  private _s3?: S3Client;

  constructor(
    private readonly supabase: SupabaseService,
    configService: ConfigService,
  ) {
    this.mode = resolvePersistenceMode(configService);
  }

  private get s3Enabled(): boolean {
    return Boolean(process.env.S3_BUCKET);
  }

  private get s3Bucket(): string {
    const bucket = process.env.S3_BUCKET;
    if (!bucket) {
      throw new InternalServerErrorException('S3_BUCKET is not configured');
    }
    return bucket;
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

  private s3Key(bucket: string, objectPath: string): string {
    return `${bucket}/${objectPath}`;
  }

  async uploadImage(args: {
    bucket: ImageBucket;
    file: Express.Multer.File | undefined;
    orderId?: string;
    stopId?: string;
  }): Promise<UploadResult> {
    const file = this.requireFile(args.file);
    if (!ALLOWED_IMAGE_TYPES.has(file.mimetype.toLowerCase())) {
      throw new BadRequestException('Image must be JPEG');
    }
    if (file.size > MAX_IMAGE_BYTES) {
      throw new BadRequestException('Image exceeds 5 MB limit');
    }
    return this.upload({
      bucket: args.bucket,
      buffer: file.buffer,
      contentType: file.mimetype,
      ext: 'jpg',
      orderId: args.orderId,
      stopId: args.stopId,
    });
  }

  async uploadSignature(args: {
    file: Express.Multer.File | undefined;
    orderId?: string;
    stopId?: string;
  }): Promise<UploadResult> {
    const file = this.requireFile(args.file);
    if (!ALLOWED_SIGNATURE_TYPES.has(file.mimetype.toLowerCase())) {
      throw new BadRequestException('Signature must be PNG');
    }
    if (file.size > MAX_SIGNATURE_BYTES) {
      throw new BadRequestException('Signature exceeds 1 MB limit');
    }
    return this.upload({
      bucket: 'signatures',
      buffer: file.buffer,
      contentType: file.mimetype,
      ext: 'png',
      orderId: args.orderId,
      stopId: args.stopId,
    });
  }

  async createSignedUrl(bucket: string, objectPath: string) {
    if (!objectPath.trim()) {
      return undefined;
    }

    if (this.s3Enabled) {
      try {
        return await getSignedUrl(
          this.s3,
          new GetObjectCommand({
            Bucket: this.s3Bucket,
            Key: this.s3Key(bucket, objectPath),
          }),
          { expiresIn: SIGNED_URL_TTL_SECONDS },
        );
      } catch {
        return undefined;
      }
    }

    if (this.mode !== 'supabase') {
      return undefined;
    }
    const client = this.supabase.adminClient;
    if (!client) {
      return undefined;
    }
    const { data, error } = await client.storage
      .from(bucket)
      .createSignedUrl(objectPath, SIGNED_URL_TTL_SECONDS);
    if (error || !data?.signedUrl) {
      return undefined;
    }
    return data.signedUrl;
  }

  buildObjectPath(args: {
    bucket: string;
    ext: string;
    orderId?: string;
    stopId?: string;
    now?: Date;
  }): string {
    const timestamp = (args.now ?? new Date()).getTime();
    if (args.orderId && args.stopId) {
      return `${args.orderId}/${args.stopId}-${timestamp}.${args.ext}`;
    }
    if (args.orderId) {
      return `${args.orderId}/${timestamp}.${args.ext}`;
    }
    return `${timestamp}.${args.ext}`;
  }

  private async upload(input: UploadInput): Promise<UploadResult> {
    const objectPath = this.buildObjectPath({
      bucket: input.bucket,
      ext: input.ext,
      orderId: input.orderId,
      stopId: input.stopId,
    });

    if (this.s3Enabled) {
      return this.uploadS3(input, objectPath);
    }

    if (this.mode !== 'supabase') {
      throw new NotImplementedException(
        'Uploads require object storage — set S3_BUCKET (R2) or use Supabase mode',
      );
    }

    const client = this.supabase.adminClient;
    if (!client) {
      throw new InternalServerErrorException(
        'Supabase admin client not configured',
      );
    }

    const { error: uploadError } = await client.storage
      .from(input.bucket)
      .upload(objectPath, input.buffer, {
        contentType: input.contentType,
        upsert: false,
      });
    if (uploadError) {
      throw new InternalServerErrorException(
        `Storage upload failed: ${uploadError.message}`,
      );
    }

    const signedUrl = await this.createSignedUrl(input.bucket, objectPath);
    if (!signedUrl) {
      throw new InternalServerErrorException('Signed URL generation failed');
    }
    return { bucket: input.bucket, objectPath, signedUrl };
  }

  private async uploadS3(
    input: UploadInput,
    objectPath: string,
  ): Promise<UploadResult> {
    try {
      await this.s3.send(
        new PutObjectCommand({
          Bucket: this.s3Bucket,
          Key: this.s3Key(input.bucket, objectPath),
          Body: input.buffer,
          ContentType: input.contentType,
        }),
      );
    } catch (error) {
      throw new InternalServerErrorException(
        `Object upload failed: ${
          error instanceof Error ? error.message : 'unknown'
        }`,
      );
    }

    const signedUrl = await this.createSignedUrl(input.bucket, objectPath);
    if (!signedUrl) {
      throw new InternalServerErrorException('Signed URL generation failed');
    }
    return { bucket: input.bucket, objectPath, signedUrl };
  }

  private requireFile(
    file: Express.Multer.File | undefined,
  ): Express.Multer.File {
    if (!file) {
      throw new BadRequestException('File is required');
    }
    return file;
  }
}
