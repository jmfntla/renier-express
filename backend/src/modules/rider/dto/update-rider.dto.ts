import { IntersectionType, PartialType, PickType } from '@nestjs/swagger';
import { RegisterDto } from '../../auth/dto/register.dto';
import { RiderVehicleDto } from './create-rider.dto';

export class UpdateRiderDto extends IntersectionType(
  PartialType(PickType(RegisterDto, ['fullName', 'contactNumber'] as const)),
  RiderVehicleDto,
) {}
