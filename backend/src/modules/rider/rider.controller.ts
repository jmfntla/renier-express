import { Controller, Get, Req, UseGuards } from '@nestjs/common';
import { ApiOperation, ApiTags } from '@nestjs/swagger';
import { Roles } from '../../common/decorators/roles.decorator';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { Profile } from '../../store/types';
import { RiderService } from './rider.service';

@ApiTags('Riders')
@Controller()
@UseGuards(AuthGuard, RolesGuard)
export class RiderController {
  constructor(private readonly riderService: RiderService) {}

  @Get('admin/riders')
  @Roles('admin')
  @ApiOperation({ summary: 'List all riders (admin)' })
  adminList() {
    return this.riderService.adminList();
  }

  @Get('rider/earnings')
  @Roles('rider')
  @ApiOperation({ summary: "Get current rider's earnings" })
  getEarnings(@Req() request: { user: Profile }) {
    return this.riderService.getEarnings(request.user);
  }

  @Get('rider/profile')
  @Roles('rider')
  @ApiOperation({ summary: "Get current rider's profile summary" })
  getProfile(@Req() request: { user: Profile }) {
    return this.riderService.getProfile(request.user);
  }

  @Get('rider/deliveries')
  @Roles('rider')
  @ApiOperation({ summary: "Get current rider's delivery history" })
  getDeliveries(@Req() request: { user: Profile }) {
    return this.riderService.getDeliveries(request.user);
  }
}
