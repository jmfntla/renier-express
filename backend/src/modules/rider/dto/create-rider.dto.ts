import {
  ApiPropertyOptional,
  IntersectionType,
  PickType,
} from '@nestjs/swagger';
import { Transform } from 'class-transformer';
import { IsOptional, IsString } from 'class-validator';
import { RegisterDto } from '../../auth/dto/register.dto';
import { SetCoverageZoneDto } from './set-coverage-zone.dto';

export class RiderVehicleDto {
  @ApiPropertyOptional({ example: 'ABC 123' })
  @IsOptional()
  @IsString()
  @Transform(({ value }: { value: unknown }) =>
    typeof value === 'string' ? value.trim() : value,
  )
  vehiclePlate?: string;
}

export class CreateRiderDto extends IntersectionType(
  PickType(RegisterDto, ['email', 'fullName', 'contactNumber'] as const),
  SetCoverageZoneDto,
  RiderVehicleDto,
) {}
