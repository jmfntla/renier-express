import { CreateRiderDto } from './dto/create-rider.dto';
import { UpdateRiderDto } from './dto/update-rider.dto';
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
import { ApiOperation, ApiParam, ApiTags } from '@nestjs/swagger';
import { Roles } from '../../common/decorators/roles.decorator';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { Profile } from '../../store/types';
import { SetAvailabilityDto } from './dto/set-availability.dto';
import { SetCoverageZoneDto } from './dto/set-coverage-zone.dto';
import { SuspendRiderDto } from './dto/suspend-rider.dto';
import {
  EXAMPLE_ENTITY_ID,
  parseEntityId,
} from '../../common/pipes/parse-entity-id.pipe';
import { RiderCoverageService } from './rider-coverage.service';
import { RiderService } from './rider.service';

const riderIdParam = parseEntityId('That rider link is not valid.');

@ApiTags('Riders')
@Controller()
@UseGuards(AuthGuard, RolesGuard)
export class RiderController {
  constructor(
    private readonly riderService: RiderService,
    private readonly coverage: RiderCoverageService,
  ) {}

  @Get('admin/coverage')
  @Roles('admin')
  @ApiOperation({
    summary: 'Check that every bookable area has a rider (admin)',
    description:
      'Only approved, unsuspended riders count. An area whose riders are ' +
      'all offline is reported separately and is not a gap.',
  })
  coverageReport() {
    return this.coverage.report();
  }

  @Get('admin/riders')
  @Roles('admin')
  @ApiOperation({ summary: 'List all riders (admin)' })
  adminList() {
    return this.riderService.adminList();
  }

  @Post('admin/riders')
  @Roles('admin')
  @ApiOperation({
    summary: 'Create an approved rider and return a temporary password once',
  })
  createRider(@Body() dto: CreateRiderDto) {
    return this.riderService.createRider(dto);
  }

  @Patch('admin/riders/:id')
  @Roles('admin')
  @ApiOperation({ summary: 'Edit rider details (admin)' })
  updateRider(
    @Param('id', riderIdParam) id: string,
    @Body() dto: UpdateRiderDto,
  ) {
    return this.riderService.updateRider(id, dto);
  }

  @Post('admin/riders/:id/reactivate')
  @Roles('admin')
  @ApiOperation({ summary: 'Reactivate a rider (admin)' })
  reactivateRider(@Param('id', riderIdParam) id: string) {
    return this.riderService.reactivateRider(id);
  }

  @Post('admin/riders/:id/suspend')
  @Roles('admin')
  @ApiOperation({
    summary: 'Suspend a rider and revoke their sessions (admin)',
    description:
      'Refused with 400 while the rider holds a confirmed batch with an ' +
      'incomplete delivery stop; reassign or unconfirm it first. Refused ' +
      'with 409 when an area would be left with no active rider, unless ' +
      'acknowledgeCoverageGap is true. The body is optional.',
  })
  @ApiParam({
    name: 'id',
    description: 'rider_profiles.id',
    example: EXAMPLE_ENTITY_ID,
  })
  suspendRider(
    @Param('id', riderIdParam) id: string,
    @Body() dto: SuspendRiderDto,
  ) {
    return this.riderService.suspendRider(
      id,
      dto.rejectionReason,
      dto.acknowledgeCoverageGap,
    );
  }

  @Post('admin/riders/:id/reset-password')
  @Roles('admin')
  @ApiOperation({
    summary: 'Generate a new rider password and revoke old sessions (admin)',
  })
  resetRiderPassword(@Param('id', riderIdParam) id: string) {
    return this.riderService.resetRiderPassword(id);
  }

  @Patch('admin/riders/:id/coverage-zone')
  @Roles('admin')
  @ApiOperation({
    summary: "Set a rider's coverage zones (admin)",
    description:
      'Coverage zones decide which hub a rider is matched to during batch ' +
      'generation. Refused with 409 when the change would leave an area ' +
      'with no active rider.',
  })
  @ApiParam({
    name: 'id',
    description: 'rider_profiles.id',
    example: EXAMPLE_ENTITY_ID,
  })
  setCoverageZone(
    @Param('id', riderIdParam) id: string,
    @Body() dto: SetCoverageZoneDto,
  ) {
    return this.riderService.setCoverageZone(id, dto);
  }

  @Get('rider/earnings')
  @Roles('rider')
  @ApiOperation({ summary: "Get current rider's earnings" })
  getEarnings(@Req() request: { user: Profile }) {
    return this.riderService.getEarnings(request.user);
  }

  @Get('rider/profile')
  @Roles('rider')
  @ApiOperation({ summary: "Get current rider's profile summary" })
  getProfile(@Req() request: { user: Profile }) {
    return this.riderService.getProfile(request.user);
  }

  @Get('rider/deliveries')
  @Roles('rider')
  @ApiOperation({ summary: "Get current rider's delivery history" })
  getDeliveries(@Req() request: { user: Profile }) {
    return this.riderService.getDeliveries(request.user);
  }

  @Patch('rider/availability')
  @Roles('rider')
  @ApiOperation({
    summary: 'Go online or offline (rejects offline if on active route)',
  })
  setAvailability(
    @Req() request: { user: Profile },
    @Body() dto: SetAvailabilityDto,
  ) {
    return this.riderService.setAvailability(request.user, dto);
  }
}
