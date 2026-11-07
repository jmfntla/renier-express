import { plainToInstance } from 'class-transformer';
import { validateSync } from 'class-validator';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import ts from 'typescript';
import { BookingController } from '../booking.controller';
import { CreateBookingDto } from './create-booking.dto';
import { CreateIntradayDto } from './create-intraday.dto';
import { ItemHandlingDto } from './item-handling.dto';

const parcel = {
  itemLengthCm: 30,
  itemWidthCm: 20,
  itemHeightCm: 15,
  itemWeightKg: 1.5,
};
const fields = Object.keys(parcel);

// Jest does not run the Swagger CLI plugin, which infers required from syntax.
it('declares every measurement as required for the Swagger CLI plugin', () => {
  const path = join(__dirname, 'item-handling.dto.ts');
  const source = ts.createSourceFile(
    path,
    readFileSync(path, 'utf8'),
    ts.ScriptTarget.Latest,
    true,
  );
  const dto = source.statements.find(
    (node): node is ts.ClassDeclaration =>
      ts.isClassDeclaration(node) && node.name?.text === 'ItemHandlingDto',
  );
  expect(dto).toBeDefined();
  for (const field of fields) {
    const property = dto!.members.find(
      (node): node is ts.PropertyDeclaration =>
        ts.isPropertyDeclaration(node) && node.name.getText(source) === field,
    );
    expect(property).toBeDefined();
    expect(property!.questionToken).toBeUndefined();
  }
});

// Filter to the inherited fields so the same contract is exercised on both
// endpoint DTOs, independently of their differing address/date field names.
function parcelErrors(dtoType: typeof ItemHandlingDto, payload: object) {
  return validateSync(plainToInstance(dtoType, payload), {
    whitelist: true,
  }).filter((error) => fields.includes(error.property));
}

describe.each([CreateBookingDto, CreateIntradayDto])(
  '%p parcel contract',
  (dtoType) => {
    it('requires every measurement, including null and blank input', () => {
      for (const field of fields) {
        for (const missing of [undefined, null, '', '   ']) {
          const errors = parcelErrors(dtoType, { ...parcel, [field]: missing });
          expect(errors.map((error) => error.property)).toContain(field);
          expect(
            errors.find((error) => error.property === field)?.constraints
              ?.isDefined,
          ).toMatch(/is required\./);
        }
      }
      expect(parcelErrors(dtoType, {})).toHaveLength(4);
    });

    it('accepts exactly 100 x 100 x 100 cm and 2 kg', () => {
      expect(
        parcelErrors(dtoType, {
          itemLengthCm: 100,
          itemWidthCm: 100,
          itemHeightCm: 100,
          itemWeightKg: 2,
        }),
      ).toEqual([]);
    });

    it('rejects 101 cm on any side and 2.01 kg', () => {
      for (const field of fields) {
        const errors = parcelErrors(dtoType, {
          ...parcel,
          [field]: field === 'itemWeightKg' ? 2.01 : 101,
        });
        expect(errors.map((error) => error.property)).toEqual([field]);
        expect(errors[0].constraints?.max).toBe(
          field === 'itemWeightKg'
            ? 'Weight can be at most 2 kg.'
            : 'Each side can be at most 100 cm.',
        );
      }
    });

    it('keeps minimums and measurement-specific decimal places', () => {
      for (const field of fields) {
        for (const invalid of [0, -1, 0.001, field === 'itemWeightKg' ? 1.2345 : 1.234, NaN, Infinity, 'junk']) {
          expect(
            parcelErrors(dtoType, { ...parcel, [field]: invalid }).map(
              (e) => e.property,
            ),
          ).toContain(field);
        }
      }
      expect(
        parcelErrors(dtoType, {
          itemLengthCm: 0.1,
          itemWidthCm: 0.1,
          itemHeightCm: 0.1,
          itemWeightKg: 0.01,
        }),
      ).toEqual([]);
      expect(
        parcelErrors(dtoType, { ...parcel, itemLengthCm: 0.09 }).map(
          (e) => e.property,
        ),
      ).toContain('itemLengthCm');
    });

    it('accepts gram precision and rejects excess precision or range', () => {
      expect(parcelErrors(dtoType, { ...parcel, itemWeightKg: 1.255 })).toEqual([]);
      for (const itemWeightKg of [1.2555, 2.001, 0.009]) {
        expect(parcelErrors(dtoType, { ...parcel, itemWeightKg }).map(e => e.property)).toContain('itemWeightKg');
      }
    });

    it('parses valid numeric strings', () => {
      expect(
        parcelErrors(dtoType, {
          itemLengthCm: '100',
          itemWidthCm: '20.25',
          itemHeightCm: '15',
          itemWeightKg: '2',
        }),
      ).toEqual([]);
    });
  },
);

it('admin creation uses the same validated DTO as member scheduled creation', () => {
  const adminParameters: unknown[] = Reflect.getMetadata(
    'design:paramtypes',
    BookingController.prototype,
    'createAdminBooking',
  ) as unknown[];
  expect(adminParameters[1]).toBe(CreateBookingDto);
});
