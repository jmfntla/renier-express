import { Injectable, NotFoundException } from '@nestjs/common';
import { AppStore } from '../../store/app.store';
import { Profile } from '../../store/types';
import { ProfileRepository } from '../../repositories/profile.repository';
import { AddressRepository } from '../../repositories/address.repository';
import { OrderRepository } from '../../repositories/order.repository';
import { NotificationRepository } from '../../repositories/notification.repository';
import { DeviceTokenRepository } from '../../repositories/device-token.repository';
import { DeletionRequestRepository } from '../../repositories/deletion-request.repository';
import { RiderProfileRepository } from '../../repositories/rider-profile.repository';
import { RemittanceRepository } from '../../repositories/remittance.repository';
import { RatingRepository } from '../../repositories/rating.repository';
import { StopRepository } from '../../repositories/stop.repository';
import { OrderStatusHistoryRepository } from '../../repositories/order-status-history.repository';
import { ProofOfDeliveryRepository } from '../../repositories/proof-of-delivery.repository';
import { ProofOfPickupRepository } from '../../repositories/proof-of-pickup.repository';

// Positive field lists are intentional: new internal fields must never become
// part of a personal export by accident. Null preserves undeclared fields.
function fields<T, K extends keyof T>(value: T, keys: readonly K[]) {
  return Object.fromEntries(keys.map((key) => [key, value[key] ?? null]));
}
const ratingFields = ['stars', 'comment', 'createdAt'] as const;

@Injectable()
export class DataExportService {
  constructor(
    private readonly store: AppStore,
    private readonly profiles: ProfileRepository,
    private readonly addresses: AddressRepository,
    private readonly orders: OrderRepository,
    private readonly notifications: NotificationRepository,
    private readonly devices: DeviceTokenRepository,
    private readonly deletions: DeletionRequestRepository,
    private readonly riders: RiderProfileRepository,
    private readonly remittances: RemittanceRepository,
    private readonly ratings: RatingRepository,
    private readonly stops: StopRepository,
    private readonly history: OrderStatusHistoryRepository,
    private readonly deliveries: ProofOfDeliveryRepository,
    private readonly pickups: ProofOfPickupRepository,
  ) {}

  async export(user: Profile) {
    const profile = await this.profiles.getById(user.id);
    if (!profile) {
      throw new NotFoundException('Profile not found');
    }
    const [addresses, orders, devices, deletions] = await Promise.all([
      this.addresses.listForProfile(user.id),
      this.orders.listForSender(user.id),
      this.devices.listAllForProfile(user.id),
      this.deletions.listForProfile(user.id),
    ]);
    const notifications = (await this.notifications.listForRecipient(user.id))
      .map((item) => fields(item, ['title', 'body', 'isRead', 'createdAt']));
    const bookings: Record<string, unknown>[] = [];
    for (let offset = 0; offset < orders.length; offset += 20) {
      const chunk = orders.slice(offset, offset + 20);
      bookings.push(...await Promise.all(chunk.map(async (order) => {
        const [history, delivery, pickup, rating] = await Promise.all([
          this.history.listForOrder(order.id),
          this.deliveries.getForOrder(order.id),
          this.pickups.getForOrder(order.id),
          this.ratings.getForOrder(order.id),
        ]);
        return {
          ...fields(order, [
            'referenceCode', 'createdAt', 'preferredDeliveryDate',
            'preferredPickupDate', 'timeWindowPreference', 'paymentOnDelivery',
            'cancelledAt',
            'pickupAddress', 'dropoffAddress', 'recipientName',
            'recipientContact', 'itemDescription', 'itemLengthCm', 'itemWidthCm',
            'itemHeightCm', 'itemWeightKg', 'isFragile', 'isPerishable',
            'keepUpright', 'handlingNotes', 'codAmount', 'deliveryFeeAmount',
            'totalCollectionAmount', 'paymentStatus', 'cancellationReason',
          ]),
          status: order.currentStatus,
          statusHistory: history.map((item) => fields(item, [
            'fromStatus', 'toStatus', 'remarks', 'createdAt',
          ])),
          proofOfDelivery: delivery ? {
            ...fields(delivery, [
              'capturedAt', 'amountCollected', 'paymentStatus', 'remarks',
            ]),
            hasPhoto: Boolean(delivery.photoPath),
            hasSignature: Boolean(delivery.signaturePath),
          } : null,
          proofOfPickup: pickup ? {
            ...fields(pickup, ['capturedAt', 'remarks']),
            hasPhoto: Boolean(pickup.photoPath),
          } : null,
          rating: rating ? fields(rating, ratingFields) : null,
        };
      })));
    }
    let rider: Record<string, unknown> | undefined;
    if (profile.role === 'rider') {
      const record = await this.riders.getByProfileId(user.id);
      const [stops, remittances, ratings] = record ? await Promise.all([
        this.stops.listCompletedForRider(record.id),
        this.remittances.listForRider(record.id),
        this.ratings.listForRider(record.id),
      ]) : [[], [], []];
      const hours = this.store.getSystemConfig('gps_retention_hours', 48);
      rider = {
        ...(record ? fields(record, [
          'vehiclePlate', 'coverageZone', 'isAvailable',
          'availabilityUpdatedAt', 'createdAt', 'updatedAt',
        ]) : {}),
        completedDeliveries: stops.filter((stop) =>
          stop.type === 'delivery').length,
        remittances: remittances.map((item) => ({
          amountPhp: item.amountPhp, recordedAt: item.remittedOn ?? item.createdAt,
          notes: item.note ?? null,
        })),
        ratingsReceived: ratings.map((item) => fields(item, ratingFields)),
        locationHistoryNote:
          `Location points are kept for ${hours} hours and are not included.`,
      };
    }
    return {
      exportedAt: new Date().toISOString(),
      format: 'renier-express-data-export/1',
      profile: {
        ...fields(profile, [
          'id', 'role', 'fullName', 'email', 'contactNumber',
          'registrationStatus', 'isActive', 'emailVerifiedAt', 'pendingEmail',
          'onboardingCompletedAt', 'termsVersionAccepted', 'termsAcceptedAt',
          'createdAt', 'updatedAt',
        ]),
        hasAvatar: Boolean(profile.avatarPath),
        hasIdPhoto: Boolean(profile.dcphIdPhotoPath),
      },
      addresses: addresses.map((address) => fields(address, [
        'id', 'profileId', 'label', 'formattedAddress', 'latitude', 'longitude',
        'placeId', 'notes', 'isDefault', 'personName', 'contactNumber',
        'addressType', 'createdAt',
      ])),
      bookings, notifications,
      notificationPreferences: this.store.getNotificationPreferences(user.id),
      devices: devices.map((device) => ({
        platform: device.platform, isActive: device.isActive !== false,
        updatedAt: device.updatedAt,
      })),
      deletionRequests: deletions.map((item) => fields(item, [
        'status', 'reason', 'requestedAt', 'decidedAt', 'decisionNote',
      ])),
      ...(rider ? { rider } : {}),
    };
  }
}
