import { Injectable } from '@nestjs/common';
import { randomUUID } from 'crypto';
import { consumesDeliveryCapacity } from '../common/constants/status-transitions';
import {
  DeletionRequest,
  Address,
  AiTrainingData,
  AuthCode,
  AuthCodePurpose,
  Batch,
  DeviceToken,
  InviteLink,
  NotificationCategory,
  NotificationChannelPrefs,
  NotificationPreferences,
  NotificationRecord,
  Order,
  OrderStatus,
  OrderStatusHistory,
  Profile,
  ProofOfDelivery,
  ProofOfPickup,
  Rating,
  Remittance,
  RiderLocation,
  RiderProfile,
  Session,
  Stop,
} from './types';
import {
  addDaysToDateKey,
  philippineDateKey,
} from '../common/utils/philippine-time';
import type { EncryptedArchive } from '../repositories/encrypted-archive.repository';
import type { ArchiveUnlock } from '../repositories/archive-unlock.repository';

function nowIso(): string {
  return new Date().toISOString();
}

export const NOTIFICATION_CATEGORIES: NotificationCategory[] = [
  'booking',
  'delivery',
  'account',
  'marketing',
];

function defaultNotificationPreferences(): NotificationPreferences {
  return {
    booking: { inApp: true, push: true, email: false },
    delivery: { inApp: true, push: true, email: false },
    account: { inApp: true, push: true, email: false },
    marketing: { inApp: true, push: false, email: false },
  };
}

function mergeNotificationPreferences(
  stored: NotificationPreferences | undefined,
): NotificationPreferences {
  const base = defaultNotificationPreferences();
  if (!stored) {
    return base;
  }
  for (const category of NOTIFICATION_CATEGORIES) {
    if (stored[category]) {
      base[category] = { ...base[category], ...stored[category] };
    }
  }
  return base;
}

@Injectable()
export class AppStore {
  private deletionRequests: DeletionRequest[] = [];
  private encryptedArchives: EncryptedArchive[] = [];
  private archiveUnlocks: ArchiveUnlock[] = [];

  listEncryptedArchives() {
    return [...this.encryptedArchives];
  }
  addEncryptedArchive(entry: EncryptedArchive) {
    this.encryptedArchives.push(entry);
    return entry;
  }
  listArchiveUnlocks() {
    return [...this.archiveUnlocks];
  }
  addArchiveUnlock(unlock: ArchiveUnlock) {
    this.archiveUnlocks.push(unlock);
    return unlock;
  }

  listDeletionRequests() {
    return [...this.deletionRequests];
  }
  saveDeletionRequest(request: DeletionRequest) {
    const index = this.deletionRequests.findIndex(
      (item) => item.id === request.id,
    );
    if (index < 0) this.deletionRequests.push(request);
    else this.deletionRequests[index] = request;
    return request;
  }
  deleteAddressesForProfile(id: string) {
    this.addresses = this.addresses.filter((item) => item.profileId !== id);
  }
  deleteDeviceTokensForProfile(id: string) {
    this.deviceTokens = this.deviceTokens.filter(
      (item) => item.profileId !== id,
    );
  }
  deleteAuthCodesForProfile(id: string) {
    this.authCodes = this.authCodes.filter((item) => item.profileId !== id);
  }
  deleteNotificationPreferencesForProfile(id: string) {
    this.notificationPreferences.delete(id);
  }

  private sessions: Session[] = [];
  private readonly seedProfileIds = new Set<string>();
  private profiles: Profile[] = [];
  private addresses: Address[] = [];
  private inviteLinks: InviteLink[] = [];
  private authCodes: AuthCode[] = [];
  private riderProfiles: RiderProfile[] = [];
  private orders: Order[] = [];
  private orderStatusHistory: OrderStatusHistory[] = [];
  private stops: Stop[] = [];
  private batches: Batch[] = [];
  private proofOfDelivery: ProofOfDelivery[] = [];
  private proofOfPickup: ProofOfPickup[] = [];
  private ratings: Rating[] = [];
  private notifications: NotificationRecord[] = [];
  private notificationPreferences = new Map<string, NotificationPreferences>();
  private referenceSequences = new Map<string, number>();
  private remittances: Remittance[] = [];
  private notificationPreferencesPersistence?: (
    profileId: string,
    preferences: NotificationPreferences,
  ) => void;
  private aiTrainingData: AiTrainingData[] = [];
  private riderLocations: RiderLocation[] = [];
  private deviceTokens: DeviceToken[] = [];
  private systemConfig: Record<string, unknown> = {
    daily_cutoff_time: '20:00',
    max_stops_per_batch: 25,
    min_stops_per_batch: 2,
    dbscan_eps_km: 2,
    dbscan_min_samples: 2,
    max_failed_attempts: 3,
    daily_capacity_limit: 150,
    default_delivery_window_minutes: 60,
    delivery_fee_php: 100,
    rider_commission_php: 50,
    // Admin kill-switches, not readiness flags. Both models are trained from
    // the bundled dataset on first boot, so the default is on; effective
    // availability is `flag && the .pkl exists` (see AiService).
    ai_prophet_enabled: true,
    ai_xgboost_enabled: true,
    // Auto-retrain fires once this many new training rows accumulate since the
    // last retrain (data-volume trigger, not a schedule).
    ai_retrain_auto_enabled: true,
    ai_retrain_new_rows_threshold: 50,
  };

  /**
   * The seeded defaults, kept so the cache can be rebuilt rather than merely
   * overwritten. See [[rehydrateSystemConfigFrom]].
   */
  private readonly systemConfigDefaults: Record<string, unknown> = {
    ...this.systemConfig,
  };

  /** Optional write-through sink attached in postgres mode (see bootstrap). */
  private configPersistence?: (key: string, value: unknown) => void;
  private configHydration?: { promise: Promise<void>; resolve: () => void };

