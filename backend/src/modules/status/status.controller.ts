import { Body, Controller, Param, Patch, Req, UseGuards } from '@nestjs/common';
import { ApiOperation, ApiParam, ApiTags } from '@nestjs/swagger';
import { Roles } from '../../common/decorators/roles.decorator';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { Profile } from '../../store/types';
import {
  EXAMPLE_ENTITY_ID,
  parseEntityId,
} from '../../common/pipes/parse-entity-id.pipe';
import { StatusService } from './status.service';
import { UpdateStatusDto } from './dto/update-status.dto';

const orderIdParam = parseEntityId('That booking link is not valid.');
const batchIdParam = parseEntityId('That batch link is not valid.');

@ApiTags('Order Status')
@Controller()
@UseGuards(AuthGuard, RolesGuard)
export class StatusController {
  constructor(private readonly statusService: StatusService) {}

  @Patch('orders/:id/status')
  @Roles('admin', 'rider')
  @ApiOperation({ summary: 'Update order status (admin or rider)' })
  @ApiParam({ name: 'id', example: EXAMPLE_ENTITY_ID })
  update(
    @Param('id', orderIdParam) id: string,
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
  @ApiParam({ name: 'batchId', example: EXAMPLE_ENTITY_ID })
  markBatchArrivedAtHub(
    @Param('batchId', batchIdParam) batchId: string,
    @Req() request: { user: Profile },
  ) {
    return this.statusService.markBatchArrivedAtHub(batchId, request.user);
  }
}
