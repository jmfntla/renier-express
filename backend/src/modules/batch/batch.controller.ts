/* eslint-disable prettier/prettier */
import { BadRequestException, Body, Controller, Delete, Get, Param, Patch, Post, Query, UseGuards } from '@nestjs/common';
import { ApiOperation, ApiParam, ApiQuery, ApiTags } from '@nestjs/swagger';
import { Roles } from '../../common/decorators/roles.decorator';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { BatchService } from './batch.service';
import { GenerateBatchesDto } from './dto/generate-batches.dto';
import { MergeBatchesDto } from './dto/merge-batches.dto';
import { SplitBatchDto } from './dto/split-batch.dto';
import {
  EXAMPLE_ENTITY_ID,
  parseEntityId,
} from '../../common/pipes/parse-entity-id.pipe';
import { UpdateBatchDto } from './dto/update-batch.dto';

const batchIdParam = parseEntityId('That batch link is not valid.');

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

  @Post('discard-drafts')
  discardDrafts(@Body() dto: GenerateBatchesDto) {
    return this.batchService.discardDrafts(dto);
  }

  @Get()
  @ApiOperation({ summary: 'List batches, optionally filtered by date' })
  @ApiQuery({ name: 'date', required: false, example: '2026-05-05' })
  list(@Query('date') date?: string) {
    return this.batchService.list(date);
  }

  @Get('preview-summary')
  previewSummary(@Query('date') date: string) {
    return this.batchService.previewSummary(date);
  }

  @Get('unassigned-stops')
  @ApiOperation({ summary: 'Stops on a date that are waiting for a batch' })
  @ApiQuery({ name: 'date', required: true, example: '2026-05-05' })
  unassignedStops(@Query('date') date: string) {
    if (!date || !/^\d{4}-\d{2}-\d{2}/.test(date)) {
      throw new BadRequestException('Choose a date to list its stops.');
    }
    return this.batchService.unassignedStops(date);
  }

  @Get(':id')
  @ApiOperation({ summary: 'Get batch details' })
  @ApiParam({ name: 'id', example: EXAMPLE_ENTITY_ID })
  detail(@Param('id', batchIdParam) id: string) {
    return this.batchService.get(id);
  }

  @Get(':id/eligible-stops')
  eligibleStops(@Param('id', batchIdParam) id: string) {
    return this.batchService.eligibleStops(id);
  }

  @Patch(':id')
  @ApiOperation({ summary: 'Update batch (assign rider, confirm)' })
  @ApiParam({ name: 'id', example: EXAMPLE_ENTITY_ID })
  update(@Param('id', batchIdParam) id: string, @Body() dto: UpdateBatchDto) {
    return this.batchService.update(id, dto);
  }

  @Post(':id/unconfirm')
  @ApiOperation({
    summary: 'Undo a batch confirmation so the batch can be edited again',
  })
  @ApiParam({ name: 'id', example: EXAMPLE_ENTITY_ID })
  unconfirm(@Param('id', batchIdParam) id: string) {
    return this.batchService.unconfirm(id);
  }

  @Post(':id/split')
  split(@Param('id', batchIdParam) id: string, @Body() dto: SplitBatchDto) {
    return this.batchService.split(id, dto);
  }

  @Post('merge')
  merge(@Body() dto: MergeBatchesDto) {
    return this.batchService.merge(dto);
  }

  @Delete(':id')
  remove(@Param('id', batchIdParam) id: string) {
    return this.batchService.delete(id);
  }
}
