import { Module } from '@nestjs/common';
import { NotificationModule } from '../notification/notification.module';
import { StatusController } from './status.controller';
import { StatusService } from './status.service';

@Module({
  imports: [NotificationModule],
  controllers: [StatusController],
  providers: [StatusService],
  exports: [StatusService],
})
export class StatusModule {}
