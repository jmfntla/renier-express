import { Body, Controller, Param, Patch, UseGuards } from '@nestjs/common';
import { Roles } from '../../common/decorators/roles.decorator';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { parseEntityId } from '../../common/pipes/parse-entity-id.pipe';
import { BatchService } from './batch.service';
import { MoveStopDto } from './dto/move-stop.dto';

const stopIdParam = parseEntityId('That stop link is not valid.');

@Controller('admin/stops')
@UseGuards(AuthGuard, RolesGuard)
@Roles('admin')
export class BatchStopController {
  constructor(private readonly batchService: BatchService) {}

  @Patch(':id/move')
  move(@Param('id', stopIdParam) id: string, @Body() dto: MoveStopDto) {
    return this.batchService.moveStop(id, dto);
  }
}
