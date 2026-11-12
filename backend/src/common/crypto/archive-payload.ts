/**
 * Plaintext shapes sealed into `encrypted_archives` by the retention sweeper
 * and read back by the archive unlock. Values are the originals exactly as
 * they stood before retention overwrote them; absent values are null.
 */

/** subject_type 'order', subject_id = orders.id. */
export interface OrderArchivePayload {
  order: {
    recipientName: string;
    recipientContact: string;
    recipientId: string | null;
    pickupAddress: string;
    dropoffAddress: string;
    pickupLatitude: number;
    pickupLongitude: number;
    dropoffLatitude: number;
    dropoffLongitude: number;
    itemDescription: string;
    handlingNotes: string | null;
    cancellationReason: string | null;
  };
  stops: {
    stopId: string;
    stopType: string;
    contactName: string;
    contactNumber: string;
    address: string;
    riderRemarks: string | null;
    latitude: number;
    longitude: number;
  }[];
  /** Only history rows that carried remarks. */
  statusHistory: {
    id: string;
    toStatus: string;
    createdAt: string;
    remarks: string | null;
  }[];
  /**
   * Proof remarks still present when the order was anonymized (the evidence
   * sweep may have archived and cleared them earlier). Several proofs for one
   * order are joined with a newline, oldest first.
   */
  proofOfDeliveryRemarks: string | null;
  proofOfPickupRemarks: string | null;
}

/** subject_type 'proof_of_delivery' / 'proof_of_pickup', subject_id = proof id. */
export interface EvidenceArchivePayload {
  remarks: string | null;
  latitude: number | null;
  longitude: number | null;
}
