import { Module } from '@nestjs/common';
import { NotificationModule } from '../notification/notification.module';
import { PodController } from './pod.controller';
import { PodService } from './pod.service';

@Module({
  imports: [NotificationModule],
  controllers: [PodController],
  providers: [PodService],
})
export class PodModule {}
