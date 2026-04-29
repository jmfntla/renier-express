import { Body, Controller, Param, Post, Put, Req, UseGuards } from '@nestjs/common';
import { Roles } from '../../common/decorators/roles.decorator';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { Profile } from '../../store/types';
import { CreateIntradayDto } from './dto/create-intraday.dto';
import { IntradayService } from './intraday.service';

@Controller()
@UseGuards(AuthGuard, RolesGuard)
export class IntradayController {
  constructor(private readonly intradayService: IntradayService) {}

  @Post('bookings/intraday')
  @Roles('member')
  createIntraday(
    @Req() request: { user: Profile },
    @Body() dto: CreateIntradayDto,
  ) {
    return this.intradayService.createIntraday(request.user, dto);
  }

  @Put('batches/:batchId/insertions/:orderId/accept')
  @Roles('rider')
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
