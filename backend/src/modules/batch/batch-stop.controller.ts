import { Body, Controller, Param, Patch, UseGuards } from '@nestjs/common';
import { Roles } from '../../common/decorators/roles.decorator';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { BatchService } from './batch.service';
import { MoveStopDto } from './dto/move-stop.dto';

@Controller('admin/stops')
@UseGuards(AuthGuard, RolesGuard)
@Roles('admin')
export class BatchStopController {
  constructor(private readonly batchService: BatchService) {}

  @Patch(':id/move')
  move(@Param('id') id: string, @Body() dto: MoveStopDto) {
    return this.batchService.moveStop(id, dto);
  }
}
