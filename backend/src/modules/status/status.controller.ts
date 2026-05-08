import { Body, Controller, Param, Patch, Req, UseGuards } from '@nestjs/common';
import { ApiOperation, ApiParam, ApiTags } from '@nestjs/swagger';
import { Roles } from '../../common/decorators/roles.decorator';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { Profile } from '../../store/types';
import { StatusService } from './status.service';
import { UpdateStatusDto } from './dto/update-status.dto';

@ApiTags('Order Status')
@Controller()
@UseGuards(AuthGuard, RolesGuard)
export class StatusController {
  constructor(private readonly statusService: StatusService) {}

  @Patch('orders/:id/status')
  @Roles('admin', 'rider')
  @ApiOperation({ summary: 'Update order status (admin or rider)' })
  @ApiParam({ name: 'id', example: 'ord-001-abc' })
  update(
    @Param('id') id: string,
    @Req() request: { user: Profile },
    @Body() dto: UpdateStatusDto,
  ) {
    return this.statusService.update(id, request.user, dto);
  }

  @Patch('batches/:batchId/arrived-at-hub')
  @Roles('rider')
  @ApiOperation({
    summary: 'Mark all picked-up orders in the batch as arrived at hub',
  })
  @ApiParam({ name: 'batchId', example: 'batch-001-abc' })
  markBatchArrivedAtHub(
    @Param('batchId') batchId: string,
    @Req() request: { user: Profile },
  ) {
    return this.statusService.markBatchArrivedAtHub(batchId, request.user);
  }
}
