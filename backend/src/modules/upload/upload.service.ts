import {
  BadRequestException,
  Injectable,
  InternalServerErrorException,
  NotImplementedException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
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

@Injectable()
export class UploadService {
  private readonly mode: PersistenceMode;

  constructor(
    private readonly supabase: SupabaseService,
    configService: ConfigService,
  ) {
    this.mode = resolvePersistenceMode(configService);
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
    if (this.mode !== 'supabase') {
      return undefined;
    }

    const client = this.supabase.adminClient;
    if (!client || !objectPath.trim()) {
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

    if (this.mode !== 'supabase') {
      throw new NotImplementedException(
        'Uploads require Supabase persistence mode',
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

    const { data, error: signError } = await client.storage
      .from(input.bucket)
      .createSignedUrl(objectPath, SIGNED_URL_TTL_SECONDS);
    if (signError || !data?.signedUrl) {
      throw new InternalServerErrorException(
        `Signed URL generation failed: ${signError?.message ?? 'unknown'}`,
      );
    }

    return {
      bucket: input.bucket,
      objectPath,
      signedUrl: data.signedUrl,
    };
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
