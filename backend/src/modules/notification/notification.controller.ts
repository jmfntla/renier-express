import { Body, Controller, Get, Param, Patch, Post, Req, UseGuards } from '@nestjs/common';
import { ApiOperation, ApiParam, ApiTags } from '@nestjs/swagger';
import { AuthGuard } from '../../common/guards/auth.guard';
import { Profile } from '../../store/types';
import { FcmService } from './fcm.service';
import { RegisterDeviceTokenDto } from './dto/register-device-token.dto';
import { NotificationService } from './notification.service';

@ApiTags('Notifications')
@Controller('notifications')
@UseGuards(AuthGuard)
export class NotificationController {
  constructor(
    private readonly notificationService: NotificationService,
    private readonly fcmService: FcmService,
  ) {}

  @Get()
  @ApiOperation({ summary: 'List notifications for the current user' })
  list(@Req() request: { user: Profile }) {
    return this.notificationService.listForProfile(request.user.id);
  }

  @Patch(':id/read')
  @ApiOperation({ summary: 'Mark a notification as read' })
  @ApiParam({ name: 'id', example: 'notif-001-abc' })
  markRead(@Req() request: { user: Profile }, @Param('id') id: string) {
    return this.notificationService.markRead(id, request.user.id);
  }

  @Patch('read/all')
  @ApiOperation({ summary: 'Mark all notifications as read' })
  markAllRead(@Req() request: { user: Profile }) {
    return this.notificationService.markAllRead(request.user.id);
  }

  @Post('device-token')
  @ApiOperation({ summary: 'Register an FCM device token for push notifications' })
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
