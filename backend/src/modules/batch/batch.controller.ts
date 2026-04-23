import { Body, Controller, Get, Param, Patch, Post, Query, UseGuards } from '@nestjs/common';
import { Roles } from '../../common/decorators/roles.decorator';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { BatchService } from './batch.service';
import { GenerateBatchesDto } from './dto/generate-batches.dto';
import { UpdateBatchDto } from './dto/update-batch.dto';

@Controller('admin/batches')
@UseGuards(AuthGuard, RolesGuard)
@Roles('admin')
export class BatchController {
  constructor(private readonly batchService: BatchService) {}

  @Post('generate')
  generate(@Body() dto: GenerateBatchesDto) {
    return this.batchService.generate(dto);
  }

  @Get()
  list(@Query('date') date?: string) {
    return this.batchService.list(date);
  }

  @Get(':id')
  detail(@Param('id') id: string) {
    return this.batchService.get(id);
  }

  @Patch(':id')
  update(@Param('id') id: string, @Body() dto: UpdateBatchDto) {
    return this.batchService.update(id, dto);
  }
}
