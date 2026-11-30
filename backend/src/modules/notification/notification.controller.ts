import {
  Body,
  Controller,
  DefaultValuePipe,
  Delete,
  Get,
  Param,
  ParseIntPipe,
  Patch,
  Post,
  Query,
  Req,
  UseGuards,
} from '@nestjs/common';
import { ApiOperation, ApiParam, ApiQuery, ApiTags } from '@nestjs/swagger';
import { AuthGuard } from '../../common/guards/auth.guard';
import { Profile } from '../../store/types';
import { FcmService } from './fcm.service';
import {
  DeviceTokenDto,
  RegisterDeviceTokenDto,
} from './dto/register-device-token.dto';
import {
  EXAMPLE_ENTITY_ID,
  parseEntityId,
} from '../../common/pipes/parse-entity-id.pipe';
import { NotificationService } from './notification.service';

const notificationIdParam = parseEntityId(
  'That notification link is not valid.',
);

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
  @ApiQuery({ name: 'limit', required: false, example: 20 })
  @ApiQuery({ name: 'offset', required: false, example: 0 })
  list(
    @Req() request: { user: Profile },
    @Query('limit', new DefaultValuePipe(20), ParseIntPipe) limit: number,
    @Query('offset', new DefaultValuePipe(0), ParseIntPipe) offset: number,
  ) {
    return this.notificationService.listForProfile(request.user.id, {
      limit,
      offset,
    });
  }

  @Patch(':id/read')
  @ApiOperation({ summary: 'Mark a notification as read' })
  @ApiParam({ name: 'id', example: EXAMPLE_ENTITY_ID })
  markRead(
    @Req() request: { user: Profile },
    @Param('id', notificationIdParam) id: string,
  ) {
    return this.notificationService.markRead(id, request.user.id);
  }

  @Patch('read/all')
  @ApiOperation({ summary: 'Mark all notifications as read' })
  markAllRead(@Req() request: { user: Profile }) {
    return this.notificationService.markAllRead(request.user.id);
  }

  // Declared above the single-notification delete on purpose: Nest matches
  // routes in declaration order, and that handler's id parameter would claim
  // "device-token" and reject it as a malformed notification id. (The comment
  // avoids spelling out the decorator: qa's route extractor reads comments.)
  @Delete('device-token')
  @ApiOperation({
    summary: 'Stop push notifications to this device for the current user',
  })
  releaseDeviceToken(
    @Req() request: { user: Profile },
    @Body() dto: DeviceTokenDto,
  ) {
    return this.fcmService.releaseToken(request.user.id, dto.token);
  }

  @Delete(':id')
  @ApiOperation({ summary: 'Delete a single notification' })
  @ApiParam({ name: 'id', example: EXAMPLE_ENTITY_ID })
  remove(
    @Req() request: { user: Profile },
    @Param('id', notificationIdParam) id: string,
  ) {
    return this.notificationService.deleteNotification(request.user.id, id);
  }

  @Delete()
  @ApiOperation({ summary: 'Clear all notifications for the current user' })
  clearAll(@Req() request: { user: Profile }) {
    return this.notificationService.deleteAllForProfile(request.user.id);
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
