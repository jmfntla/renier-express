import { Body, Controller, Param, Post, Put, Req, UseGuards } from '@nestjs/common';
import { ApiBody, ApiOperation, ApiParam, ApiTags } from '@nestjs/swagger';
import { Roles } from '../../common/decorators/roles.decorator';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { Profile } from '../../store/types';
import {
  EXAMPLE_ENTITY_ID,
  parseEntityId,
} from '../../common/pipes/parse-entity-id.pipe';
import { CreateIntradayDto } from './dto/create-intraday.dto';
import { IntradayService } from './intraday.service';

// The rider reaches these two routes from a push notification, so the ids come
// in from outside the app and can be stale.
const batchIdParam = parseEntityId('That batch link is not valid.');
const orderIdParam = parseEntityId('That booking link is not valid.');

@ApiTags('Bookings — Intraday')
@Controller()
@UseGuards(AuthGuard, RolesGuard)
export class IntradayController {
  constructor(private readonly intradayService: IntradayService) {}

  @Post('bookings/intraday')
  @Roles('member')
  @ApiOperation({ summary: 'Create a same-day (intraday) booking' })
  createIntraday(
    @Req() request: { user: Profile },
    @Body() dto: CreateIntradayDto,
  ) {
    return this.intradayService.createIntraday(request.user, dto);
  }

  @Put('batches/:batchId/insertions/:orderId/accept')
  @Roles('rider')
  @ApiOperation({ summary: 'Rider accepts an intraday insertion' })
  @ApiParam({ name: 'batchId', example: EXAMPLE_ENTITY_ID })
  @ApiParam({ name: 'orderId', example: EXAMPLE_ENTITY_ID })
  acceptInsertion(
    @Param('batchId', batchIdParam) batchId: string,
    @Param('orderId', orderIdParam) orderId: string,
    @Req() request: { user: Profile },
  ) {
    return this.intradayService.acceptInsertion(
      batchId,
      orderId,
      request.user,
    );
  }

  @Put('batches/:batchId/insertions/:orderId/decline')
  @Roles('rider')
  @ApiOperation({ summary: 'Rider declines an intraday insertion' })
  @ApiParam({ name: 'batchId', example: EXAMPLE_ENTITY_ID })
  @ApiParam({ name: 'orderId', example: EXAMPLE_ENTITY_ID })
  @ApiBody({ schema: { type: 'object', properties: { reason: { type: 'string', example: 'Route too far from current location' } } } })
  declineInsertion(
    @Param('orderId', orderIdParam) orderId: string,
    @Body('reason') reason: string,
    @Req() request: { user: Profile },
  ) {
    return this.intradayService.declineInsertion(
      orderId,
      reason ?? 'No reason provided',
      request.user,
    );
  }
}
