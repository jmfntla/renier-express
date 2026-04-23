import { Module } from '@nestjs/common';
import { NotificationModule } from '../notification/notification.module';
import { RouteController } from './route.controller';
import { RouteService } from './route.service';

@Module({
  imports: [NotificationModule],
  controllers: [RouteController],
  providers: [RouteService],
  exports: [RouteService],
})
export class RouteModule {}
