import { Module } from '@nestjs/common';
import { AiModule } from '../ai/ai.module';
import { NotificationModule } from '../notification/notification.module';
import { RouteModule } from '../route/route.module';
import { UploadModule } from '../upload/upload.module';
import { BookingController } from './booking.controller';
import { BookingService } from './booking.service';
import { IntradayController } from './intraday.controller';
import { IntradayService } from './intraday.service';

@Module({
  imports: [AiModule, NotificationModule, RouteModule, UploadModule],
  controllers: [BookingController, IntradayController],
  providers: [BookingService, IntradayService],
  exports: [BookingService],
})
export class BookingModule {}
