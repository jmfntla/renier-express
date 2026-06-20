import { Body, Controller, Get, Patch, UseGuards } from '@nestjs/common';
import { ApiOperation, ApiTags } from '@nestjs/swagger';
import { Roles } from '../../common/decorators/roles.decorator';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { UpdateSettingsDto } from './dto/update-settings.dto';
import { SettingsService } from './settings.service';

@ApiTags('Settings')
@Controller()
@UseGuards(AuthGuard, RolesGuard)
export class SettingsController {
  constructor(private readonly settingsService: SettingsService) {}

  @Get('settings')
  @Roles('admin', 'member', 'rider')
  @ApiOperation({
    summary: 'Get configurable business settings (fee, commission, cutoff, capacity)',
  })
  getSettings() {
    return this.settingsService.getBusinessSettings();
  }

  @Patch('admin/settings')
  @Roles('admin')
  @ApiOperation({ summary: 'Update configurable business settings (admin)' })
  updateSettings(@Body() dto: UpdateSettingsDto) {
    return this.settingsService.updateBusinessSettings(dto);
  }
}
