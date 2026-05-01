import { Body, Controller, Get, Param, Patch, Post, Req, UseGuards } from '@nestjs/common';
import { AuthGuard } from '../../common/guards/auth.guard';
import { Profile } from '../../store/types';
import { FcmService } from './fcm.service';
import { RegisterDeviceTokenDto } from './dto/register-device-token.dto';
import { NotificationService } from './notification.service';

@Controller('notifications')
@UseGuards(AuthGuard)
export class NotificationController {
  constructor(
    private readonly notificationService: NotificationService,
    private readonly fcmService: FcmService,
  ) {}

  @Get()
  list(@Req() request: { user: Profile }) {
    return this.notificationService.listForProfile(request.user.id);
  }

  @Patch(':id/read')
  markRead(@Param('id') id: string) {
    return this.notificationService.markRead(id);
  }

  @Patch('read/all')
  markAllRead(@Req() request: { user: Profile }) {
    return this.notificationService.markAllRead(request.user.id);
  }

  @Post('device-token')
  registerDeviceToken(
    @Req() request: { user: Profile },
    @Body() dto: RegisterDeviceTokenDto,
  ) {
    return this.fcmService.registerToken(
      request.user.id,
      dto.token,
      dto.platform,
    );
  }
}
