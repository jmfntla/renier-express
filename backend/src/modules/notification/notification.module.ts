import { Module } from '@nestjs/common';
import { FcmService } from './fcm.service';
import { NotificationAdminController } from './notification-admin.controller';
import { NotificationController } from './notification.controller';
import { NotificationService } from './notification.service';

@Module({
  controllers: [NotificationController, NotificationAdminController],
  providers: [NotificationService, FcmService],
  exports: [NotificationService, FcmService],
})
export class NotificationModule {}
