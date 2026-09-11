import { Controller, Get, UseGuards } from '@nestjs/common';
import { ApiOperation, ApiTags } from '@nestjs/swagger';
import { Roles } from '../../common/decorators/roles.decorator';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { FcmService } from './fcm.service';

@ApiTags('Notifications')
@Controller()
@UseGuards(AuthGuard, RolesGuard)
export class NotificationAdminController {
  constructor(private readonly fcmService: FcmService) {}

  /**
   * Push has no delivery receipt anywhere else in the system: a send to a
   * disabled client and a send to a real one both end in a 2xx and an in-app
   * notification. This is the one surface that tells them apart without
   * reading the server log.
   */
  @Get('admin/notifications/status')
  @Roles('admin')
  @ApiOperation({ summary: 'Get push notification (FCM) delivery status' })
  getStatus() {
    return this.fcmService.getStatus();
  }
}
