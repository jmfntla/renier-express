import {
  Body,
  Controller,
  Get,
  HttpCode,
  Param,
  Post,
  Req,
  UseGuards,
} from '@nestjs/common';
import { Throttle } from '@nestjs/throttler';
import { ApiOperation, ApiParam, ApiResponse, ApiTags } from '@nestjs/swagger';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { Roles } from '../../common/decorators/roles.decorator';
import {
  EXAMPLE_ENTITY_ID,
  parseEntityId,
} from '../../common/pipes/parse-entity-id.pipe';
import { Profile } from '../../store/types';
import { ArchiveService } from './archive.service';
import { UnlockArchiveDto } from './archive-unlock.dto';

const bookingIdParam = parseEntityId('That booking link is not valid.');

@ApiTags('Encrypted archive')
@Controller('admin/bookings/:id/archive')
@UseGuards(AuthGuard, RolesGuard)
@Roles('admin')
export class ArchiveController {
  constructor(private readonly service: ArchiveService) {}

  @Post('unlock')
  @HttpCode(200)
  @Throttle({ default: { limit: 10, ttl: 60_000 } })
  @ApiOperation({
    summary: 'Decrypt the archived personal details of one booking (admin)',
    description:
      'Records the caller and the reason; every unlock is visible to admins ' +
      'through GET /admin/bookings/:id/archive/unlocks.',
  })
  @ApiParam({ name: 'id', example: EXAMPLE_ENTITY_ID })
  @ApiResponse({
    status: 400,
    description: 'The reason is under 10 or over 500 characters.',
  })
  @ApiResponse({
    status: 404,
    description: 'The booking has no archived details.',
  })
  @ApiResponse({ status: 503, description: 'The archive key is not set up.' })
  @ApiResponse({
    status: 500,
    description: 'An entry could not be decrypted (recorded as failed).',
  })
  unlock(
    @Req() req: { user: Profile },
    @Param('id', bookingIdParam) id: string,
    @Body() dto: UnlockArchiveDto,
  ) {
    return this.service.unlock(req.user, id, dto.reason);
  }

  @Get('unlocks')
  @ApiOperation({
    summary: 'Unlock history of one booking, newest first (admin)',
  })
  @ApiParam({ name: 'id', example: EXAMPLE_ENTITY_ID })
  unlocks(
    @Req() req: { user: Profile },
    @Param('id', bookingIdParam) id: string,
  ) {
    return this.service.history(req.user, id);
  }
}
