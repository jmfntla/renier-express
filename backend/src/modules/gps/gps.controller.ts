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
import {
  EXAMPLE_ENTITY_ID,
  parseEntityId,
} from '../../common/pipes/parse-entity-id.pipe';
import { GpsService } from './gps.service';
import { RecordLocationDto } from './dto/record-location.dto';

const riderIdParam = parseEntityId('That rider link is not valid.');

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
  @ApiParam({ name: 'riderId', example: EXAMPLE_ENTITY_ID })
  getLatest(@Param('riderId', riderIdParam) riderId: string) {
    return this.gpsService.getLatest(riderId);
  }
}
