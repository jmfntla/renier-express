import {
  Body,
  Controller,
  Get,
  Param,
  Patch,
  Post,
  Query,
  Req,
  UseGuards,
} from '@nestjs/common';
import { ApiOperation, ApiParam, ApiTags } from '@nestjs/swagger';
import { Roles } from '../../common/decorators/roles.decorator';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { Profile } from '../../store/types';
import { PaginationQueryDto } from '../../common/dto/pagination.dto';
import { BookingService } from './booking.service';
import { CreateBookingDto } from './dto/create-booking.dto';
import { RescheduleBookingDto } from './dto/reschedule-booking.dto';

@ApiTags('Bookings')
@Controller()
@UseGuards(AuthGuard, RolesGuard)
export class BookingController {
  constructor(private readonly bookingService: BookingService) {}

  @Post('bookings')
  @Roles('member')
  @ApiOperation({ summary: 'Create a new delivery booking' })
  create(@Req() request: { user: Profile }, @Body() dto: CreateBookingDto) {
    return this.bookingService.createBooking(request.user, dto);
  }

  @Get('bookings')
  @Roles('member')
  @ApiOperation({ summary: 'List own bookings (paged)' })
  listOwn(
    @Req() request: { user: Profile },
    @Query() query: PaginationQueryDto,
  ) {
    return this.bookingService.listOwnBookings(request.user, query);
  }

  @Get('bookings/:id')
  @Roles('member', 'admin', 'rider')
  @ApiOperation({ summary: 'Get booking details by ID' })
  @ApiParam({ name: 'id', example: 'ord-001-abc' })
  detail(@Req() request: { user: Profile }, @Param('id') id: string) {
    return this.bookingService.getBooking(request.user, id);
  }

  @Get('bookings/:id/tracking')
  @Roles('member', 'admin')
  @ApiOperation({
    summary:
      'Live rider position and identity for one booking, while it is out for delivery',
  })
  @ApiParam({ name: 'id', example: 'ord-001-abc' })
  tracking(@Req() request: { user: Profile }, @Param('id') id: string) {
    return this.bookingService.getTracking(request.user, id);
  }

  @Get('admin/bookings')
  @Roles('admin')
  @ApiOperation({ summary: 'List all bookings (admin, paged and searchable)' })
  listAll(@Query() query: PaginationQueryDto) {
    return this.bookingService.listAllBookings(query);
  }

  @Post('admin/bookings')
  @Roles('admin')
  @ApiOperation({
    summary: 'Manually create a booking on behalf of a customer (admin)',
  })
  createAdminBooking(
    @Req() request: { user: Profile },
    @Body() dto: CreateBookingDto,
  ) {
    return this.bookingService.createAdminBooking(request.user, dto);
  }

  @Patch('bookings/:id/cancel')
  @Roles('member', 'admin')
  @ApiOperation({ summary: 'Cancel a booking' })
  @ApiParam({ name: 'id', example: 'ord-001-abc' })
  cancel(@Req() request: { user: Profile }, @Param('id') id: string) {
    return this.bookingService.cancelBooking(request.user, id);
  }

  @Patch('bookings/:id/reschedule')
  @Roles('member', 'admin')
  @ApiOperation({ summary: 'Reschedule a booking to a new delivery date' })
  @ApiParam({ name: 'id', example: 'ord-001-abc' })
  reschedule(
    @Req() request: { user: Profile },
    @Param('id') id: string,
    @Body() dto: RescheduleBookingDto,
  ) {
    return this.bookingService.rescheduleBooking(request.user, id, dto.newDate);
  }
}
