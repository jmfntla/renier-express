/**
 * Hands out the sequential part of a booking reference code.
 *
 * The previous scheme was `COUNT(*) + 1` over the day's orders, which two
 * concurrent bookings compute identically — one insert then died on the
 * `orders.reference_code` unique constraint with a raw driver error. It also
 * reused codes after any deletion. This allocates instead of counting, so a
 * number is never handed out twice.
 */
export abstract class ReferenceCodeRepository {
  /** Atomically reserves and returns the next sequence number for `dateKey`. */
  abstract nextSequence(dateKey: string): Promise<number>;
}
