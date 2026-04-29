import { Body, Controller, Get, Param, Post, Req, UseGuards } from '@nestjs/common';
import { Roles } from '../../common/decorators/roles.decorator';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { Profile } from '../../store/types';
import { GpsService } from './gps.service';
import { RecordLocationDto } from './dto/record-location.dto';

@Controller('gps')
@UseGuards(AuthGuard, RolesGuard)
export class GpsController {
  constructor(private readonly gpsService: GpsService) {}

  @Post('location')
  @Roles('rider')
  recordLocation(
    @Body() dto: RecordLocationDto,
    @Req() request: { user: Profile },
  ) {
    return this.gpsService.recordLocation(request.user, dto);
  }

  @Get('rider/:riderId/latest')
  @Roles('admin', 'member')
  getLatest(@Param('riderId') riderId: string) {
    return this.gpsService.getLatest(riderId);
  }
}
