import { BadRequestException } from '@nestjs/common';
import { roundMoney } from '../../common/utils/money';
import { philippineDateKey } from '../../common/utils/philippine-time';
import { ReferenceCodeRepository } from '../../repositories/reference-code.repository';

/**
 * Shared by regular and intra-day bookings. Both draw from the same per-day
 * counter: when intra-day counted the day's orders instead, it handed out
 * numbers the counter would later issue again, and the next regular booking
 * died on orders_reference_code_key.
 */
export async function nextReferenceCode(
  referenceCodes: ReferenceCodeRepository,
  date: Date,
): Promise<string> {
  const dateToken = philippineDateKey(date).replace(/-/g, '');
  const sequence = await referenceCodes.nextSequence(dateToken);
  return `RE-${dateToken}-${String(sequence).padStart(4, '0')}`;
}

export function normalizePaymentOnDelivery(
  dto: { paymentOnDelivery?: boolean; codAmount?: number | null },
  deliveryFeeAmount: number,
) {
  const paymentOnDelivery = dto.paymentOnDelivery === true;
  const codAmount = dto.codAmount == null ? 0 : roundMoney(dto.codAmount);

  if (!paymentOnDelivery) {
    return {
      paymentOnDelivery: false,
      codAmount: undefined,
      deliveryFeeAmount,
      totalCollectionAmount: deliveryFeeAmount,
    };
  }

  if (codAmount <= 0) {
    throw new BadRequestException(
      'Enter the item amount to collect when payment on delivery is enabled',
    );
  }
  return {
    paymentOnDelivery: true,
    codAmount,
    deliveryFeeAmount,
    totalCollectionAmount: roundMoney(codAmount + deliveryFeeAmount),
  };
}