  constructor() {
    const createdAt = nowIso();
    const adminId = randomUUID();
    const riderNorthLuzonId = randomUUID();
    const riderId = randomUUID();
    const riderNorthId = randomUUID();
    const riderMakatiId = randomUUID();
    const riderSouthId = randomUUID();
    const riderCaviteId = randomUUID();
    const memberId = randomUUID();

    this.profiles = [
      {
        id: adminId,
        authId: randomUUID(),
        role: 'admin',
        fullName: 'Admin User',
        contactNumber: '09170000001',
        email: 'admin@renierexpress.local',
        password: 'admin123',
        registrationStatus: 'approved',
        isActive: true,
        tokenVersion: 0,
        createdAt,
        updatedAt: createdAt,
      },
      {
        id: riderNorthLuzonId,
        authId: randomUUID(),
        role: 'rider',
        fullName: 'North Luzon Rider',
        contactNumber: '09170000005',
        email: 'rider.north-luzon@renierexpress.local',
        password: 'rider123',
        registrationStatus: 'approved',
        isActive: true,
        tokenVersion: 0,
        createdAt,
        updatedAt: createdAt,
      },
      {
        id: riderId,
        authId: randomUUID(),
        role: 'rider',
        fullName: 'Central East Rider',
        contactNumber: '09170000002',
        email: 'rider@renierexpress.local',
        password: 'rider123',
        registrationStatus: 'approved',
        isActive: true,
        tokenVersion: 0,
        createdAt,
        updatedAt: createdAt,
      },
      {
        id: riderNorthId,
        authId: randomUUID(),
        role: 'rider',
        fullName: 'North Metro Rider',
        contactNumber: '09170000004',
        email: 'rider.north@renierexpress.local',
        password: 'rider123',
        registrationStatus: 'approved',
        isActive: true,
        tokenVersion: 0,
        createdAt,
        updatedAt: createdAt,
      },
      {
        id: riderMakatiId,
        authId: randomUUID(),
        role: 'rider',
        fullName: 'Makati BGC Rider',
        contactNumber: '09170000008',
        email: 'rider.makati@renierexpress.local',
        password: 'rider123',
        registrationStatus: 'approved',
        isActive: true,
        tokenVersion: 0,
        createdAt,
        updatedAt: createdAt,
      },
      {
        id: riderSouthId,
        authId: randomUUID(),
        role: 'rider',
        fullName: 'South Metro Laguna Rider',
        contactNumber: '09170000009',
        email: 'rider.south@renierexpress.local',
        password: 'rider123',
        registrationStatus: 'approved',
        isActive: true,
        tokenVersion: 0,
        createdAt,
        updatedAt: createdAt,
      },
      {
        id: riderCaviteId,
        authId: randomUUID(),
        role: 'rider',
        fullName: 'Cavite Rider',
        contactNumber: '09170000010',
        email: 'rider.cavite@renierexpress.local',
        password: 'rider123',
        registrationStatus: 'approved',
        isActive: true,
        tokenVersion: 0,
        createdAt,
        updatedAt: createdAt,
      },
      {
        id: memberId,
        authId: randomUUID(),
        role: 'member',
        fullName: 'Member User',
        contactNumber: '09170000003',
        email: 'member@renierexpress.local',
        password: 'member123',
        registrationStatus: 'approved',
        isActive: true,
        tokenVersion: 0,
        createdAt,
        updatedAt: createdAt,
      },
    ];
    for (const profile of this.profiles) {
      this.seedProfileIds.add(profile.id);
    }

    const riderNorthLuzonProfileId = randomUUID();
    const riderProfileId = randomUUID();
    const riderNorthProfileId = randomUUID();
    const riderMakatiProfileId = randomUUID();
    const riderSouthProfileId = randomUUID();
    const riderCaviteProfileId = randomUUID();
    this.riderProfiles = [
      {
        id: riderNorthLuzonProfileId,
        profileId: riderNorthLuzonId,
        coverageZone: [
          'North Luzon',
          'Bulacan',
          'Pampanga',
          'Malolos',
          'Meycauayan',
          'San Jose del Monte',
          'Baliwag',
          'San Fernando',
          'Angeles',
        ],
        isAvailable: true,
        vehiclePlate: 'NLZ-1101',
        createdAt,
        updatedAt: createdAt,
      },
      {
        id: riderProfileId,
        profileId: riderId,
        coverageZone: [
          'Central Metro Manila',
          'East Metro Manila',
          'Rizal',
          'Manila',
          'Quezon City',
          'San Juan',
          'Mandaluyong',
          'Pasig',
          'Marikina',
          'Cainta',
          'Taytay',
          'Antipolo',
        ],
        isAvailable: true,
        vehiclePlate: 'ABC-1234',
        createdAt,
        updatedAt: createdAt,
      },
      {
        id: riderNorthProfileId,
        profileId: riderNorthId,
        coverageZone: [
          'North Metro Manila',
          'Caloocan',
          'Valenzuela',
          'Malabon',
          'Navotas',
          'Novaliches',
          'North Quezon City',
          'Fairview',
        ],
        isAvailable: true,
        vehiclePlate: 'NTH-2208',
        createdAt,
        updatedAt: createdAt,
      },
      {
        id: riderMakatiProfileId,
        profileId: riderMakatiId,
        coverageZone: [
          'Makati BGC Corridor',
          'Makati',
          'BGC',
          'Bonifacio Global City',
          'Taguig',
          'Pasay',
          'Pateros',
        ],
        isAvailable: true,
        vehiclePlate: 'MKT-4404',
        createdAt,
        updatedAt: createdAt,
      },
      {
        id: riderSouthProfileId,
        profileId: riderSouthId,
        coverageZone: [
          'Metro Manila South',
          'Laguna',
          'Paranaque',
          'Muntinlupa',
          'Las Pinas',
          'San Pedro',
          'Binan',
          'Santa Rosa',
          'Cabuyao',
          'Calamba',
        ],
        isAvailable: true,
        vehiclePlate: 'STH-5505',
        createdAt,
        updatedAt: createdAt,
      },
      {
        id: riderCaviteProfileId,
        profileId: riderCaviteId,
        coverageZone: [
          'Cavite',
          'Bacoor',
          'Imus',
          'Dasmarinas',
          'General Trias',
          'Kawit',
          'Noveleta',
          'Rosario',
          'Tanza',
          'Trece Martires',
          'Silang',
          'Carmona',
          'Makati',
        ],
        isAvailable: true,
        vehiclePlate: 'CVT-6606',
        createdAt,
        updatedAt: createdAt,
      },
    ];

    // Demo orders seeded so memory mode has realistic data on every restart
    const today = philippineDateKey();
    const tomorrow = addDaysToDateKey(today, 1);
    const yesterday = addDaysToDateKey(today, -1);
    const todayTag = today.replace(/-/g, '');

    const batchId = randomUUID();
    this.batches = [
      {
        id: batchId,
        batchDate: today,
        assignedHub: 'makati',
        assignedRiderId: riderProfileId,
        clusterLabel: 0,
        isManuallyCreated: false,
        isConfirmed: true,
        isRouteOptimized: false,
        stopCount: 2,
        createdAt,
        updatedAt: createdAt,
      },
    ];

    const o1 = randomUUID();
    const o2 = randomUUID();
    const o3 = randomUUID();
    const o4 = randomUUID();
    const o5 = randomUUID();
    const o6 = randomUUID();

    this.orders = [
      {
        id: o1,
        referenceCode: `RE-SEED-${todayTag}-001`,
        senderId: memberId,
        recipientName: 'Carla Santos',
        recipientContact: '09270001001',
        pickupAddress: 'Salcedo Village, Makati',
        pickupLatitude: 14.5571,
        pickupLongitude: 121.0248,
        dropoffAddress: 'The Podium, Ortigas, Mandaluyong',
        dropoffLatitude: 14.5856,
        dropoffLongitude: 121.0598,
        preferredPickupDate: today,
        preferredDeliveryDate: today,
        timeWindowPreference: 'morning',
        itemDescription: 'Seed: in-transit parcel (batched + assigned)',
        assignedHub: 'makati',
        currentStatus: 'in_transit',
        failedAttemptCount: 0,
        paymentStatus: 'paid',
        createdAt,
        updatedAt: createdAt,
      },
      {
        id: o2,
        referenceCode: `RE-SEED-${todayTag}-002`,
        senderId: memberId,
        recipientName: 'Miguel Reyes',
        recipientContact: '09270001002',
        pickupAddress: 'Greenbelt 5, Makati',
        pickupLatitude: 14.5513,
        pickupLongitude: 121.0205,
        dropoffAddress: 'Bonifacio High Street, Taguig',
        dropoffLatitude: 14.5492,
        dropoffLongitude: 121.051,
        preferredPickupDate: today,
        preferredDeliveryDate: today,
        timeWindowPreference: 'afternoon',
        itemDescription: 'Seed: out-for-delivery parcel (batched + assigned)',
        assignedHub: 'makati',
        currentStatus: 'out_for_delivery',
        failedAttemptCount: 0,
        paymentStatus: 'paid',
        createdAt,
        updatedAt: createdAt,
      },
      {
        id: o3,
        referenceCode: `RE-SEED-${todayTag}-003`,
        senderId: memberId,
        recipientName: 'Lia Cruz',
        recipientContact: '09270001003',
        pickupAddress: 'Ayala Malls Circuit, Makati',
        pickupLatitude: 14.5764,
        pickupLongitude: 121.0211,
        dropoffAddress: 'SM Aura Premier, Taguig',
        dropoffLatitude: 14.5468,
        dropoffLongitude: 121.0543,
        preferredPickupDate: today,
        preferredDeliveryDate: today,
        timeWindowPreference: 'morning',
        itemDescription:
          'Seed: confirmed (not yet batched) — counts as pending booking',
        assignedHub: 'makati',
        currentStatus: 'confirmed',
        failedAttemptCount: 0,
        paymentStatus: 'unpaid',
        createdAt,
        updatedAt: createdAt,
      },
      {
        id: o4,
        referenceCode: `RE-SEED-${todayTag}-004`,
        senderId: memberId,
        recipientName: 'Paolo Mendoza',
        recipientContact: '09270001004',
        pickupAddress: 'Rockwell Center, Makati',
        pickupLatitude: 14.5657,
        pickupLongitude: 121.0368,
        dropoffAddress: 'Glorietta 4, Makati',
        dropoffLatitude: 14.5519,
        dropoffLongitude: 121.0257,
        preferredPickupDate: today,
        preferredDeliveryDate: today,
        timeWindowPreference: 'afternoon',
        itemDescription:
          'Seed: confirmed (not yet batched) — counts as pending booking',
        assignedHub: 'makati',
        currentStatus: 'confirmed',
        failedAttemptCount: 0,
        paymentStatus: 'unpaid',
        createdAt,
        updatedAt: createdAt,
      },
      {
        id: o5,
        referenceCode: `RE-SEED-${yesterday.replace(/-/g, '')}-DONE-001`,
        senderId: memberId,
        recipientName: 'Andrea Lim',
        recipientContact: '09270001005',
        pickupAddress: 'Glorietta, Makati',
        pickupLatitude: 14.5519,
        pickupLongitude: 121.0257,
        dropoffAddress: 'Rockwell Center, Makati',
        dropoffLatitude: 14.5657,
        dropoffLongitude: 121.0368,
        preferredPickupDate: yesterday,
        preferredDeliveryDate: yesterday,
        timeWindowPreference: 'morning',
        itemDescription: 'Seed: completed delivery from yesterday',
        assignedHub: 'makati',
        currentStatus: 'delivered',
        failedAttemptCount: 0,
        paymentStatus: 'paid',
        createdAt,
        updatedAt: createdAt,
      },
      {
        id: o6,
        referenceCode: `RE-SEED-${tomorrow.replace(/-/g, '')}-FUTURE-001`,
        senderId: memberId,
        recipientName: 'Noel Garcia',
        recipientContact: '09270001006',
        pickupAddress: 'BGC High Street, Taguig',
        pickupLatitude: 14.5506,
        pickupLongitude: 121.0484,
        dropoffAddress: 'Century City Mall, Makati',
        dropoffLatitude: 14.5568,
        dropoffLongitude: 121.0137,
        preferredPickupDate: tomorrow,
        preferredDeliveryDate: tomorrow,
        timeWindowPreference: 'morning',
        itemDescription: 'Seed: tomorrow confirmed (counts as pending booking)',
        assignedHub: 'makati',
        currentStatus: 'confirmed',
        failedAttemptCount: 0,
        paymentStatus: 'unpaid',
        createdAt,
        updatedAt: createdAt,
      },
    ];

    // Pickup + delivery stops for the batched orders (o1, o2)
    this.stops = [
      {
        id: randomUUID(),
        orderId: o1,
        type: 'pickup',
        scheduledDate: today,
        address: 'Salcedo Village, Makati',
        latitude: 14.5571,
        longitude: 121.0248,
        contactName: 'Member User',
        contactNumber: '09170000003',
        batchId,
        assignedHub: 'makati',
        isCompleted: true,
        completedAt: createdAt,
        isPriority: false,
        createdAt,
      },
      {
        id: randomUUID(),
        orderId: o1,
        type: 'delivery',
        scheduledDate: today,
        address: 'The Podium, Ortigas, Mandaluyong',
        latitude: 14.5856,
        longitude: 121.0598,
        contactName: 'Carla Santos',
        contactNumber: '09270001001',
        batchId,
        assignedHub: 'makati',
        isCompleted: false,
        isPriority: false,
        createdAt,
      },
      {
        id: randomUUID(),
        orderId: o2,
        type: 'pickup',
        scheduledDate: today,
        address: 'Greenbelt 5, Makati',
        latitude: 14.5513,
        longitude: 121.0205,
        contactName: 'Member User',
        contactNumber: '09170000003',
        batchId,
        assignedHub: 'makati',
        isCompleted: true,
        completedAt: createdAt,
        isPriority: false,
        createdAt,
      },
      {
        id: randomUUID(),
        orderId: o2,
        type: 'delivery',
        scheduledDate: today,
        address: 'Bonifacio High Street, Taguig',
        latitude: 14.5492,
        longitude: 121.051,
        contactName: 'Miguel Reyes',
        contactNumber: '09270001002',
        batchId,
        assignedHub: 'makati',
        isCompleted: false,
        isPriority: false,
        createdAt,
      },
      // Stops for confirmed (unbatched) orders — no batchId, so they count as pending bookings
      {
        id: randomUUID(),
        orderId: o3,
        type: 'pickup',
        scheduledDate: today,
        address: 'Ayala Malls Circuit, Makati',
        latitude: 14.5764,
        longitude: 121.0211,
        contactName: 'Member User',
        contactNumber: '09170000003',
        assignedHub: 'makati',
        isCompleted: false,
        isPriority: false,
        createdAt,
      },
      {
        id: randomUUID(),
        orderId: o3,
        type: 'delivery',
        scheduledDate: today,
        address: 'SM Aura Premier, Taguig',
        latitude: 14.5468,
        longitude: 121.0543,
        contactName: 'Lia Cruz',
        contactNumber: '09270001003',
        assignedHub: 'makati',
        isCompleted: false,
        isPriority: false,
        createdAt,
      },
      {
        id: randomUUID(),
        orderId: o4,
        type: 'pickup',
        scheduledDate: today,
        address: 'Rockwell Center, Makati',
        latitude: 14.5657,
        longitude: 121.0368,
        contactName: 'Member User',
        contactNumber: '09170000003',
        assignedHub: 'makati',
        isCompleted: false,
        isPriority: false,
        createdAt,
      },
      {
        id: randomUUID(),
        orderId: o4,
        type: 'delivery',
        scheduledDate: today,
        address: 'Glorietta 4, Makati',
        latitude: 14.5519,
        longitude: 121.0257,
        contactName: 'Paolo Mendoza',
        contactNumber: '09270001004',
        assignedHub: 'makati',
        isCompleted: false,
        isPriority: false,
        createdAt,
      },
    ];

    // Seed a delivered notification so the member notification E2E flow works
    this.notifications = [
      {
        id: randomUUID(),
        recipientId: memberId,
        title: 'Delivery completed',
        body: `Your parcel RE-SEED-${todayTag}-001 has been delivered.`,
        data: { orderId: o1, referenceCode: `RE-SEED-${todayTag}-001` },
        isRead: false,
        isPersistentAlert: false,
        createdAt,
      },
    ];
  }

