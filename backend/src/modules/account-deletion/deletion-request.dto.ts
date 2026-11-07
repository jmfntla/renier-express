import { Transform } from 'class-transformer';
import {
  IsIn,
  IsNotEmpty,
  IsOptional,
  IsString,
  MaxLength,
} from 'class-validator';
import { REJECTION_REASON_MAX_LENGTH } from '../../common/validation/input-rules';
const trim = ({ value }: { value: unknown }) =>
  typeof value === 'string' ? value.trim() : value;
export class CreateDeletionRequestDto {
  @IsString() @IsNotEmpty() currentPassword!: string;
  @IsOptional()
  @Transform(trim)
  @IsString()
  @MaxLength(REJECTION_REASON_MAX_LENGTH)
  reason?: string;
}
export class RejectDeletionRequestDto {
  @Transform(trim)
  @IsString()
  @IsNotEmpty()
  @MaxLength(REJECTION_REASON_MAX_LENGTH)
  reason!: string;
}
export class ListDeletionRequestsDto {
  @IsOptional()
  @IsIn(['pending', 'approved', 'rejected', 'cancelled'])
  status?: 'pending' | 'approved' | 'rejected' | 'cancelled';
}
