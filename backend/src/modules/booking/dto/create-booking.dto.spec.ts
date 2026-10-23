import { plainToInstance } from 'class-transformer';
import { validateSync } from 'class-validator';
import { CreateBookingDto } from './create-booking.dto';

/**
 * The DTO is where a hostile or careless payload stops. These cases are the
 * ones the mobile form also blocks -- asserted here because the form is one
 * client of this endpoint, not its gate, and `curl` skips every validator the
 * app runs.
 */
function failingFields(payload: Record<string, unknown>): string[] {
  const dto = plainToInstance(CreateBookingDto, payload);
  return validateSync(dto, { whitelist: true }).map((error) => error.property);
}

const validPayload = () => ({
  pickupAddress: '456 Taft Ave, Ermita, Manila',
  pickupLat: 14.5672,
  pickupLng: 120.9942,
  dropoffAddress: '789 EDSA, Quezon City',
  dropoffLat: 14.6349,
  dropoffLng: 121.0432,
  recipientName: 'Maria Santos',
  recipientContact: '09181234567',
  preferredPickupDate: '2026-05-05T08:00:00.000Z',
  preferredDeliveryDate: '2026-05-05T17:00:00.000Z',
  itemDescription: 'Documents and a laptop charger',
  itemLengthCm: 30,
  itemWidthCm: 20,
  itemHeightCm: 15,
  itemWeightKg: 1.5,
});

describe('CreateBookingDto', () => {
  it('accepts a well-formed booking', () => {
    expect(failingFields(validPayload())).toEqual([]);
  });

  it('rejects a contact number that is not a Philippine mobile', () => {
    for (const recipientContact of [
      'not a number',
      '0917123456',
      '091712345678',
      '19171234567',
      '+639171234567',
      '',
    ]) {
      expect(failingFields({ ...validPayload(), recipientContact })).toContain(
        'recipientContact',
      );
    }
  });

  it('rejects a recipient name that is not a name', () => {
    for (const recipientName of [
      '',
      '   ',
      'A',
      '<script>alert(1)</script>',
      'https://evil.test/x',
      // The mistake the two-letter rule exists for: a phone number typed into
      // the name box. Digits are allowed inside a name, so the pattern alone
      // would wave this through.
      '09171234567',
      '12345',
    ]) {
      expect(failingFields({ ...validPayload(), recipientName })).toContain(
        'recipientName',
      );
    }
  });

  it('accepts Filipino names with punctuation', () => {
    for (const recipientName of [
      "Ma. Cristina O'Brien-Santos",
      'Niña Reyes',
      'Jose P. Rizal',
    ]) {
      expect(failingFields({ ...validPayload(), recipientName })).toEqual([]);
    }
  });

  it('accepts the unit and branch numbers recipients are identified by', () => {
    // Banning digits outright looked stricter and only cost real recipients
    // their own names.
    for (const recipientName of [
      'Store 5',
      'Rm 302 Maria',
      'Fleet Recipient 12',
      'Juan Dela Cruz Jr.',
    ]) {
      expect(failingFields({ ...validPayload(), recipientName })).toEqual([]);
    }
  });

  it('trims before length-checking, so whitespace is not an address', () => {
    expect(
      failingFields({ ...validPayload(), pickupAddress: '     ' }),
    ).toContain('pickupAddress');
  });

  it('caps free text so nothing unbounded reaches the database', () => {
    expect(
      failingFields({ ...validPayload(), itemDescription: 'x'.repeat(501) }),
    ).toContain('itemDescription');
    expect(
      failingFields({ ...validPayload(), dropoffAddress: 'x'.repeat(251) }),
    ).toContain('dropoffAddress');
    expect(
      failingFields({ ...validPayload(), handlingNotes: 'x'.repeat(301) }),
    ).toContain('handlingNotes');
  });

  it('accepts a coordinate carrying floating-point noise', () => {
    // 14.847 + 0.001 is 14.847999999999999. Anything that computes or
    // interpolates a pin -- a map drag, a GPS fix -- produces coordinates
    // like this, and a maxDecimalPlaces cap rejected every one of them.
    expect(
      failingFields({
        ...validPayload(),
        pickupLat: 14.847 + 0.001,
        dropoffLng: 120.811 + 0.001,
      }),
    ).toEqual([]);
  });

  it('rejects coordinates that are not on the globe', () => {
    expect(failingFields({ ...validPayload(), pickupLat: 91 })).toContain(
      'pickupLat',
    );
    expect(failingFields({ ...validPayload(), dropoffLng: -181 })).toContain(
      'dropoffLng',
    );
  });

  it('rejects a COD amount that is negative or implausible', () => {
    expect(failingFields({ ...validPayload(), codAmount: -1 })).toContain(
      'codAmount',
    );
    expect(
      failingFields({ ...validPayload(), codAmount: 1_000_001 }),
    ).toContain('codAmount');
  });

  it('rejects parcel dimensions that are zero, negative, or impossible', () => {
    expect(failingFields({ ...validPayload(), itemLengthCm: 0 })).toContain(
      'itemLengthCm',
    );
    expect(failingFields({ ...validPayload(), itemWidthCm: -5 })).toContain(
      'itemWidthCm',
    );
    expect(failingFields({ ...validPayload(), itemHeightCm: 101 })).toContain(
      'itemHeightCm',
    );
    expect(failingFields({ ...validPayload(), itemWeightKg: 2.01 })).toContain(
      'itemWeightKg',
    );
  });

  it('accepts a declared parcel', () => {
    expect(
      failingFields({
        ...validPayload(),
        itemLengthCm: 30,
        itemWidthCm: 20,
        itemHeightCm: 15,
        itemWeightKg: 1.5,
        isFragile: true,
        isPerishable: false,
        keepUpright: true,
        handlingNotes: 'Glass inside',
      }),
    ).toEqual([]);
  });

  it('rejects an empty required measurement while leaving optional notes undeclared', () => {
    // Blank measurements must fail required validation, including form-encoded input.
    const dto = plainToInstance(CreateBookingDto, {
      ...validPayload(),
      itemLengthCm: '',
      handlingNotes: '   ',
    });

    expect(
      validateSync(dto, { whitelist: true }).map((e) => e.property),
    ).toContain('itemLengthCm');
    expect(dto.itemLengthCm).toBeUndefined();
    expect(dto.handlingNotes).toBeUndefined();
  });

  it('parses a numeric string, so a form-encoded client is not rejected', () => {
    const dto = plainToInstance(CreateBookingDto, {
      ...validPayload(),
      itemWeightKg: '1.5',
    });

    expect(validateSync(dto, { whitelist: true })).toEqual([]);
    expect(dto.itemWeightKg).toBe(1.5);
  });
});
