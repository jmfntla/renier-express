import {
  BadRequestException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { assignNearestHub } from '../../common/utils/hub-assignment';
import { AppStore } from '../../store/app.store';
import { HubId, Profile } from '../../store/types';
import { NotificationService } from '../notification/notification.service';
import { CreateBookingDto } from './dto/create-booking.dto';

@Injectable()
export class BookingService {
  constructor(
    private readonly store: AppStore,
    private readonly configService: ConfigService,
    private readonly notificationService: NotificationService,
  ) {}

  private getHubCoordinates(): Record<HubId, { latitude: number; longitude: number }> {
    return {
      bulacan: {
        latitude: Number(this.configService.get('HUB_BULACAN_LAT', '14.7946')),
        longitude: Number(this.configService.get('HUB_BULACAN_LNG', '120.8799')),
      },
      makati: {
        latitude: Number(this.configService.get('HUB_MAKATI_LAT', '14.5547')),
        longitude: Number(this.configService.get('HUB_MAKATI_LNG', '121.0244')),
      },
    };
  }

  private validateBookingDates(pickupDate: string, deliveryDate: string): void {
    const today = new Date();
    today.setHours(0, 0, 0, 0);
    const minimumPickupDate = new Date(today);
    minimumPickupDate.setDate(today.getDate() + 1);

    if (new Date(pickupDate) < minimumPickupDate) {
      throw new BadRequestException('Pickup date must be at least tomorrow');
    }

    if (new Date(deliveryDate) < new Date(pickupDate)) {
      throw new BadRequestException('Delivery date must be on or after pickup date');
    }
  }

  private requireApprovedMember(user: Profile): void {
    if (user.role !== 'member' || user.registrationStatus !== 'approved') {
      throw new BadRequestException('Only approved members can create bookings');
    }
  }

  listOwnBookings(user: Profile) {
    return this.store.listOrders().filter((order) => order.senderId === user.id);
  }

  getBooking(user: Profile, bookingId: string) {
    const order = this.store.getOrder(bookingId);
    if (!order) {
      throw new NotFoundException('Booking not found');
    }

    if (user.role === 'member' && order.senderId !== user.id) {
      throw new NotFoundException('Booking not found');
    }

    return {
      ...order,
      history: this.store.listOrderHistory(order.id),
      pickupStop: this.store
        .listStops()
        .find((stop) => stop.orderId === order.id && stop.type === 'pickup'),
      deliveryStop: this.store
        .listStops()
        .find((stop) => stop.orderId === order.id && stop.type === 'delivery'),
      pod: this.store.getProofOfDeliveryForOrder(order.id),
    };
  }

  createBooking(user: Profile, dto: CreateBookingDto) {
    this.requireApprovedMember(user);
    this.validateBookingDates(dto.preferredPickupDate, dto.preferredDeliveryDate);

    const dailyCapacityLimit = this.store.getSystemConfig<number>('daily_capacity_limit', 150);
    if (this.store.countOrdersForDeliveryDate(dto.preferredDeliveryDate) >= dailyCapacityLimit) {
      throw new BadRequestException('Selected delivery date is at capacity');
    }

    const assignedHub = assignNearestHub(
      dto.dropoffLat,
      dto.dropoffLng,
      this.getHubCoordinates(),
    );
    const referenceCode = this.store.generateReferenceCode(new Date());

    const order = this.store.createOrder({
      referenceCode,
      senderId: user.id,
      recipientId: dto.recipientId,
      recipientName: dto.recipientName,
      recipientContact: dto.recipientContact,
      pickupAddress: dto.pickupAddress,
      pickupLatitude: dto.pickupLat,
      pickupLongitude: dto.pickupLng,
      dropoffAddress: dto.dropoffAddress,
      dropoffLatitude: dto.dropoffLat,
      dropoffLongitude: dto.dropoffLng,
      preferredPickupDate: dto.preferredPickupDate.slice(0, 10),
      preferredDeliveryDate: dto.preferredDeliveryDate.slice(0, 10),
      timeWindowPreference: dto.timeWindowPreference,
      itemDescription: dto.itemDescription,
      itemPhotoPath: dto.itemPhotoPath ?? dto.itemPhotoUrl,
      assignedHub,
      currentStatus: 'order_placed',
      failedAttemptCount: 0,
    });

    this.store.createStop({
      orderId: order.id,
      type: 'pickup',
      scheduledDate: order.preferredPickupDate,
      address: order.pickupAddress,
      latitude: order.pickupLatitude,
      longitude: order.pickupLongitude,
      contactName: user.fullName,
      contactNumber: user.contactNumber,
      assignedHub,
      isCompleted: false,
      timeWindowPreference: order.timeWindowPreference,
      isPriority: false,
    });

    this.store.createStop({
      orderId: order.id,
      type: 'delivery',
      scheduledDate: order.preferredDeliveryDate,
      address: order.dropoffAddress,
      latitude: order.dropoffLatitude,
      longitude: order.dropoffLongitude,
      contactName: order.recipientName,
      contactNumber: order.recipientContact,
      assignedHub,
      isCompleted: false,
      timeWindowPreference: order.timeWindowPreference,
      isPriority: false,
    });

    this.store.transitionOrder(order.id, 'confirmed', user.id, 'Booking confirmed');
    this.store.addAiTrainingData({
      orderId: order.id,
      bookingDate: order.preferredDeliveryDate,
      bookingCountForDate: this.store.countOrdersForDeliveryDate(order.preferredDeliveryDate),
    });

    const admin = this.store.listProfiles().find((profile) => profile.role === 'admin');
    if (admin) {
      this.notificationService.notify(
        admin.id,
        'New booking',
        `Booking ${order.referenceCode} was created by ${user.fullName}`,
        { orderId: order.id },
      );
    }
    this.notificationService.notify(
      user.id,
      'Booking confirmed',
      `Your booking ${order.referenceCode} is confirmed.`,
      { orderId: order.id },
    );

    return this.getBooking(user, order.id);
  }

  cancelBooking(user: Profile, bookingId: string) {
    const order = this.store.getOrder(bookingId);
    if (!order) {
      throw new NotFoundException('Booking not found');
    }

    if (user.role === 'member' && order.senderId !== user.id) {
      throw new NotFoundException('Booking not found');
    }

    if (!['order_placed', 'confirmed'].includes(order.currentStatus)) {
      throw new BadRequestException('Booking can no longer be cancelled');
    }

    order.currentStatus = 'cancelled';
    order.cancelledAt = new Date().toISOString();
    order.cancelledBy = user.id;
    this.store.saveOrder(order);
    this.store.addOrderHistory({
      orderId: order.id,
      fromStatus: 'confirmed',
      toStatus: 'cancelled',
      changedBy: user.id,
      remarks: 'Booking cancelled',
    });
    return order;
  }
}