  listProfiles(): Profile[] {
    return [...this.profiles];
  }

  getProfile(id: string): Profile | undefined {
    return this.profiles.find((profile) => profile.id === id);
  }

  getProfileByEmail(email: string): Profile | undefined {
    return this.profiles.find(
      (profile) => profile.email.toLowerCase() === email.toLowerCase(),
    );
  }

  createProfile(
    input: Omit<
      Profile,
      'id' | 'authId' | 'createdAt' | 'updatedAt' | 'tokenVersion'
    > &
      Partial<Pick<Profile, 'tokenVersion'>>,
  ): Profile {
    const createdAt = nowIso();
    const profile: Profile = {
      id: randomUUID(),
      authId: randomUUID(),
      createdAt,
      updatedAt: createdAt,
      tokenVersion: 0,
      onboardingCompletedAt: null,
      ...input,
    };
    this.profiles.push(profile);
    return profile;
  }

  anonymizeProfile(id: string, deletedAt: string): void {
    const profile = this.getProfile(id);
    if (!profile) return;
    Object.assign(profile, {
      fullName: 'Deleted user',
      contactNumber: '',
      email: `deleted-${id}@deleted.invalid`,
      password: undefined,
      deletedAt,
      registrationStatus: 'rejected',
      pendingEmail: undefined,
      emailVerifiedAt: undefined,
      avatarPath: undefined,
      dcphIdPhotoPath: undefined,
      rejectionReason: undefined,
      isActive: false,
      updatedAt: nowIso(),
    });
    this.sessions = this.sessions.filter((session) => session.profileId !== id);
    this.saveProfile(profile);
  }

