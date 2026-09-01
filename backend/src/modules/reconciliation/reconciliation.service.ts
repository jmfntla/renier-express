import { Injectable, NotFoundException } from '@nestjs/common';
import { ProfileRepository } from '../../repositories/profile.repository';
import { ProofOfDeliveryRepository } from '../../repositories/proof-of-delivery.repository';
import { RemittanceRepository } from '../../repositories/remittance.repository';
import { RiderProfileRepository } from '../../repositories/rider-profile.repository';
import { OrderRepository } from '../../repositories/order.repository';
import { philippineDateKey } from '../../common/utils/philippine-time';
import { Profile } from '../../store/types';
import { NotificationService } from '../notification/notification.service';
import { RecordRemittanceDto } from './dto/record-remittance.dto';

export interface RiderCashPosition {
  riderProfileId: string;
  riderName: string;
  collectedPhp: number;
  remittedPhp: number;
  outstandingPhp: number;
}

/**
 * Answers the question the COD feature was built for but could never answer:
 * how much cash is each rider holding right now?
 *
 * Cash collected comes from proof-of-delivery, cash handed in comes from the
 * remittance ledger, and the difference is what is still outstanding. Before
 * this existed the collected amount was recorded and never compared to
 * anything.
 */
@Injectable()
export class ReconciliationService {
  constructor(
    private readonly pods: ProofOfDeliveryRepository,
    private readonly remittances: RemittanceRepository,
    private readonly riderProfiles: RiderProfileRepository,
    private readonly profiles: ProfileRepository,
    private readonly orders: OrderRepository,
    private readonly notificationService: NotificationService,
  ) {}

  private roundMoney(amount: number): number {
    return Math.round(amount * 100) / 100;
  }

  async cashPositions(): Promise<{
    positions: RiderCashPosition[];
    totalOutstandingPhp: number;
  }> {
    const [collected, remitted, riders, riderUsers] = await Promise.all([
      this.pods.collectedTotalsByRider(),
      this.remittances.totalsByRider(),
      this.riderProfiles.list(),
      this.profiles.listByRole('rider'),
    ]);

    const nameByProfileId = new Map(
      riderUsers.map((profile) => [profile.id, profile.fullName] as const),
    );

    const positions = riders
      .map((rider) => {
        const collectedPhp = this.roundMoney(collected[rider.id] ?? 0);
        const remittedPhp = this.roundMoney(remitted[rider.id] ?? 0);
        return {
          riderProfileId: rider.id,
          riderName: nameByProfileId.get(rider.profileId) ?? 'Unknown rider',
          collectedPhp,
          remittedPhp,
          outstandingPhp: this.roundMoney(collectedPhp - remittedPhp),
        };
      })
      .filter((position) => position.collectedPhp > 0 || position.remittedPhp > 0)
      .sort((left, right) => right.outstandingPhp - left.outstandingPhp);

    return {
      positions,
      totalOutstandingPhp: this.roundMoney(
        positions.reduce((sum, position) => sum + position.outstandingPhp, 0),
      ),
    };
  }

  /** Deliveries closed for less than the order was worth, with the stated reason. */
  async shortfalls() {
    const pods = await this.pods.listShortfalls();
    return Promise.all(
      pods.map(async (pod) => {
        const order = await this.orders.getById(pod.orderId);
        const expected = order?.totalCollectionAmount ?? 0;
        return {
          podId: pod.id,
          orderId: pod.orderId,
          referenceCode: order?.referenceCode ?? '',
          riderId: pod.riderId,
          expectedPhp: expected,
          collectedPhp: pod.amountCollected ?? 0,
          shortfallPhp: this.roundMoney(expected - (pod.amountCollected ?? 0)),
          reason: pod.collectionShortfallReason,
          capturedAt: pod.capturedAt,
        };
      }),
    );
  }

  async listRemittances(riderProfileId: string) {
    const rider = await this.riderProfiles.getById(riderProfileId);
    if (!rider) {
      throw new NotFoundException('Rider not found');
    }
    return this.remittances.listForRider(riderProfileId);
  }

  async recordRemittance(
    admin: Profile,
    riderProfileId: string,
    dto: RecordRemittanceDto,
  ) {
    const rider = await this.riderProfiles.getById(riderProfileId);
    if (!rider) {
      throw new NotFoundException('Rider not found');
    }

    const remittance = await this.remittances.create({
      riderId: riderProfileId,
      amountPhp: this.roundMoney(dto.amountPhp),
      remittedOn: dto.remittedOn ?? philippineDateKey(),
      recordedBy: admin.id,
      note: dto.note,
    });

    // The rider should see their balance move without having to ask.
    this.notificationService.notify(
      rider.profileId,
      'Cash remittance recorded',
      `PHP ${remittance.amountPhp.toFixed(2)} was recorded as handed in on ${remittance.remittedOn}.`,
      { remittanceId: remittance.id },
      false,
      'account',
    );

    return remittance;
  }
}
