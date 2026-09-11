import {
  Controller,
  Get,
  NotFoundException,
  Param,
  Query,
  Res,
  UseGuards,
} from '@nestjs/common';
import { ApiOperation, ApiQuery, ApiTags } from '@nestjs/swagger';
import type { Response } from 'express';
import { Roles } from '../../common/decorators/roles.decorator';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { parseEntityId } from '../../common/pipes/parse-entity-id.pipe';
import { AnalyticsService, exportOrdersCsvFilename } from './analytics.service';

const riderIdParam = parseEntityId('That rider link is not valid.');

@ApiTags('Admin — Analytics')
@Controller('admin/analytics')
@UseGuards(AuthGuard, RolesGuard)
@Roles('admin')
export class AnalyticsController {
  constructor(private readonly analyticsService: AnalyticsService) {}

  @Get('dashboard')
  @ApiOperation({ summary: 'Get analytics dashboard data' })
  @ApiQuery({ name: 'from', required: false, description: 'Start date YYYY-MM-DD' })
  @ApiQuery({ name: 'to', required: false, description: 'End date YYYY-MM-DD' })
  dashboard(
    @Query('from') from?: string,
    @Query('to') to?: string,
  ) {
    return this.analyticsService.dashboard(from, to);
  }

  @Get('riders/:id')
  @ApiOperation({ summary: 'Get per-rider analytics drilldown' })
  @ApiQuery({ name: 'from', required: false })
  @ApiQuery({ name: 'to', required: false })
  async riderDetail(
    @Param('id', riderIdParam) riderId: string,
    @Query('from') from?: string,
    @Query('to') to?: string,
  ) {
    const result = await this.analyticsService.riderDetail(riderId, from, to);
    if (!result) {
      throw new NotFoundException('Rider not found');
    }
    return result;
  }

  @Get('export/orders.csv')
  @ApiOperation({
    summary: 'Export orders as CSV',
    description:
      'Exports every order by default. `from` and `to` bound the preferred ' +
      'delivery date and may be given on their own to leave the other end ' +
      'open. `status` takes a comma-separated list of order statuses - use ' +
      'it to keep cancelled orders off a delivery manifest.',
  })
  @ApiQuery({
    name: 'from',
    required: false,
    description: 'Start date YYYY-MM-DD',
  })
  @ApiQuery({
    name: 'to',
    required: false,
    description: 'End date YYYY-MM-DD',
  })
  @ApiQuery({
    name: 'status',
    required: false,
    description: 'Comma-separated order statuses, e.g. confirmed,batched',
  })
  async exportOrdersCsv(
    @Query('from') from?: string,
    @Query('to') to?: string,
    @Query('status') status?: string,
    @Res() res?: Response,
  ) {
    const csv = await this.analyticsService.exportOrdersCsv(from, to, status);
    const filename = exportOrdersCsvFilename(from, to, status);
    res!.setHeader('Content-Type', 'text/csv; charset=utf-8');
    res!.setHeader(
      'Content-Disposition',
      `attachment; filename="${filename}"`,
    );
    res!.send(csv);
  }
}