  bumpProfileTokenVersion(id: string): number {
    const profile = this.profiles.find((item) => item.id === id);
    if (!profile) {
      return 0;
    }
    profile.tokenVersion = (profile.tokenVersion ?? 0) + 1;
    profile.updatedAt = nowIso();
    return profile.tokenVersion;
  }

  saveProfile(profile: Profile): Profile {
    const index = this.profiles.findIndex((item) => item.id === profile.id);
    if (index >= 0) {
      this.profiles[index] = profile;
    } else {
      this.profiles.push(profile);
    }
    return profile;
  }

  createSession(profileId: string): Session {
    const session = { token: randomUUID(), profileId };
    this.sessions.push(session);
    return session;
  }

  getSession(token: string): Session | undefined {
    return this.sessions.find((session) => session.token === token);
  }

  createInviteLink(input: Omit<InviteLink, 'id' | 'createdAt'>): InviteLink {
    const invite = { id: randomUUID(), createdAt: nowIso(), ...input };
    this.inviteLinks.push(invite);
    return invite;
  }

  listInviteLinks(): InviteLink[] {
    return [...this.inviteLinks].sort((left, right) =>
      right.createdAt.localeCompare(left.createdAt),
    );
  }

  findInviteByToken(token: string): InviteLink | undefined {
    return this.inviteLinks.find((invite) => invite.token === token);
  }

  findInviteById(id: string): InviteLink | undefined {
    return this.inviteLinks.find((invite) => invite.id === id);
  }

  saveInvite(invite: InviteLink): InviteLink {
    const index = this.inviteLinks.findIndex((item) => item.id === invite.id);
    if (index >= 0) {
      this.inviteLinks[index] = invite;
    } else {
      this.inviteLinks.push(invite);
    }
    return invite;
  }

  createAuthCode(
    input: Omit<AuthCode, 'id' | 'createdAt' | 'attempts' | 'consumedAt'>,
  ): AuthCode {
    const code: AuthCode = {
      id: randomUUID(),
      createdAt: nowIso(),
      attempts: 0,
      ...input,
    };
    this.authCodes.push(code);
    return code;
  }

  findLatestAuthCode(
    profileId: string,
    purpose: AuthCodePurpose,
  ): AuthCode | undefined {
    return this.authCodesFor(profileId, purpose)[0];
  }

  findLiveAuthCode(
    profileId: string,
    purpose: AuthCodePurpose,
  ): AuthCode | undefined {
    const now = Date.now();
    return this.authCodesFor(profileId, purpose).find(
      (code) => !code.consumedAt && new Date(code.expiresAt).getTime() > now,
    );
  }

  recordAuthCodeAttempt(id: string): number {
    const code = this.authCodes.find((item) => item.id === id);
    if (!code) {
      return 0;
    }
    code.attempts += 1;
    return code.attempts;
  }

  consumeAuthCode(id: string): void {
    const code = this.authCodes.find((item) => item.id === id);
    if (code) {
      code.consumedAt = nowIso();
    }
  }

  invalidateAuthCodes(profileId: string, purpose: AuthCodePurpose): void {
    const now = nowIso();
    for (const code of this.authCodes) {
      if (
        code.profileId === profileId &&
        code.purpose === purpose &&
        !code.consumedAt
      ) {
        code.consumedAt = now;
      }
    }
  }

  /** Newest first, matching the ORDER BY the postgres implementation uses. */
  private authCodesFor(
    profileId: string,
    purpose: AuthCodePurpose,
  ): AuthCode[] {
    return this.authCodes
      .filter(
        (code) => code.profileId === profileId && code.purpose === purpose,
      )
      .sort((left, right) => right.createdAt.localeCompare(left.createdAt));
  }

  listRiderProfiles(): RiderProfile[] {
    return [...this.riderProfiles];
  }

  getRiderByProfileId(profileId: string): RiderProfile | undefined {
    return this.riderProfiles.find((rider) => rider.profileId === profileId);
  }

  getRiderProfile(id: string): RiderProfile | undefined {
    return this.riderProfiles.find((rider) => rider.id === id);
  }

  createRiderProfile(input: {
    profileId: string;
    coverageZone: string[];
    isAvailable?: boolean;
    vehiclePlate?: string;
  }): RiderProfile {
    const now = nowIso();
    const existing = this.riderProfiles.find(
      (rider) => rider.profileId === input.profileId,
    );
    if (existing) {
      existing.coverageZone = input.coverageZone;
      existing.isAvailable = input.isAvailable ?? true;
      existing.vehiclePlate = input.vehiclePlate;
      existing.updatedAt = now;
      return existing;
    }
    const rider: RiderProfile = {
      id: randomUUID(),
      profileId: input.profileId,
      coverageZone: input.coverageZone,
      isAvailable: input.isAvailable ?? true,
      vehiclePlate: input.vehiclePlate,
      createdAt: now,
      updatedAt: now,
    };
    this.riderProfiles.push(rider);
    return rider;
  }

