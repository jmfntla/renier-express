import { plainToInstance } from 'class-transformer';
import { validateSync } from 'class-validator';
import {
  REJECTION_REASON_MAX_LENGTH,
  REJECTION_REASON_REQUIRED_MESSAGE,
} from '../../../common/validation/input-rules';
import { RejectMemberDto } from './reject-member.dto';

function validate(payload: Record<string, unknown>) {
  const dto = plainToInstance(RejectMemberDto, payload);
  const errors = validateSync(dto, { whitelist: true });
  return { dto, errors };
}

describe('RejectMemberDto', () => {
  it('accepts a reason and trims it', () => {
    const { dto, errors } = validate({
      rejectionReason: '  ID photo is blurry  ',
    });
    expect(errors).toEqual([]);
    expect(dto.rejectionReason).toBe('ID photo is blurry');
  });

  it('requires a reason', () => {
    for (const payload of [
      {},
      { rejectionReason: '' },
      { rejectionReason: '   ' },
      { rejectionReason: null },
    ]) {
      const { errors } = validate(payload);
      expect(errors.map((error) => error.property)).toEqual([
        'rejectionReason',
      ]);
      expect(Object.values(errors[0].constraints ?? {})).toContain(
        REJECTION_REASON_REQUIRED_MESSAGE,
      );
    }
  });

  it('refuses a reason over the length cap', () => {
    const atCap = 'a'.repeat(REJECTION_REASON_MAX_LENGTH);
    expect(validate({ rejectionReason: atCap }).errors).toEqual([]);
    expect(
      validate({ rejectionReason: `${atCap}a` }).errors.map(
        (error) => error.property,
      ),
    ).toEqual(['rejectionReason']);
  });
});
