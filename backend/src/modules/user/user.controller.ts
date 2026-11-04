import { Body, Controller, Get, Param, Post, UseGuards } from '@nestjs/common';
import { ApiOperation, ApiParam, ApiTags } from '@nestjs/swagger';
import { Roles } from '../../common/decorators/roles.decorator';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { UserService } from './user.service';
import { AuthService } from '../auth/auth.service';
import { ResetMemberPasswordDto } from './dto/reset-member-password.dto';
import {
  EXAMPLE_ENTITY_ID,
  parseEntityId,
} from '../../common/pipes/parse-entity-id.pipe';
import { RejectMemberDto } from './dto/reject-member.dto';
import { VerifyUserDto } from './dto/verify-user.dto';

const memberIdParam = parseEntityId('That member link is not valid.');

@ApiTags('Admin — Members')
@Controller('admin/members')
@UseGuards(AuthGuard, RolesGuard)
@Roles('admin')
export class UserController {
  constructor(
    private readonly userService: UserService,
    private readonly authService: AuthService,
  ) {}

  @Get()
  @ApiOperation({ summary: 'List all members' })
  members() {
    return this.userService.members();
  }

  @Get('pending')
  @ApiOperation({ summary: 'List pending member registrations' })
  pendingMembers() {
    return this.userService.pendingMembers();
  }

  @Get(':id/dcph-photo-url')
  @ApiOperation({
    summary: 'Get a short-lived signed URL for a member DCPH ID photo',
  })
  @ApiParam({ name: 'id', example: EXAMPLE_ENTITY_ID })
  dcphPhotoUrl(@Param('id', memberIdParam) id: string) {
    return this.userService.getDcphPhotoUrl(id);
  }

  @Post(':id/reset-password')
  @ApiOperation({
    summary:
      'Set a new password for a member (fulfils a forgot-password request)',
  })
  @ApiParam({ name: 'id', example: EXAMPLE_ENTITY_ID })
  resetPassword(
    @Param('id', memberIdParam) id: string,
    @Body() dto: ResetMemberPasswordDto,
  ) {
    return this.authService.adminResetPassword(id, dto.newPassword);
  }

  @Post(':id/verify')
  @ApiOperation({ summary: 'Verify (approve) a member' })
  @ApiParam({ name: 'id', example: EXAMPLE_ENTITY_ID })
  verify(@Param('id', memberIdParam) id: string) {
    return this.userService.verifyMember(id);
  }

  @Post(':id/reject')
  @ApiOperation({
    summary: 'Reject a member registration',
    description:
      'Requires a non-blank rejectionReason (trimmed, at most 500 characters). ' +
      'The member sees it on the rejected screen and in the notification.',
  })
  @ApiParam({ name: 'id', example: EXAMPLE_ENTITY_ID })
  reject(@Param('id', memberIdParam) id: string, @Body() dto: RejectMemberDto) {
    return this.userService.rejectMember(id, dto.rejectionReason);
  }

  @Post(':id/suspend')
  @ApiOperation({ summary: 'Suspend an active member' })
  @ApiParam({ name: 'id', example: EXAMPLE_ENTITY_ID })
  suspend(@Param('id', memberIdParam) id: string, @Body() dto: VerifyUserDto) {
    return this.userService.suspendNonRider(id, dto.rejectionReason);
  }

  @Post(':id/reactivate')
  @ApiOperation({ summary: 'Reactivate a suspended member' })
  @ApiParam({ name: 'id', example: EXAMPLE_ENTITY_ID })
  reactivate(@Param('id', memberIdParam) id: string) {
    return this.userService.reactivateMember(id);
  }
}
