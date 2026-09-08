import {
  BadRequestException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { ClockService } from '../../common/clock/clock.service';
import { OrderRepository } from '../../repositories/order.repository';
import { ProofOfPickupRepository } from '../../repositories/proof-of-pickup.repository';
import { RiderProfileRepository } from '../../repositories/rider-profile.repository';
import { StopRepository } from '../../repositories/stop.repository';
import { Profile } from '../../store/types';
import { StatusService } from '../status/status.service';
import { CreatePickupProofDto } from './dto/create-pickup-proof.dto';

@Injectable()
export class PickupProofService {
  constructor(
    private readonly clock: ClockService,
    private readonly orders: OrderRepository,
    private readonly riderProfiles: RiderProfileRepository,
    private readonly stops: StopRepository,
    private readonly pickupProofs: ProofOfPickupRepository,
    private readonly statusService: StatusService,
  ) {}

  async create(orderId: string, actor: Profile, dto: CreatePickupProofDto) {
    const rider = await this.riderProfiles.getByProfileId(actor.id);
    if (!rider) {
      throw new NotFoundException('Rider profile not found');
    }

    const order = await this.orders.getById(orderId);
    if (!order) {
      throw new NotFoundException('Order not found');
    }

    const stop = await this.stops.getById(dto.stopId);
    if (!stop || stop.orderId !== orderId || stop.type !== 'pickup') {
      throw new NotFoundException('Pickup stop not found');
    }

    const photoPath = dto.photoPath ?? dto.photoUrl;
    if (!photoPath) {
      throw new BadRequestException('Pickup proof photo is required');
    }

    // Proof of pickup is captured while the order is "out for pickup".
    // If proof already exists and the order has moved past that step, the
    // submission is a duplicate/retry that has already taken effect.
    const existingProof = await this.pickupProofs.getForOrder(orderId);
    if (existingProof && order.currentStatus !== 'out_for_pickup') {
      return { proof: existingProof, order };
    }
    const proof =
      existingProof ??
      (await this.pickupProofs.create({
        orderId,
        stopId: dto.stopId,
        riderId: rider.id,
        photoPath,
        remarks: dto.remarks,
        capturedAt: this.clock.now().toISOString(),
        latitude: dto.latitude,
        longitude: dto.longitude,
      }));

    const updatedOrder = await this.statusService.update(orderId, actor, {
      toStatus: 'picked_up',
      remarks: dto.remarks,
    });

    return { proof, order: updatedOrder };
  }
}
