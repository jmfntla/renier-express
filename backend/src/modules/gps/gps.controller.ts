import {
  Body,
  Controller,
  Get,
  Param,
  Post,
  Req,
  UseGuards,
} from '@nestjs/common';
import { ApiOperation, ApiParam, ApiTags } from '@nestjs/swagger';
import { Roles } from '../../common/decorators/roles.decorator';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { Profile } from '../../store/types';
import { GpsService } from './gps.service';
import { RecordLocationDto } from './dto/record-location.dto';

@ApiTags('GPS / Location')
@Controller('gps')
@UseGuards(AuthGuard, RolesGuard)
export class GpsController {
  constructor(private readonly gpsService: GpsService) {}

  @Post('location')
  @Roles('rider')
  @ApiOperation({ summary: 'Record rider GPS location' })
  recordLocation(
    @Body() dto: RecordLocationDto,
    @Req() request: { user: Profile },
  ) {
    return this.gpsService.recordLocation(request.user, dto);
  }

  @Get('rider/:riderId/latest')
  @Roles('admin')
  @ApiOperation({
    summary: "Get a rider's latest GPS location (admin fleet view)",
    description:
      'Admin-only. Customers track their own delivery through GET /bookings/:id/tracking, which resolves the rider from the booking instead of accepting an arbitrary rider id.',
  })
  @ApiParam({
    name: 'riderId',
    example: 'a1b2c3d4-e5f6-7890-abcd-ef1234567890',
  })
  getLatest(@Param('riderId') riderId: string) {
    return this.gpsService.getLatest(riderId);
  }
}
