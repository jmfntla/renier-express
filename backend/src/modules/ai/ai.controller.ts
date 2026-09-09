import { Body, Controller, Get, Param, Patch, Post, UseGuards } from '@nestjs/common';
import { ApiBody, ApiOperation, ApiParam, ApiTags } from '@nestjs/swagger';
import { Roles } from '../../common/decorators/roles.decorator';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { AiService } from './ai.service';
import {
  EXAMPLE_ENTITY_ID,
  parseEntityId,
} from '../../common/pipes/parse-entity-id.pipe';
import { ImportTrainingDataDto } from './dto/import-training-data.dto';

const orderIdParam = parseEntityId('That booking link is not valid.');

@ApiTags('AI / Forecasting')
@Controller()
@UseGuards(AuthGuard, RolesGuard)
export class AiController {
  constructor(private readonly aiService: AiService) {}

  @Get('ai/capacity/:date')
  @Roles('member', 'admin')
  @ApiOperation({ summary: 'Get delivery capacity for a specific date' })
  @ApiParam({ name: 'date', example: '2026-05-05' })
  getCapacity(@Param('date') date: string) {
    return this.aiService.getCapacity(date);
  }

  @Get('ai/eta/:orderId')
  @Roles('member')
  @ApiOperation({ summary: 'Get estimated time of arrival for an order' })
  @ApiParam({ name: 'orderId', example: EXAMPLE_ENTITY_ID })
  getEta(@Param('orderId', orderIdParam) orderId: string) {
    return this.aiService.getEta(orderId);
  }

  @Get('ai/forecast')
  @Roles('admin')
  @ApiOperation({ summary: 'Get delivery volume forecast' })
  getForecast() {
    return this.aiService.getForecast();
  }

  @Get('admin/ai/status')
  @Roles('admin')
  @ApiOperation({ summary: 'Get AI model training status' })
  getStatus() {
    return this.aiService.getStatus();
  }

  @Post('admin/ai/retrain')
  @Roles('admin')
  @ApiOperation({ summary: 'Retrain AI models' })
  @ApiBody({
    schema: {
      type: 'object',
      properties: {
        target: {
          type: 'string',
          enum: ['all', 'prophet', 'xgboost'],
          example: 'all',
        },
      },
    },
  })
  retrain(@Body() body: { target?: 'all' | 'prophet' | 'xgboost' }) {
    return this.aiService.retrain(body.target ?? 'all');
  }

  @Post('admin/ai/training-data/import')
  @Roles('admin')
  @ApiOperation({
    summary:
      'Bulk-import historical operational records as AI training data',
  })
  importTrainingData(@Body() dto: ImportTrainingDataDto) {
    return this.aiService.importTrainingRows(dto.rows);
  }

  @Patch('admin/settings/capacity')
  @Roles('admin')
  @ApiOperation({ summary: 'Override the daily delivery capacity limit' })
  @ApiBody({
    schema: {
      type: 'object',
      required: ['limit'],
      properties: {
        limit: { type: 'integer', minimum: 1, example: 120 },
      },
    },
  })
  updateCapacity(@Body() body: { limit: number }) {
    return this.aiService.updateDailyCapacity(body.limit);
  }
}
