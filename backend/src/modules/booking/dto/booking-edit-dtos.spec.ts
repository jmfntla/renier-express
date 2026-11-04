import { plainToInstance } from 'class-transformer';
import { validate } from 'class-validator';
import { RescheduleBookingDto } from './reschedule-booking.dto';
import { UpdateBookingContactsDto } from './update-booking-contacts.dto';

describe('booking edit DTOs', () => {
  it.each(['pickupDate', 'deliveryDate', 'newDate'])(
    'validates optional ISO %s',
    async (field) => {
      expect(
        await validate(
          plainToInstance(RescheduleBookingDto, { [field]: '2027-01-20' }),
        ),
      ).toHaveLength(0);
      for (const value of ['bad-date', null, 123]) {
        expect(
          (
            await validate(
              plainToInstance(RescheduleBookingDto, { [field]: value }),
            )
          ).length,
        ).toBeGreaterThan(0);
      }
    },
  );
  it.each(['pickup', 'delivery'])(
    'validates and trims %s contacts like recipient fields',
    async (leg) => {
      const dto = plainToInstance(UpdateBookingContactsDto, {
        [`${leg}ContactName`]: ' Maria Santos ',
        [`${leg}ContactNumber`]: ' 09181234567 ',
      });
      expect(await validate(dto)).toHaveLength(0);
      expect(dto).toMatchObject({
        [`${leg}ContactName`]: 'Maria Santos',
        [`${leg}ContactNumber`]: '09181234567',
      });
      for (const value of ['', null, '1234', 'X', 'A'.repeat(101)]) {
        expect(
          (
            await validate(
              plainToInstance(UpdateBookingContactsDto, {
                [`${leg}ContactName`]: value,
              }),
            )
          ).length,
        ).toBeGreaterThan(0);
      }
      for (const value of ['', null, '1234', '091812345678']) {
        expect(
          (
            await validate(
              plainToInstance(UpdateBookingContactsDto, {
                [`${leg}ContactNumber`]: value,
              }),
            )
          ).length,
        ).toBeGreaterThan(0);
      }
    },
  );
});
