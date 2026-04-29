import { Controller, Get, Req, UseGuards } from '@nestjs/common';
import { Roles } from '../../common/decorators/roles.decorator';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { Profile } from '../../store/types';
import { RiderService } from './rider.service';

@Controller()
@UseGuards(AuthGuard, RolesGuard)
export class RiderController {
  constructor(private readonly riderService: RiderService) {}

  @Get('admin/riders')
  @Roles('admin')
  adminList() {
    return this.riderService.adminList();
  }

  @Get('rider/earnings')
  @Roles('rider')
  getEarnings(@Req() request: { user: Profile }) {
    return this.riderService.getEarnings(request.user);
  }

  @Get('rider/deliveries')
  @Roles('rider')
  getDeliveries(@Req() request: { user: Profile }) {
    return this.riderService.getDeliveries(request.user);
  }
}
