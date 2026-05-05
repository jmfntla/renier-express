import { Module } from '@nestjs/common';
import { NotificationModule } from '../notification/notification.module';
import { RouteModule } from '../route/route.module';
import { BatchStopController } from './batch-stop.controller';
import { BatchController } from './batch.controller';
import { BatchService } from './batch.service';

@Module({
  imports: [NotificationModule, RouteModule],
  controllers: [BatchController, BatchStopController],
  providers: [BatchService],
  exports: [BatchService],
})
export class BatchModule {}
