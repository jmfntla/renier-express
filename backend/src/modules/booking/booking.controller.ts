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
import { ApiOperation, ApiParam, ApiResponse, ApiTags } from '@nestjs/swagger';
import { Roles } from '../../common/decorators/roles.decorator';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { Profile } from '../../store/types';
import { PaginationQueryDto } from '../../common/dto/pagination.dto';
import {
  EXAMPLE_ENTITY_ID,
  parseEntityId,
} from '../../common/pipes/parse-entity-id.pipe';
import { BookingService } from './booking.service';
import { CreateBookingDto } from './dto/create-booking.dto';
import { UpdateBookingContactsDto } from './dto/update-booking-contacts.dto';
import { RescheduleBookingDto } from './dto/reschedule-booking.dto';

// `/member|/admin|/rider/bookings/:id` are deep-linkable and notifications
// carry the id, so a stale one arrives here regularly. Reject it before it
// reaches the uuid column rather than after.
const bookingIdParam = parseEntityId('That booking link is not valid.');

@ApiTags('Bookings')
@Controller()
@UseGuards(AuthGuard, RolesGuard)
export class BookingController {
  constructor(private readonly bookingService: BookingService) {}

  @Post('bookings')
  @Roles('member')
  @ApiOperation({
    summary: 'Create a new delivery booking',
    description:
      'Member-only: the booking is filed against the caller. An admin ' +
      'booking on behalf of a customer goes to POST /admin/bookings instead.',
  })
  @ApiResponse({
    status: 403,
    description: 'The caller is not a member. Admins use POST /admin/bookings.',
  })
  create(@Req() request: { user: Profile }, @Body() dto: CreateBookingDto) {
    return this.bookingService.createBooking(request.user, dto);
  }

  @Get('bookings')
  @Roles('member')
  @ApiOperation({
    summary: 'List own bookings (paged)',
    description:
      "Member-only: returns the caller's own bookings. An admin listing every " +
      "booking uses GET /admin/bookings, which is searchable and is not " +
      'scoped to one member.',
  })
  @ApiResponse({
    status: 403,
    description: 'The caller is not a member. Admins use GET /admin/bookings.',
  })
  listOwn(
    @Req() request: { user: Profile },
    @Query() query: PaginationQueryDto,
  ) {
    return this.bookingService.listOwnBookings(request.user, query);
  }

  @Get('bookings/:id')
  @Roles('member', 'admin', 'rider')
  @ApiOperation({ summary: 'Get booking details by ID' })
  @ApiParam({ name: 'id', example: EXAMPLE_ENTITY_ID })
  detail(
    @Req() request: { user: Profile },
    @Param('id', bookingIdParam) id: string,
  ) {
    return this.bookingService.getBooking(request.user, id);
  }

  @Get('bookings/:id/tracking')
  @Roles('member', 'admin')
  @ApiOperation({
    summary:
      'Live rider position and identity for one booking, while it is out for delivery',
  })
  @ApiParam({ name: 'id', example: EXAMPLE_ENTITY_ID })
  tracking(
    @Req() request: { user: Profile },
    @Param('id', bookingIdParam) id: string,
  ) {
    return this.bookingService.getTracking(request.user, id);
  }

  @Get('admin/bookings')
  @Roles('admin')
  @ApiOperation({
    summary: 'List all bookings (admin, paged and searchable)',
    description:
      'Admin-only. A member reads their own bookings through GET /bookings, ' +
      'which is scoped to the caller.',
  })
  @ApiResponse({
    status: 403,
    description: 'The caller is not an admin. Members use GET /bookings.',
  })
  listAll(@Query() query: PaginationQueryDto) {
    return this.bookingService.listAllBookings(query);
  }

  @Post('admin/bookings')
  @Roles('admin')
  @ApiOperation({
    summary: 'Manually create a booking on behalf of a customer (admin)',
    description:
      'Admin-only. A member files their own booking through POST /bookings.',
  })
  @ApiResponse({
    status: 403,
    description: 'The caller is not an admin. Members use POST /bookings.',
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
  @ApiParam({ name: 'id', example: EXAMPLE_ENTITY_ID })
  cancel(
    @Req() request: { user: Profile },
    @Param('id', bookingIdParam) id: string,
  ) {
    return this.bookingService.cancelBooking(request.user, id);
  }

  @Patch('bookings/:id/reschedule')
  @Roles('member', 'admin')
  @ApiOperation({ summary: 'Reschedule a booking to a new delivery date' })
  @ApiParam({ name: 'id', example: EXAMPLE_ENTITY_ID })
  reschedule(
    @Req() request: { user: Profile },
    @Param('id', bookingIdParam) id: string,
    @Body() dto: RescheduleBookingDto,
  ) {
    return this.bookingService.rescheduleBookingLegs(request.user, id, dto);
  }

  @Patch('bookings/:id/contacts')
  @Roles('member', 'admin')
  @ApiOperation({ summary: 'Edit pickup and delivery contacts' })
  @ApiParam({ name: 'id', example: EXAMPLE_ENTITY_ID })
  updateContacts(
    @Req() request: { user: Profile },
    @Param('id', bookingIdParam) id: string,
    @Body() dto: UpdateBookingContactsDto,
  ) {
    return this.bookingService.updateBookingContacts(request.user, id, dto);
  }
}
