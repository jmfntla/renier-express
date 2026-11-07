import { Body, Controller, Get, Patch, Post, UseGuards } from '@nestjs/common';
import { Roles } from '../../common/decorators/roles.decorator';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { UpdateRetentionDto } from './retention.dto';
import { RetentionService } from './retention.service';

@Controller('admin/retention')
@UseGuards(AuthGuard, RolesGuard)
@Roles('admin')
export class RetentionController {
  constructor(private readonly retention: RetentionService) {}
  @Get() get() {
    return this.retention.getSettings();
  }
  @Patch() update(@Body() dto: UpdateRetentionDto) {
    return this.retention.update(dto);
  }
  @Post('preview') preview() {
    return this.retention.preview();
  }
  @Post('run') run() {
    return this.retention.runNow();
  }
}
