import { Body, Controller, Param, Post, Put, Req, UseGuards } from '@nestjs/common';
import { ApiBody, ApiOperation, ApiParam, ApiTags } from '@nestjs/swagger';
import { Roles } from '../../common/decorators/roles.decorator';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { Profile } from '../../store/types';
import { CreateIntradayDto } from './dto/create-intraday.dto';
import { IntradayService } from './intraday.service';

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
  @ApiParam({ name: 'batchId', example: 'batch-001-abc' })
  @ApiParam({ name: 'orderId', example: 'ord-001-abc' })
  acceptInsertion(
    @Param('batchId') batchId: string,
    @Param('orderId') orderId: string,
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
  @ApiParam({ name: 'batchId', example: 'batch-001-abc' })
  @ApiParam({ name: 'orderId', example: 'ord-001-abc' })
  @ApiBody({ schema: { type: 'object', properties: { reason: { type: 'string', example: 'Route too far from current location' } } } })
  declineInsertion(
    @Param('orderId') orderId: string,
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
