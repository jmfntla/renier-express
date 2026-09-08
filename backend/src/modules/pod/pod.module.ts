import { Module } from '@nestjs/common';
import { NotificationModule } from '../notification/notification.module';
import { AiModule } from '../ai/ai.module';
import { PodController } from './pod.controller';
import { PodService } from './pod.service';

@Module({
  imports: [NotificationModule, AiModule],
  controllers: [PodController],
  providers: [PodService],
  exports: [PodService],
})
export class PodModule {}
