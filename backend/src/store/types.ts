export type UserRole = 'admin' | 'member' | 'rider';
export type RegistrationStatus = 'pending' | 'approved' | 'rejected';
export type OrderStatus =
  | 'order_placed'
  | 'confirmed'
  | 'batched'
  | 'assigned'
  | 'out_for_pickup'
  | 'picked_up'
  | 'in_transit'
  | 'arrived_at_hub'
  | 'out_for_delivery'
  | 'delivered'
  | 'failed_attempt'
  | 'rescheduled'
  | 'returned_to_sender'
  | 'cancelled';
export type StopType = 'pickup' | 'delivery';
export type TimeWindow = 'morning' | 'afternoon' | 'evening';
export type HubId = 'bulacan' | 'makati';
export type PaymentStatus = 'paid' | 'unpaid';

export interface Session {
  token: string;
  profileId: string;
}

export interface Profile {
  id: string;
  authId: string;
  testRunId?: string;
  role: UserRole;
  fullName: string;
  contactNumber: string;
  email: string;
  password?: string;
  deletedAt?: string;
  registrationStatus: RegistrationStatus;
  dcphIdPhotoPath?: string;
  avatarPath?: string;
  rejectionReason?: string;
  inviteLinkId?: string;
  isActive: boolean;
  /**
   * Bumped on logout-everywhere, password change, admin reset, and suspension.
   * Tokens carrying an older value are rejected, which gives revocation
   * without a server-side session table.
   */
  tokenVersion: number;
  /**
   * When the account proved control of `email` by entering a mailed code.
   * Undefined means unproven, which is the state every account created before
   * verification existed is in. It does not block login (admin approval
   * already gates real usage) — the app shows a prompt instead.
   */
  emailVerifiedAt?: string;
  /**
   * A change-email request waiting on its confirmation code. `email` is left
   * untouched until the code comes back, so a mistyped address costs nothing.
   */
  pendingEmail?: string;
  /** First reported onboarding completion, shared across devices; null means unseen. */
  onboardingCompletedAt?: string | null;
  termsVersionAccepted?: string | null;
  termsAcceptedAt?: string | null;
  createdAt: string;
  updatedAt: string;
}

export type AuthCodePurpose =
  | 'password_reset'
  | 'email_verify'
  | 'email_change';

/**
 * A short-lived numeric code mailed to an address to prove control of it.
 * Only the bcrypt hash is stored; the digits live in the email and nowhere
 * else.
 */
export interface AuthCode {
  id: string;
  profileId: string;
  purpose: AuthCodePurpose;
  codeHash: string;
  /** Where it was sent — differs from the profile email for `email_change`. */
  targetEmail: string;
  expiresAt: string;
  attempts: number;
  consumedAt?: string;
  createdAt: string;
}

export interface Address {
  id: string;
  profileId: string;
  label: string;
  formattedAddress: string;
  latitude: number;
  longitude: number;
  placeId?: string;
  notes?: string;
  isDefault: boolean;
  personName?: string;
  contactNumber?: string;
  addressType?: 'sender' | 'recipient';
  createdAt: string;
}

export interface InviteLink {
  id: string;
  createdBy: string;
  token: string;
  expiresAt: string;
  usedBy?: string;
  usedAt?: string;
  createdAt: string;
}

export interface RiderProfile {
  id: string;
  profileId: string;
  coverageZone: string[];
  isAvailable: boolean;
  availabilityUpdatedAt?: string;
  vehiclePlate?: string;
  createdAt: string;
  updatedAt: string;
}

export interface Order {
  anonymizedAt?: string;
  id: string;
  testRunId?: string;
  referenceCode: string;
  senderId: string;
  recipientId?: string;
  recipientName: string;
  recipientContact: string;
  pickupAddress: string;
  pickupLatitude: number;
  pickupLongitude: number;
  dropoffAddress: string;
  dropoffLatitude: number;
  dropoffLongitude: number;
  preferredPickupDate: string;
  preferredDeliveryDate: string;
  timeWindowPreference?: TimeWindow;
  itemDescription: string;
  itemPhotoPath?: string;
  /**
   * Declared parcel handling. Every field is optional because a member can
   * file a booking without measuring anything -- an absent dimension means
   * "not declared", which is different from zero.
   */
  itemLengthCm?: number;
  itemWidthCm?: number;
  itemHeightCm?: number;
  itemWeightKg?: number;
  isFragile?: boolean;
  isPerishable?: boolean;
  keepUpright?: boolean;
  handlingNotes?: string;
  assignedHub: HubId;
  currentStatus: OrderStatus;
  failedAttemptCount: number;
  /** Deadline for the rider to accept a same-day (intra-day) insertion. */
  intradayExpiresAt?: string;
  paymentOnDelivery?: boolean;
  codAmount?: number;
  deliveryFeeAmount?: number;
  totalCollectionAmount?: number;
  paymentStatus?: PaymentStatus;
  /** Cached delivery ETA (minutes) computed when the order goes out for delivery. */
  estimatedDeliveryMinutes?: number;
  /** How the ETA was produced: 'xgboost' or 'rule_based'. */
  etaSource?: string;
  /** ISO timestamp of when the ETA was computed. */
  etaComputedAt?: string;
  createdAt: string;
  updatedAt: string;
  cancelledAt?: string;
  cancelledBy?: string;
  cancellationReason?: string;
}