  updateRiderVehiclePlate(
    id: string,
    vehiclePlate: string,
  ): RiderProfile | undefined {
    const rider = this.getRiderProfile(id);
    if (!rider) return undefined;
    rider.vehiclePlate = vehiclePlate;
    rider.updatedAt = nowIso();
    return rider;
  }

  updateRiderCoverageZone(
    id: string,
    coverageZone: string[],
  ): RiderProfile | undefined {
    const rider = this.riderProfiles.find((r) => r.id === id);
    if (!rider) return undefined;
    rider.coverageZone = coverageZone;
    rider.updatedAt = nowIso();
    return rider;
  }

  updateRiderAvailability(
    id: string,
    isAvailable: boolean,
  ): RiderProfile | undefined {
    const rider = this.riderProfiles.find((r) => r.id === id);
    if (!rider) return undefined;
    const now = nowIso();
    rider.isAvailable = isAvailable;
    rider.availabilityUpdatedAt = now;
    rider.updatedAt = now;
    return rider;
  }

  listAddresses(profileId: string): Address[] {
    return this.addresses.filter((address) => address.profileId === profileId);
  }

  getAddress(id: string): Address | undefined {
    return this.addresses.find((address) => address.id === id);
  }

  createAddress(input: Omit<Address, 'id' | 'createdAt'>): Address {
    const address = { id: randomUUID(), createdAt: nowIso(), ...input };
    this.addresses.push(address);
    return address;
  }

  saveAddress(address: Address): Address {
    const index = this.addresses.findIndex((item) => item.id === address.id);
    if (index >= 0) {
      this.addresses[index] = address;
    } else {
      this.addresses.push(address);
    }
    return address;
  }

  deleteAddress(id: string): boolean {
    const currentLength = this.addresses.length;
    this.addresses = this.addresses.filter((address) => address.id !== id);
    return this.addresses.length !== currentLength;
  }

  listOrders(): Order[] {
    return [...this.orders];
  }

  getOrder(id: string): Order | undefined {
    return this.orders.find((order) => order.id === id);
  }

  createOrder(input: Omit<Order, 'id' | 'createdAt' | 'updatedAt'>): Order {
    const createdAt = nowIso();
    const order: Order = {
      id: randomUUID(),
      createdAt,
      updatedAt: createdAt,
      ...input,
    };
    this.orders.push(order);
    return order;
  }

  saveOrder(order: Order): Order {
    const index = this.orders.findIndex((item) => item.id === order.id);
    if (index >= 0) {
      this.orders[index] = order;
    } else {
      this.orders.push(order);
    }
    return order;
  }

  addOrderHistory(
    input: Omit<OrderStatusHistory, 'id' | 'createdAt'>,
  ): OrderStatusHistory {
    const history = { id: randomUUID(), createdAt: nowIso(), ...input };
    this.orderStatusHistory.push(history);
    return history;
  }

  listOrderHistory(orderId: string): OrderStatusHistory[] {
    return this.orderStatusHistory.filter((item) => item.orderId === orderId);
  }

  listAllOrderHistory(): OrderStatusHistory[] {
    return [...this.orderStatusHistory];
  }

  createStop(input: Omit<Stop, 'id' | 'createdAt'>): Stop {
    const stop = { id: randomUUID(), createdAt: nowIso(), ...input };
    this.stops.push(stop);
    return stop;
  }

  saveStop(stop: Stop): Stop {
    const index = this.stops.findIndex((item) => item.id === stop.id);
    if (index >= 0) {
      this.stops[index] = stop;
    } else {
      this.stops.push(stop);
    }
    return stop;
  }

  getStop(id: string): Stop | undefined {
    return this.stops.find((stop) => stop.id === id);
  }

  listStops(): Stop[] {
    return [...this.stops];
  }

  createBatch(input: Omit<Batch, 'id' | 'createdAt' | 'updatedAt'>): Batch {
    const createdAt = nowIso();
    const batch = {
      id: randomUUID(),
      createdAt,
      updatedAt: createdAt,
      ...input,
    };
    this.batches.push(batch);
    return batch;
  }

  saveBatch(batch: Batch): Batch {
    batch.updatedAt = nowIso();
    const index = this.batches.findIndex((item) => item.id === batch.id);
    if (index >= 0) {
      this.batches[index] = batch;
    } else {
      this.batches.push(batch);
    }
    return batch;
  }

  getBatch(id: string): Batch | undefined {
    return this.batches.find((batch) => batch.id === id);
  }

  listBatches(): Batch[] {
    return [...this.batches];
  }

  deleteBatch(id: string): boolean {
    const currentLength = this.batches.length;
    this.batches = this.batches.filter((batch) => batch.id !== id);
    return this.batches.length !== currentLength;
  }

  addNotification(
    input: Omit<NotificationRecord, 'id' | 'createdAt' | 'isRead'> &
      Pick<NotificationRecord, 'isPersistentAlert'>,
  ): NotificationRecord {
    const notification = {
      id: randomUUID(),
      isRead: false,
      createdAt: nowIso(),
      ...input,
    };
    this.notifications.push(notification);
    return notification;
  }

  listNotifications(
    profileId: string,
    options?: { limit?: number; offset?: number },
  ): NotificationRecord[] {
    const items = this.notifications.filter(
      (notification) => notification.recipientId === profileId,
    );
    if (!options) {
      return items;
    }
    const sorted = [...items].sort((a, b) =>
      b.createdAt.localeCompare(a.createdAt),
    );
    const offset = options.offset ?? 0;
    return options.limit === undefined
      ? sorted.slice(offset)
      : sorted.slice(offset, offset + options.limit);
  }

  deleteNotification(profileId: string, id: string): boolean {
    const index = this.notifications.findIndex(
      (item) => item.id === id && item.recipientId === profileId,
    );
    if (index === -1) {
      return false;
    }
    this.notifications.splice(index, 1);
    return true;
  }

  deleteAllNotifications(profileId: string): number {
    const before = this.notifications.length;
    this.notifications = this.notifications.filter(
      (notification) => notification.recipientId !== profileId,
    );
    return before - this.notifications.length;
  }

  markNotificationRead(
    id: string,
    recipientId?: string,
  ): NotificationRecord | undefined {
    const notification = this.notifications.find((item) => item.id === id);
    // When a recipient is supplied, only the owner may mark it read.
    if (
      !notification ||
      (recipientId !== undefined && notification.recipientId !== recipientId)
    ) {
      return undefined;
    }
    notification.isRead = true;
    return notification;
  }

  getNotificationPreferences(profileId: string): NotificationPreferences {
    const stored = this.notificationPreferences.get(profileId);
    return mergeNotificationPreferences(stored);
  }

