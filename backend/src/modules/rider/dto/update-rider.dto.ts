import { IntersectionType, PartialType, PickType } from '@nestjs/swagger';
import { RegisterDto } from '../../auth/dto/register.dto';
import { RiderVehicleDto } from './create-rider.dto';
import { SetCoverageZoneDto } from './set-coverage-zone.dto';

export class UpdateRiderDto extends IntersectionType(
  PartialType(PickType(RegisterDto, ['fullName', 'contactNumber'] as const)),
  PartialType(SetCoverageZoneDto),
  RiderVehicleDto,
) {}