export interface OrderStatusHistory {
  id: string;
  testRunId?: string;
  orderId: string;
  fromStatus?: OrderStatus;
  toStatus: OrderStatus;
  changedBy?: string;
  remarks?: string;
  createdAt: string;
}

export interface Stop {
  id: string;
  testRunId?: string;
  orderId: string;
  type: StopType;
  scheduledDate: string;
  address: string;
  latitude: number;
  longitude: number;
  contactName: string;
  contactNumber: string;
  batchId?: string;
  routeSequenceIndex?: number;
  assignedHub: HubId;
  isCompleted: boolean;
  completedAt?: string;
  /**
   * Who actually completed this stop, captured at completion time. Earnings
   * read this instead of walking to `batch.assignedRiderId`, which changes
   * whenever a batch is reassigned and would move historical work with it.
   */
  completedByRiderId?: string;
  /**
   * Commission rate in force at completion. Snapshotted so changing the rate
   * never revalues deliveries that already happened.
   */
  commissionPhp?: number;
  riderRemarks?: string;
  timeWindowPreference?: TimeWindow;
  isPriority: boolean;
  createdAt: string;
}

export interface Batch {
  id: string;
  testRunId?: string;
  batchDate: string;
  assignedHub: HubId;
  assignedRiderId?: string;
  clusterLabel: number;
  isManuallyCreated: boolean;
  isConfirmed: boolean;
  isRouteOptimized: boolean;
  stopCount: number;
  totalDistanceKm?: number;
  estimatedDurationHours?: number;
  createdAt: string;
  updatedAt: string;
}

/**
 * A cash hand-in from a rider to the office. Collected COD minus remitted
 * cash is what a rider currently owes; before this existed the amount
 * collected was recorded and never reconciled against anything.
 */
export interface Remittance {
  id: string;
  testRunId?: string;
  riderId: string;
  amountPhp: number;
  remittedOn: string;
  recordedBy: string;
  note?: string;
  createdAt: string;
}

export interface RiderLocation {
  id: string;
  testRunId?: string;
  riderId: string;
  latitude: number;
  longitude: number;
  accuracy?: number;
  heading?: number;
  speed?: number;
  recordedAt: string;
  createdAt: string;
}

export interface DeviceToken {
  id: string;
  testRunId?: string;
  profileId: string;
  token: string;
  platform: 'android' | 'ios' | 'web';
  isActive?: boolean;
  createdAt: string;
  updatedAt: string;
}

export interface ProofOfDelivery {
  id: string;
  testRunId?: string;
  orderId: string;
  stopId: string;
  riderId: string;
  photoPath: string;
  signaturePath: string;
  remarks?: string;
  paymentStatus: PaymentStatus;
  amountCollected?: number;
  /** Why less than the full amount was collected. Set only on a shortfall. */
  collectionShortfallReason?: string;
  capturedAt: string;
  latitude?: number;
  longitude?: number;
  createdAt: string;
}

export interface ProofOfPickup {
  id: string;
  testRunId?: string;
  orderId: string;
  stopId: string;
  riderId: string;
  photoPath: string;
  remarks?: string;
  capturedAt: string;
  latitude?: number;
  longitude?: number;
  createdAt: string;
}

export interface Rating {
  id: string;
  testRunId?: string;
  orderId: string;
  riderId: string;
  byProfileId: string;
  stars: number;
  comment?: string;
  createdAt: string;
}

export type NotificationCategory =
  | 'booking'
  | 'delivery'
  | 'account'
  | 'marketing';

export interface NotificationChannelPrefs {
  inApp: boolean;
  push: boolean;
  email: boolean;
}

export type NotificationPreferences = Record<
  NotificationCategory,
  NotificationChannelPrefs
>;

export interface NotificationRecord {
  id: string;
  testRunId?: string;
  recipientId: string;
  title: string;
  body: string;
  data?: Record<string, unknown>;
  isRead: boolean;
  isPersistentAlert: boolean;
  createdAt: string;
}

export interface AiTrainingData {
  id: string;
  testRunId?: string;
  orderId: string;
  bookingDate: string;
  bookingCountForDate: number;
  distanceKm?: number;
  dayOfWeek?: number;
  hourOfDay?: number;
  areaCluster?: number;
  batchSize?: number;
  stopSequencePosition?: number;
  actualDeliveryDurationMinutes?: number;
  createdAt: string;
}

export type DeletionRequestStatus =
  | 'pending'
  | 'approved'
  | 'rejected'
  | 'cancelled';
export interface DeletionRequest {
  id: string;
  profileId: string;
  reason: string | null;
  status: DeletionRequestStatus;
  requestedAt: string;
  decidedAt: string | null;
  decidedBy: string | null;
  decisionNote: string | null;
  testRunId?: string;
}
