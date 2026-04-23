import {
  Body,
  Controller,
  Get,
  Param,
  Patch,
  Post,
  Req,
  UseGuards,
} from '@nestjs/common';
import { Roles } from '../../common/decorators/roles.decorator';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { Profile } from '../../store/types';
import { BookingService } from './booking.service';
import { CreateBookingDto } from './dto/create-booking.dto';

@Controller()
@UseGuards(AuthGuard, RolesGuard)
export class BookingController {
  constructor(private readonly bookingService: BookingService) {}

  @Post('bookings')
  @Roles('member')
  create(@Req() request: { user: Profile }, @Body() dto: CreateBookingDto) {
    return this.bookingService.createBooking(request.user, dto);
  }

  @Get('bookings')
  @Roles('member')
  listOwn(@Req() request: { user: Profile }) {
    return this.bookingService.listOwnBookings(request.user);
  }

  @Get('bookings/:id')
  @Roles('member', 'admin', 'rider')
  detail(@Req() request: { user: Profile }, @Param('id') id: string) {
    return this.bookingService.getBooking(request.user, id);
  }

  @Get('admin/bookings')
  @Roles('admin')
  listAll() {
    return this.bookingService['store'].listOrders();
  }

  @Patch('bookings/:id/cancel')
  @Roles('member', 'admin')
  cancel(@Req() request: { user: Profile }, @Param('id') id: string) {
    return this.bookingService.cancelBooking(request.user, id);
  }
}
