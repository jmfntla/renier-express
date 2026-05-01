import { Injectable } from '@nestjs/common';
import { randomUUID } from 'crypto';
import {
  Address,
  AiTrainingData,
  Batch,
  DeviceToken,
  InviteLink,
  NotificationRecord,
  Order,
  OrderStatus,
  OrderStatusHistory,
  Profile,
  ProofOfDelivery,
  RiderLocation,
  RiderProfile,
  Session,
  Stop,
} from './types';

function nowIso(): string {
  return new Date().toISOString();
}

@Injectable()
export class AppStore {
  private sessions: Session[] = [];
  private readonly seedProfileIds = new Set<string>();
  private profiles: Profile[] = [];
  private addresses: Address[] = [];
  private inviteLinks: InviteLink[] = [];
  private riderProfiles: RiderProfile[] = [];
  private orders: Order[] = [];
  private orderStatusHistory: OrderStatusHistory[] = [];
  private stops: Stop[] = [];
  private batches: Batch[] = [];
  private proofOfDelivery: ProofOfDelivery[] = [];
  private notifications: NotificationRecord[] = [];
  private aiTrainingData: AiTrainingData[] = [];
  private riderLocations: RiderLocation[] = [];
  private deviceTokens: DeviceToken[] = [];
  private systemConfig: Record<string, unknown> = {
    daily_cutoff_time: '20:00',
    max_stops_per_batch: 25,
    min_stops_per_batch: 2,
    dbscan_eps_km: 3,
    dbscan_min_samples: 2,
    max_failed_attempts: 3,
    intraday_max_delay_minutes: 30,
    daily_capacity_limit: 150,
    default_delivery_window_minutes: 60,
    ai_prophet_enabled: false,
    ai_xgboost_enabled: false,
  };

  constructor() {
    const createdAt = nowIso();
    const adminId = randomUUID();
    const riderId = randomUUID();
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
        createdAt,
        updatedAt: createdAt,
      },
      {
        id: riderId,
        authId: randomUUID(),
        role: 'rider',
        fullName: 'Rider User',
        contactNumber: '09170000002',
        email: 'rider@renierexpress.local',
        password: 'rider123',
        registrationStatus: 'approved',
        isActive: true,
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
        createdAt,
        updatedAt: createdAt,
      },
    ];
    for (const profile of this.profiles) {
      this.seedProfileIds.add(profile.id);
    }

    this.riderProfiles = [
      {
        id: randomUUID(),
        profileId: riderId,
        coverageZone: ['Metro Manila South'],
        isAvailable: true,
        vehiclePlate: 'ABC-1234',
        createdAt,
        updatedAt: createdAt,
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
    input: Omit<Profile, 'id' | 'authId' | 'createdAt' | 'updatedAt'>,
  ): Profile {
    const createdAt = nowIso();
    const profile: Profile = {
      id: randomUUID(),
      authId: randomUUID(),
      createdAt,
      updatedAt: createdAt,
      ...input,
    };
    this.profiles.push(profile);
    return profile;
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

  listRiderProfiles(): RiderProfile[] {
    return [...this.riderProfiles];
  }

  getRiderByProfileId(profileId: string): RiderProfile | undefined {
    return this.riderProfiles.find((rider) => rider.profileId === profileId);
  }

  getRiderProfile(id: string): RiderProfile | undefined {
    return this.riderProfiles.find((rider) => rider.id === id);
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

  listNotifications(profileId: string): NotificationRecord[] {
    return this.notifications.filter(
      (notification) => notification.recipientId === profileId,
    );
  }

  markNotificationRead(id: string): NotificationRecord | undefined {
    const notification = this.notifications.find((item) => item.id === id);
    if (notification) {
      notification.isRead = true;
    }
    return notification;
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

  getSystemConfig<T>(key: string, fallback: T): T {
    return (this.systemConfig[key] as T | undefined) ?? fallback;
  }

  countOrdersForDeliveryDate(date: string): number {
    return this.orders.filter((order) => order.preferredDeliveryDate === date)
      .length;
  }

  generateReferenceCode(date: Date): string {
    const dateToken = date.toISOString().slice(0, 10).replace(/-/g, '');
    const count = this.orders.filter((order) =>
      order.createdAt.startsWith(date.toISOString().slice(0, 10)),
    ).length;
    return `RE-${dateToken}-${String(count + 1).padStart(4, '0')}`;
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

  getDeviceTokensForProfile(profileId: string): DeviceToken[] {
    return this.deviceTokens.filter((dt) => dt.profileId === profileId);
  }

  setSystemConfig(key: string, value: unknown): void {
    this.systemConfig[key] = value;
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
    this.orders = this.orders.filter((entry) => !matches(entry));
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
}
