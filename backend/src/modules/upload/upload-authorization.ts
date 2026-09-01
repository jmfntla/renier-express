import { ForbiddenException } from '@nestjs/common';
import { UserRole } from '../../store/types';
import { ImageBucket } from './dto/upload-image.dto';

/**
 * Which roles may write to each bucket.
 *
 * The upload route declared `AuthGuard` but no `@Roles`, and `RolesGuard`
 * allows everything when no roles are declared — so any signed-in member could
 * write into `pod-photos` or overwrite ID photos. Buckets carry different
 * trust levels and need to be gated individually.
 */
const BUCKET_ROLES: Record<ImageBucket, readonly UserRole[]> = {
  // Proof of pickup and delivery are evidence — only the rider doing the job.
  'pod-photos': ['rider'],
  'pickup-photos': ['rider'],
  // Item photos accompany a booking, which members and admins both create.
  'item-photos': ['member', 'admin'],
  // Identity documents: the owner during registration, or an admin.
  'dcph-ids': ['member', 'admin'],
  // Everyone has a profile picture.
  avatars: ['member', 'admin', 'rider'],
};

/** Buckets whose objects belong to a specific order. */
const ORDER_SCOPED_BUCKETS: readonly ImageBucket[] = [
  'pod-photos',
  'pickup-photos',
  'item-photos',
];

export function assertBucketAllowedForRole(
  bucket: ImageBucket,
  role: UserRole,
): void {
  if (!BUCKET_ROLES[bucket].includes(role)) {
    throw new ForbiddenException(`Your account cannot upload to ${bucket}.`);
  }
}

export function requiresOrderOwnership(bucket: ImageBucket): boolean {
  return ORDER_SCOPED_BUCKETS.includes(bucket);
}
