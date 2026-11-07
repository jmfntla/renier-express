import {
  Body,
  Controller,
  Delete,
  Get,
  Param,
  Post,
  Query,
  Req,
  UseGuards,
} from '@nestjs/common';
import { Throttle } from '@nestjs/throttler';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { Roles } from '../../common/decorators/roles.decorator';
import { parseEntityId } from '../../common/pipes/parse-entity-id.pipe';
import { DeletionRequest, Profile } from '../../store/types';
import { AccountDeletionService } from './account-deletion.service';
import {
  CreateDeletionRequestDto,
  ListDeletionRequestsDto,
  RejectDeletionRequestDto,
} from './deletion-request.dto';
@Controller('me/deletion-request')
@UseGuards(AuthGuard)
export class AccountDeletionController {
  constructor(private readonly service: AccountDeletionService) {}
  @Post()
  @Throttle({ default: { limit: 5, ttl: 60_000 } })
  request(
    @Req() req: { user: Profile },
    @Body() dto: CreateDeletionRequestDto,
  ) {
    return this.service.request(req.user, dto).then(requesterView);
  }
  @Get()
  latest(@Req() req: { user: Profile }) {
    return this.service.latest(req.user.id).then(requesterView);
  }
  @Delete()
  cancel(@Req() req: { user: Profile }) {
    return this.service.cancel(req.user).then(requesterView);
  }
}
@Controller('admin/deletion-requests')
@UseGuards(AuthGuard, RolesGuard)
@Roles('admin')
export class AdminDeletionRequestsController {
  constructor(private readonly service: AccountDeletionService) {}
  @Get()
  list(@Query() query: ListDeletionRequestsDto) {
    return this.service.list(query.status);
  }
  @Post(':id/approve')
  approve(
    @Param('id', parseEntityId('That deletion request link is not valid.'))
    id: string,
    @Req() req: { user: Profile },
  ) {
    return this.service.approve(id, req.user);
  }
  @Post(':id/reject')
  reject(
    @Param('id', parseEntityId('That deletion request link is not valid.'))
    id: string,
    @Req() req: { user: Profile },
    @Body() dto: RejectDeletionRequestDto,
  ) {
    return this.service.reject(id, req.user, dto.reason);
  }
}

function requesterView(request: DeletionRequest | null) {
  if (!request) return null;
  const { id, status, reason, requestedAt, decidedAt, decisionNote } = request;
  return { id, status, reason, requestedAt, decidedAt, decisionNote };
}
