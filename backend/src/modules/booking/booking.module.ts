import { Module } from '@nestjs/common';
import { NotificationModule } from '../notification/notification.module';
import { RouteModule } from '../route/route.module';
import { BookingController } from './booking.controller';
import { BookingService } from './booking.service';
import { IntradayController } from './intraday.controller';
import { IntradayService } from './intraday.service';

@Module({
  imports: [NotificationModule, RouteModule],
  controllers: [BookingController, IntradayController],
  providers: [BookingService, IntradayService],
  exports: [BookingService],
})
export class BookingModule {}