  setNotificationPreferences(
    profileId: string,
    patch: Partial<
      Record<NotificationCategory, Partial<NotificationChannelPrefs>>
    >,
  ): NotificationPreferences {
    const current = this.getNotificationPreferences(profileId);
    const next: NotificationPreferences = { ...current };
    for (const category of NOTIFICATION_CATEGORIES) {
      const update = patch[category];
      if (update) {
        next[category] = { ...current[category] };
        for (const channel of ['inApp', 'push', 'email'] as const) {
          if (update[channel] !== undefined) {
            next[category][channel] = update[channel];
          }
        }
      }
    }
    this.notificationPreferences.set(profileId, next);
    // Write-through to the persistence backend (no-op in memory mode) so the
    // toggles survive a restart.
    this.notificationPreferencesPersistence?.(profileId, next);
    return next;
  }

  /**
   * Rebuild the preference cache from the database. Same reasoning as
   * [[rehydrateSystemConfigFrom]]: a preference row created inside a
   * simulation window is gone after a rollback, and merging would keep it.
   */
  rehydrateNotificationPreferencesFrom(
    entries: Record<string, NotificationPreferences>,
  ): void {
    this.notificationPreferences.clear();
    this.hydrateNotificationPreferences(entries);
  }

  hydrateNotificationPreferences(
    entries: Record<string, NotificationPreferences>,
  ): void {
    for (const [profileId, preferences] of Object.entries(entries)) {
      if (preferences) {
        this.notificationPreferences.set(
          profileId,
          mergeNotificationPreferences(preferences),
        );
      }
    }
  }

  /**
   * Attach a write-through sink so every setNotificationPreferences also
   * persists. Kept as a delegate (not a repository dependency) to avoid a
   * circular module import, matching setConfigPersistenceDelegate.
   */
  setNotificationPreferencesPersistenceDelegate(
    delegate: (profileId: string, preferences: NotificationPreferences) => void,
  ): void {
    this.notificationPreferencesPersistence = delegate;
  }

  markAllNotificationsRead(profileId: string): number {
    let count = 0;
    for (const notification of this.notifications) {
      if (notification.recipientId === profileId && !notification.isRead) {
        notification.isRead = true;
        count += 1;
      }
    }
    return count;
  }

  createProofOfDelivery(
    input: Omit<ProofOfDelivery, 'id' | 'createdAt'>,
  ): ProofOfDelivery {
    const pod = { id: randomUUID(), createdAt: nowIso(), ...input };
    this.proofOfDelivery.push(pod);
    return pod;
  }

  getProofOfDeliveryForOrder(orderId: string): ProofOfDelivery | undefined {
    return this.proofOfDelivery.find((pod) => pod.orderId === orderId);
  }

  listProofOfDelivery(): ProofOfDelivery[] {
    return this.proofOfDelivery;
  }

  createProofOfPickup(
    input: Omit<ProofOfPickup, 'id' | 'createdAt'>,
  ): ProofOfPickup {
    const pop = { id: randomUUID(), createdAt: nowIso(), ...input };
    this.proofOfPickup.push(pop);
    return pop;
  }

  getProofOfPickupForOrder(orderId: string): ProofOfPickup | undefined {
    return this.proofOfPickup.find((pop) => pop.orderId === orderId);
  }

  listProofOfPickup(): ProofOfPickup[] {
    return [...this.proofOfPickup];
  }

  createRating(input: Omit<Rating, 'id' | 'createdAt'>): Rating {
    const rating = { id: randomUUID(), createdAt: nowIso(), ...input };
    this.ratings.push(rating);
    return rating;
  }

  getRatingForOrder(orderId: string): Rating | undefined {
    return this.ratings.find((rating) => rating.orderId === orderId);
  }

  listRatingsForRider(riderId: string): Rating[] {
    return this.ratings.filter((rating) => rating.riderId === riderId);
  }

  addAiTrainingData(
    input: Omit<AiTrainingData, 'id' | 'createdAt'>,
  ): AiTrainingData {
    const entry = { id: randomUUID(), createdAt: nowIso(), ...input };
    this.aiTrainingData.push(entry);
    return entry;
  }

  listAiTrainingData(): AiTrainingData[] {
    return [...this.aiTrainingData];
  }

  /** @returns how many rows were removed. */
  removeAiTrainingDataByOrderIdPrefix(prefix: string): number {
    const before = this.aiTrainingData.length;
    this.aiTrainingData = this.aiTrainingData.filter(
      (row) => !row.orderId.startsWith(prefix),
    );
    return before - this.aiTrainingData.length;
  }

  getSystemConfig<T>(key: string, fallback: T): T {
    return (this.systemConfig[key] as T | undefined) ?? fallback;
  }

  /**
   * Merge persisted config (from the DB) over the seeded in-memory defaults on
   * boot. DB values win; keys absent from the DB keep their default.
   */
  hydrateSystemConfig(entries: Record<string, unknown>): void {
    for (const [key, value] of Object.entries(entries)) {
      if (value !== undefined) {
        this.systemConfig[key] = value;
      }
    }
  }

  /**
   * Rebuild the config cache from the database, dropping keys the database no
   * longer has.
   *
   * [[hydrateSystemConfig]] only merges, which is right at boot and wrong
   * after a simulation rollback: a key the window *created* is gone from the
   * database afterwards, and a merge would leave the cache holding the value
   * the rollback just undid. The simulated clock offset is exactly that case —
   * the row is deleted, but the process keeps reading the moved clock out of
   * memory until it restarts.
   */
  rehydrateSystemConfigFrom(entries: Record<string, unknown>): void {
    this.systemConfig = { ...this.systemConfigDefaults };
    this.hydrateSystemConfig(entries);
  }

  /**
   * Boot-time gate for anything that must not read or write config before the
   * database copy has been loaded. SystemConfigBootstrapService calls
   * `beginConfigHydration` from its constructor — constructors run before any
   * lifecycle hook — and `completeConfigHydration` once hydration and the
   * write-through delegate are in place. Callers that run before hydration
   * would otherwise see seeded defaults and have their writes dropped.
   *
   * In memory mode (and in unit tests) nothing arms the gate, so this resolves
   * immediately.
   */
  whenConfigReady(): Promise<void> {
    return this.configHydration?.promise ?? Promise.resolve();
  }

  beginConfigHydration(): void {
    if (this.configHydration) {
      return;
    }
    let resolve!: () => void;
    const promise = new Promise<void>((r) => {
      resolve = r;
    });
    this.configHydration = { promise, resolve };
  }

  completeConfigHydration(): void {
    this.configHydration?.resolve();
  }

  /**
   * Attach a write-through sink so every setSystemConfig also persists. Kept as
   * a delegate (not a repository dependency) to avoid a circular module import.
   */
  setConfigPersistenceDelegate(
    delegate: (key: string, value: unknown) => void,
  ): void {
    this.configPersistence = delegate;
  }

  /**
   * Counts only the orders that still hold a slot on the date — the same rule
   * the Postgres repository applies — so a cancellation gives its slot back
   * instead of shrinking the day forever (F41).
   */
  countOrdersForDeliveryDate(date: string): number {
    return this.orders.filter(
      (order) =>
        order.preferredDeliveryDate === date &&
        consumesDeliveryCapacity(order.currentStatus),
    ).length;
  }

