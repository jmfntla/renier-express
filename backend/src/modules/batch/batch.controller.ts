import {
  Body,
  Controller,
  Delete,
  Get,
  Param,
  Patch,
  Post,
  Query,
  UseGuards,
} from '@nestjs/common';
import { Roles } from '../../common/decorators/roles.decorator';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { BatchService } from './batch.service';
import { GenerateBatchesDto } from './dto/generate-batches.dto';
import { MergeBatchesDto } from './dto/merge-batches.dto';
import { SplitBatchDto } from './dto/split-batch.dto';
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

  @Post('discard-drafts')
  discardDrafts(@Body() dto: GenerateBatchesDto) {
    return this.batchService.discardDrafts(dto);
  }

  @Get()
  list(@Query('date') date?: string) {
    return this.batchService.list(date);
  }

  @Get('preview-summary')
  previewSummary(@Query('date') date: string) {
    return this.batchService.previewSummary(date);
  }

  @Get(':id')
  detail(@Param('id') id: string) {
    return this.batchService.get(id);
  }

  @Get(':id/eligible-stops')
  eligibleStops(@Param('id') id: string) {
    return this.batchService.eligibleStops(id);
  }

  @Patch(':id')
  update(@Param('id') id: string, @Body() dto: UpdateBatchDto) {
    return this.batchService.update(id, dto);
  }

  @Post(':id/split')
  split(@Param('id') id: string, @Body() dto: SplitBatchDto) {
    return this.batchService.split(id, dto);
  }

  @Post('merge')
  merge(@Body() dto: MergeBatchesDto) {
    return this.batchService.merge(dto);
  }

  @Delete(':id')
  remove(@Param('id') id: string) {
    return this.batchService.delete(id);
  }
}
