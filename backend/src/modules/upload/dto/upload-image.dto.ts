import { IsIn, IsOptional, IsString } from 'class-validator';

export const IMAGE_BUCKETS = [
  'dcph-ids',
  'item-photos',
  'pod-photos',
  'pickup-photos',
  'avatars',
] as const;
export type ImageBucket = (typeof IMAGE_BUCKETS)[number];

export class UploadImageDto {
  @IsIn(IMAGE_BUCKETS as unknown as string[])
  bucket!: ImageBucket;

  @IsOptional()
  @IsString()
  orderId?: string;

  @IsOptional()
  @IsString()
  stopId?: string;
}
