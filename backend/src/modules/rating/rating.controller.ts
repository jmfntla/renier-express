import {
  Body,
  Controller,
  Get,
  Param,
  Post,
  Req,
  UseGuards,
} from '@nestjs/common';
import { ApiOperation, ApiParam, ApiTags } from '@nestjs/swagger';
import { Roles } from '../../common/decorators/roles.decorator';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { Profile } from '../../store/types';
import {
  EXAMPLE_ENTITY_ID,
  parseEntityId,
} from '../../common/pipes/parse-entity-id.pipe';
import { CreateRatingDto } from './dto/create-rating.dto';
import { RatingService } from './rating.service';

const orderIdParam = parseEntityId('That booking link is not valid.');
const riderIdParam = parseEntityId('That rider link is not valid.');

@ApiTags('Ratings')
@Controller()
@UseGuards(AuthGuard, RolesGuard)
export class RatingController {
  constructor(private readonly ratingService: RatingService) {}

  @Post('bookings/:id/rating')
  @Roles('member')
  @ApiOperation({ summary: 'Rate a delivered booking (one per order)' })
  @ApiParam({ name: 'id', example: EXAMPLE_ENTITY_ID })
  rate(
    @Req() request: { user: Profile },
    @Param('id', orderIdParam) id: string,
    @Body() dto: CreateRatingDto,
  ) {
    return this.ratingService.rateBooking(request.user, id, dto);
  }

  @Get('bookings/:id/rating')
  @Roles('member', 'admin')
  @ApiOperation({ summary: "Get a booking's rating, if any" })
  @ApiParam({ name: 'id', example: EXAMPLE_ENTITY_ID })
  getForOrder(
    @Req() request: { user: Profile },
    @Param('id', orderIdParam) id: string,
  ) {
    return this.ratingService.getForOrder(request.user, id);
  }

  @Get('riders/:id/rating-summary')
  @Roles('member', 'admin', 'rider')
  @ApiOperation({ summary: 'Get average rating + count for a rider' })
  @ApiParam({ name: 'id', example: EXAMPLE_ENTITY_ID })
  getRiderSummary(@Param('id', riderIdParam) id: string) {
    return this.ratingService.getRiderSummary(id);
  }
}
