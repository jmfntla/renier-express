import { Transform } from 'class-transformer';
import { Length } from 'class-validator';

export const ARCHIVE_REASON_MIN_LENGTH = 10;
export const ARCHIVE_REASON_MAX_LENGTH = 500;
export const ARCHIVE_REASON_MESSAGE =
  'Enter a reason of at least 10 characters.';

const trim = ({ value }: { value: unknown }) =>
  typeof value === 'string' ? value.trim() : value;

export class UnlockArchiveDto {
  // One decorator, so one message for every failure: Length also rejects a
  // missing or non-string value, and a second validator would repeat the text.
  @Transform(trim)
  @Length(ARCHIVE_REASON_MIN_LENGTH, ARCHIVE_REASON_MAX_LENGTH, {
    message: ARCHIVE_REASON_MESSAGE,
  })
  reason!: string;
}