  /**
   * Allocates the next reference sequence for a day. Monotonic and never
   * reused, matching the Postgres counter — memory mode is single-process so
   * the map increment is already atomic.
   */
  nextReferenceSequence(dateKey: string): number {
    const next = (this.referenceSequences.get(dateKey) ?? 0) + 1;
    this.referenceSequences.set(dateKey, next);
    return next;
  }

  transitionOrder(
    orderId: string,
    status: OrderStatus,
    changedBy?: string,
    remarks?: string,
  ): Order | undefined {
    const order = this.getOrder(orderId);
    if (!order) {
      return undefined;
    }

    const fromStatus = order.currentStatus;
    order.currentStatus = status;
    order.updatedAt = nowIso();
    this.saveOrder(order);
    this.addOrderHistory({
      orderId,
      fromStatus,
      toStatus: status,
      changedBy,
      remarks,
    });
    return order;
  }

  addRiderLocation(
    input: Omit<RiderLocation, 'id' | 'createdAt'>,
  ): RiderLocation {
    const location = { id: randomUUID(), createdAt: nowIso(), ...input };
    this.riderLocations.push(location);
    return location;
  }

  getLatestRiderLocation(riderId: string): RiderLocation | undefined {
    return this.riderLocations
      .filter((loc) => loc.riderId === riderId)
      .sort((a, b) => b.recordedAt.localeCompare(a.recordedAt))[0];
  }

  listRiderLocations(riderId: string): RiderLocation[] {
    return this.riderLocations.filter((loc) => loc.riderId === riderId);
  }

  /** Drops old GPS rows but always keeps each rider's most recent fix. */
  pruneRiderLocations(cutoffIso: string): number {
    const latestIds = new Set<string>();
    const riderIds = new Set(this.riderLocations.map((loc) => loc.riderId));
    for (const riderId of riderIds) {
      const latest = this.getLatestRiderLocation(riderId);
      if (latest) {
        latestIds.add(latest.id);
      }
    }
    const before = this.riderLocations.length;
    this.riderLocations = this.riderLocations.filter(
      (location) =>
        location.recordedAt >= cutoffIso || latestIds.has(location.id),
    );
    return before - this.riderLocations.length;
  }

  upsertDeviceToken(
    input: Omit<DeviceToken, 'id' | 'createdAt' | 'updatedAt'>,
  ): DeviceToken {
    const existing = this.deviceTokens.find(
      (dt) =>
        dt.profileId === input.profileId && dt.platform === input.platform,
    );
    if (existing) {
      existing.token = input.token;
      existing.updatedAt = nowIso();
      return existing;
    }
    const now = nowIso();
    const dt: DeviceToken = {
      id: randomUUID(),
      createdAt: now,
      updatedAt: now,
      ...input,
    };
    this.deviceTokens.push(dt);
    return dt;
  }

  createRemittance(input: Omit<Remittance, 'id' | 'createdAt'>): Remittance {
    const record: Remittance = {
      id: randomUUID(),
      createdAt: nowIso(),
      ...input,
    };
    this.remittances.push(record);
    return record;
  }

  listRemittances(): Remittance[] {
    return this.remittances;
  }

  listRemittancesForRider(riderId: string): Remittance[] {
    return this.remittances.filter((item) => item.riderId === riderId);
  }

  getDeviceTokensForProfile(profileId: string): DeviceToken[] {
    return this.deviceTokens.filter((dt) => dt.profileId === profileId);
  }

  /** Memory mode has no is_active: a retired token is removed outright. */
  countDeviceTokens(): number {
    return this.deviceTokens.length;
  }

  /** Drops a token FCM reported as unreachable; memory mode has no is_active. */
  deactivateDeviceToken(token: string): void {
    this.deviceTokens = this.deviceTokens.filter((dt) => dt.token !== token);
  }

  /** Memory mode has no is_active: other profiles' copies are removed. */
  deactivateDeviceTokenForOtherProfiles(
    token: string,
    ownerProfileId: string,
  ): void {
    this.deviceTokens = this.deviceTokens.filter(
      (dt) => dt.token !== token || dt.profileId === ownerProfileId,
    );
  }

  /** Memory mode has no is_active: the caller's copy is removed. */
  deactivateDeviceTokenForProfile(profileId: string, token: string): void {
    this.deviceTokens = this.deviceTokens.filter(
      (dt) => dt.token !== token || dt.profileId !== profileId,
    );
  }

  setSystemConfig(key: string, value: unknown): void {
    this.systemConfig[key] = value;
    // Write-through to the persistence backend (no-op in memory mode).
    this.configPersistence?.(key, value);
  }

  resetTestRun(testRunId?: string) {
    const matches = <T extends { testRunId?: string }>(item: T) =>
      testRunId ? item.testRunId === testRunId : item.testRunId != null;
    const countMatching = <T extends { testRunId?: string }>(items: T[]) =>
      items.filter(matches).length;

    const testProfileIds = new Set(
      this.profiles.filter(matches).map((profile) => profile.id),
    );

    const counts = {
      aiTrainingData: countMatching(this.aiTrainingData),
      proofOfDelivery: countMatching(this.proofOfDelivery),
      proofOfPickup: countMatching(this.proofOfPickup),
      ratings: countMatching(this.ratings),
      orderStatusHistory: countMatching(this.orderStatusHistory),
      notifications: countMatching(this.notifications),
      riderLocations: countMatching(this.riderLocations),
      deviceTokens: countMatching(this.deviceTokens),
      stops: countMatching(this.stops),
      batches: countMatching(this.batches),
      orders: countMatching(this.orders),
      profiles: countMatching(this.profiles),
    };

    this.aiTrainingData = this.aiTrainingData.filter(
      (entry) => !matches(entry),
    );
    this.proofOfDelivery = this.proofOfDelivery.filter(
      (entry) => !matches(entry),
    );
    this.proofOfPickup = this.proofOfPickup.filter((entry) => !matches(entry));
    this.ratings = this.ratings.filter((entry) => !matches(entry));
    this.orderStatusHistory = this.orderStatusHistory.filter(
      (entry) => !matches(entry),
    );
    this.notifications = this.notifications.filter((entry) => !matches(entry));
    this.riderLocations = this.riderLocations.filter(
      (entry) => !matches(entry),
    );
    this.deviceTokens = this.deviceTokens.filter((entry) => !matches(entry));
    this.stops = this.stops.filter((entry) => !matches(entry));
    this.batches = this.batches.filter((entry) => !matches(entry));
    const removedOrderIds = new Set(
      this.orders.filter(matches).map((order) => order.id),
    );
    this.encryptedArchives = this.encryptedArchives.filter(
      (entry) => !removedOrderIds.has(entry.orderId),
    );
    this.archiveUnlocks = this.archiveUnlocks.filter(
      (unlock) =>
        !removedOrderIds.has(unlock.orderId) &&
        !testProfileIds.has(unlock.adminId),
    );
    this.orders = this.orders.filter((entry) => !matches(entry));
    this.deletionRequests = this.deletionRequests.filter(
      (request) => !testProfileIds.has(request.profileId),
    );
    this.profiles = this.profiles.filter((profile) => !matches(profile));
    this.riderProfiles = this.riderProfiles.filter(
      (profile) => !testProfileIds.has(profile.profileId),
    );
    this.addresses = this.addresses.filter(
      (address) => !testProfileIds.has(address.profileId),
    );
    this.inviteLinks = this.inviteLinks.filter(
      (invite) =>
        !testProfileIds.has(invite.createdBy) &&
        !testProfileIds.has(invite.usedBy ?? ''),
    );
    this.sessions = this.sessions.filter(
      (session) => !testProfileIds.has(session.profileId),
    );

    return counts;
  }

