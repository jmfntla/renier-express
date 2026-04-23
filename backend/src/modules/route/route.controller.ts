import { Controller, Get, Param, Post, Req, UseGuards } from '@nestjs/common';
import { Roles } from '../../common/decorators/roles.decorator';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { Profile } from '../../store/types';
import { RouteService } from './route.service';

@Controller()
@UseGuards(AuthGuard, RolesGuard)
export class RouteController {
  constructor(private readonly routeService: RouteService) {}

  @Post('admin/routes/optimize/:batchId')
  @Roles('admin')
  optimize(@Param('batchId') batchId: string) {
    return this.routeService.optimize(batchId);
  }

  @Get('rider/route/today')
  @Roles('rider')
  today(@Req() request: { user: Profile }) {
    return this.routeService.riderToday(request.user);
  }
}
