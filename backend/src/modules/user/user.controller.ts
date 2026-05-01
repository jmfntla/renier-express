import { Body, Controller, Get, Param, Post, UseGuards } from '@nestjs/common';
import { Roles } from '../../common/decorators/roles.decorator';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { UserService } from './user.service';
import { VerifyUserDto } from './dto/verify-user.dto';

@Controller('admin/members')
@UseGuards(AuthGuard, RolesGuard)
@Roles('admin')
export class UserController {
  constructor(private readonly userService: UserService) {}

  @Get()
  members() {
    return this.userService.members();
  }

  @Get('pending')
  pendingMembers() {
    return this.userService.pendingMembers();
  }

  @Post(':id/verify')
  verify(@Param('id') id: string) {
    return this.userService.verifyMember(id);
  }

  @Post(':id/reject')
  reject(@Param('id') id: string, @Body() dto: VerifyUserDto) {
    return this.userService.rejectMember(id, dto.rejectionReason);
  }

  @Post(':id/suspend')
  suspend(@Param('id') id: string, @Body() dto: VerifyUserDto) {
    return this.userService.suspendMember(id, dto.rejectionReason);
  }

  @Post(':id/reactivate')
  reactivate(@Param('id') id: string) {
    return this.userService.reactivateMember(id);
  }
}
