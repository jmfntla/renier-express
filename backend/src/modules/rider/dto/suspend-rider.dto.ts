import { ApiPropertyOptional } from '@nestjs/swagger';
import { IsBoolean, IsOptional } from 'class-validator';
import { VerifyUserDto } from '../../user/dto/verify-user.dto';

export class SuspendRiderDto extends VerifyUserDto {
  @ApiPropertyOptional({
    description:
      'Suspend even though an area would be left with no active rider. ' +
      'Without it such a suspension is refused with 409.',
  })
  @IsOptional()
  @IsBoolean()
  acknowledgeCoverageGap?: boolean;
}
