import { Body, Controller, Get, Param, Patch, Post, Query, UseGuards } from '@nestjs/common';
import { ApiOperation, ApiParam, ApiQuery, ApiTags } from '@nestjs/swagger';
import { Roles } from '../../common/decorators/roles.decorator';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { BatchService } from './batch.service';
import { GenerateBatchesDto } from './dto/generate-batches.dto';
import { UpdateBatchDto } from './dto/update-batch.dto';

@ApiTags('Admin — Batches')
@Controller('admin/batches')
@UseGuards(AuthGuard, RolesGuard)
@Roles('admin')
export class BatchController {
  constructor(private readonly batchService: BatchService) {}

  @Post('generate')
  @ApiOperation({ summary: 'Generate delivery batches for a given date' })
  generate(@Body() dto: GenerateBatchesDto) {
    return this.batchService.generate(dto);
  }

  @Get()
  @ApiOperation({ summary: 'List batches, optionally filtered by date' })
  @ApiQuery({ name: 'date', required: false, example: '2026-05-05' })
  list(@Query('date') date?: string) {
    return this.batchService.list(date);
  }

  @Get(':id')
  @ApiOperation({ summary: 'Get batch details' })
  @ApiParam({ name: 'id', example: 'batch-001-abc' })
  detail(@Param('id') id: string) {
    return this.batchService.get(id);
  }

  @Patch(':id')
  @ApiOperation({ summary: 'Update batch (assign rider, confirm)' })
  @ApiParam({ name: 'id', example: 'batch-001-abc' })
  update(@Param('id') id: string, @Body() dto: UpdateBatchDto) {
    return this.batchService.update(id, dto);
  }
}