  retentionNotification(cutoff: string, limit?: number): number {
    const expired = this.notifications.filter(
      (row) => new Date(row.createdAt).getTime() < new Date(cutoff).getTime(),
    );
    if (limit === undefined) return expired.length;
    const ids = new Set(
      expired.slice(0, Math.min(limit, 500)).map((row) => row.id),
    );
    this.notifications = this.notifications.filter((row) => !ids.has(row.id));
    return ids.size;
  }

  retentionAuthCode(cutoff: string, limit?: number): number {
    const expired = this.authCodes.filter(
      (row) => new Date(row.expiresAt).getTime() < new Date(cutoff).getTime(),
    );
    if (limit === undefined) return expired.length;
    const ids = new Set(
      expired.slice(0, Math.min(limit, 500)).map((row) => row.id),
    );
    this.authCodes = this.authCodes.filter((row) => !ids.has(row.id));
    return ids.size;
  }

  retentionDeviceToken(cutoff: string, limit?: number): number {
    const expired = this.deviceTokens.filter(
      (row) => new Date(row.updatedAt).getTime() < new Date(cutoff).getTime(),
    );
    if (limit === undefined) return expired.length;
    const ids = new Set(
      expired.slice(0, Math.min(limit, 500)).map((row) => row.id),
    );
    this.deviceTokens = this.deviceTokens.filter((row) => !ids.has(row.id));
    return ids.size;
  }

  retentionProofOfDeliveryBatch(
    cutoff: string,
    after: string,
  ): ProofOfDelivery[] {
    return this.proofOfDelivery
      .filter(
        (row) =>
          new Date(row.createdAt).getTime() < new Date(cutoff).getTime() &&
          (row.photoPath || row.signaturePath) &&
          row.id > after,
      )
      .sort((a, b) => a.id.localeCompare(b.id))
      .slice(0, 50)
      .map((row) => ({ ...row }));
  }

  retentionProofOfDeliveryCount(cutoff: string): number {
    return this.proofOfDelivery.filter(
      (row) =>
        new Date(row.createdAt).getTime() < new Date(cutoff).getTime() &&
        (row.photoPath || row.signaturePath),
    ).length;
  }

  retentionProofOfDeliveryClear(
    id: string,
    photo?: string,
    signature?: string,
  ): boolean {
    const row = this.proofOfDelivery.find((row) => row.id === id);
    if (!row) return false;
    let changed = false;
    if (photo !== undefined && row.photoPath === photo) {
      row.photoPath = '';
      changed = true;
    }
    if (signature !== undefined && row.signaturePath === signature) {
      row.signaturePath = '';
      changed = true;
    }
    if (changed) {
      row.remarks = undefined;
      row.latitude = undefined;
      row.longitude = undefined;
    }
    return changed;
  }
  retentionProofOfDeliveryRemarks(ids: string[]): void {
    this.proofOfDelivery
      .filter((row) => ids.includes(row.orderId))
      .forEach((row) => (row.remarks = undefined));
  }

  retentionProofOfPickupBatch(cutoff: string, after: string): ProofOfPickup[] {
    return this.proofOfPickup
      .filter(
        (row) =>
          new Date(row.createdAt).getTime() < new Date(cutoff).getTime() &&
          row.photoPath &&
          row.id > after,
      )
      .sort((a, b) => a.id.localeCompare(b.id))
      .slice(0, 50)
      .map((row) => ({ ...row }));
  }

  retentionProofOfPickupCount(cutoff: string): number {
    return this.proofOfPickup.filter(
      (row) =>
        new Date(row.createdAt).getTime() < new Date(cutoff).getTime() &&
        row.photoPath,
    ).length;
  }

  retentionProofOfPickupClear(id: string, photo?: string): boolean {
    const row = this.proofOfPickup.find((row) => row.id === id);
    if (!row) return false;
    let changed = false;
    if (photo !== undefined && row.photoPath === photo) {
      row.photoPath = '';
      changed = true;
    }

    if (changed) {
      row.remarks = undefined;
      row.latitude = undefined;
      row.longitude = undefined;
    }
    return changed;
  }
  retentionProofOfPickupRemarks(ids: string[]): void {
    this.proofOfPickup
      .filter((row) => ids.includes(row.orderId))
      .forEach((row) => (row.remarks = undefined));
  }

  retentionOrders(cutoff: string): Order[] {
    return this.orders.filter(
      (row) =>
        !row.anonymizedAt &&
        new Date(row.createdAt).getTime() < new Date(cutoff).getTime() &&
        ['delivered', 'cancelled', 'returned_to_sender'].includes(
          row.currentStatus,
        ),
    );
  }

  anonymizeOrders(ids: string[], at: string): number {
    const rows = this.orders.filter(
      (row) => ids.includes(row.id) && !row.anonymizedAt,
    );
    for (const row of rows) {
      row.recipientName =
        row.pickupAddress =
        row.dropoffAddress =
        row.itemDescription =
          'Anonymized';
      row.recipientContact = '';
      row.handlingNotes = row.cancellationReason = row.recipientId = undefined;
      row.pickupLatitude = Math.round(row.pickupLatitude * 100) / 100;
      row.pickupLongitude = Math.round(row.pickupLongitude * 100) / 100;
      row.dropoffLatitude = Math.round(row.dropoffLatitude * 100) / 100;
      row.dropoffLongitude = Math.round(row.dropoffLongitude * 100) / 100;
      row.anonymizedAt = at;
    }
    return rows.length;
  }

  anonymizeStopsForRetention(ids: string[]): void {
    this.stops
      .filter((row) => ids.includes(row.orderId))
      .forEach((row) => {
        row.contactName = row.address = 'Anonymized';
        row.contactNumber = '';
        row.riderRemarks = undefined;
        row.latitude = Math.round(row.latitude * 100) / 100;
        row.longitude = Math.round(row.longitude * 100) / 100;
      });
  }

  clearHistoryRemarksForRetention(ids: string[]): void {
    this.orderStatusHistory
      .filter((row) => ids.includes(row.orderId))
      .forEach((row) => {
        row.remarks = undefined;
      });
  }
  retentionOrderPhotos(after: string): Order[] {
    return this.orders
      .filter((row) => row.anonymizedAt && row.itemPhotoPath && row.id > after)
      .sort((a, b) => a.id.localeCompare(b.id))
      .slice(0, 50)
      .map((row) => ({ ...row }));
  }
  clearRetentionOrderPhoto(id: string, path: string): boolean {
    const row = this.orders.find(
      (row) => row.id === id && row.anonymizedAt && row.itemPhotoPath === path,
    );
    if (!row) return false;
    row.itemPhotoPath = '';
    return true;
  }
}
