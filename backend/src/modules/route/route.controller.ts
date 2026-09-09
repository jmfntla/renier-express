import { Controller, Get, Param, Post, Req, UseGuards } from '@nestjs/common';
import { ApiOperation, ApiParam, ApiTags } from '@nestjs/swagger';
import { Roles } from '../../common/decorators/roles.decorator';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { Profile } from '../../store/types';
import {
  EXAMPLE_ENTITY_ID,
  parseEntityId,
} from '../../common/pipes/parse-entity-id.pipe';
import { RouteService } from './route.service';

const batchIdParam = parseEntityId('That batch link is not valid.');

@ApiTags('Routes')
@Controller()
@UseGuards(AuthGuard, RolesGuard)
export class RouteController {
  constructor(private readonly routeService: RouteService) {}

  @Post('admin/routes/optimize/:batchId')
  @Roles('admin')
  @ApiOperation({ summary: 'Optimize delivery route for a batch' })
  @ApiParam({ name: 'batchId', example: EXAMPLE_ENTITY_ID })
  optimize(@Param('batchId', batchIdParam) batchId: string) {
    return this.routeService.optimize(batchId);
  }

  @Get('rider/route/today')
  @Roles('rider')
  @ApiOperation({ summary: "Get today's route for the current rider" })
  today(@Req() request: { user: Profile }) {
    return this.routeService.riderToday(request.user);
  }
}
