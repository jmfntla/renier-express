import { Module } from '@nestjs/common';
import { NotificationModule } from '../notification/notification.module';
import { AiModule } from '../ai/ai.module';
import { StatusController } from './status.controller';
import { StatusService } from './status.service';

@Module({
  imports: [NotificationModule, AiModule],
  controllers: [StatusController],
  providers: [StatusService],
  exports: [StatusService],
})
export class StatusModule {}
