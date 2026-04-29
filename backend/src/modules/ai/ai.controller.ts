import { Body, Controller, Get, Param, Post, UseGuards } from '@nestjs/common';
import { Roles } from '../../common/decorators/roles.decorator';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { AiService } from './ai.service';

@Controller()
@UseGuards(AuthGuard, RolesGuard)
export class AiController {
  constructor(private readonly aiService: AiService) {}

  @Get('ai/capacity/:date')
  @Roles('member', 'admin')
  getCapacity(@Param('date') date: string) {
    return this.aiService.getCapacity(date);
  }

  @Get('ai/eta/:orderId')
  @Roles('member')
  getEta(@Param('orderId') orderId: string) {
    return this.aiService.getEta(orderId);
  }

  @Get('ai/forecast')
  @Roles('admin')
  getForecast() {
    return this.aiService.getForecast();
  }

  @Get('admin/ai/status')
  @Roles('admin')
  getStatus() {
    return this.aiService.getStatus();
  }

  @Post('admin/ai/retrain')
  @Roles('admin')
  retrain(@Body() body: { target?: 'all' | 'prophet' | 'xgboost' }) {
    return this.aiService.retrain(body.target ?? 'all');
  }
}
