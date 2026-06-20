import { Body, Controller, Get, Patch, Post, Req, UseGuards } from '@nestjs/common';
import { ApiOperation, ApiTags } from '@nestjs/swagger';
import { AuthGuard } from '../../common/guards/auth.guard';
import { Profile } from '../../store/types';
import { AccountService } from './account.service';
import { ChangePasswordDto } from './dto/change-password.dto';
import { ChangeEmailDto } from './dto/change-email.dto';
import { UpdateProfileDto } from './dto/update-profile.dto';
import { UpdateNotificationPreferencesDto } from './dto/update-notification-preferences.dto';

@ApiTags('Account')
@Controller('me')
@UseGuards(AuthGuard)
export class AccountController {
  constructor(private readonly accountService: AccountService) {}

  @Get()
  @ApiOperation({ summary: "Get the authenticated user's profile" })
  getMe(@Req() request: { user: Profile }) {
    return this.accountService.getMe(request.user);
  }

  @Patch('profile')
  @ApiOperation({ summary: "Update the authenticated user's profile" })
  updateProfile(
    @Req() request: { user: Profile },
    @Body() dto: UpdateProfileDto,
  ) {
    return this.accountService.updateMyProfile(request.user, dto);
  }

  @Post('change-password')
  @ApiOperation({ summary: 'Change the authenticated user\'s password' })
  changePassword(
    @Req() request: { user: Profile },
    @Body() dto: ChangePasswordDto,
  ) {
    return this.accountService.changePassword(request.user, dto);
  }

  @Post('change-email')
  @ApiOperation({ summary: 'Change the authenticated user\'s email' })
  changeEmail(
    @Req() request: { user: Profile },
    @Body() dto: ChangeEmailDto,
  ) {
    return this.accountService.changeEmail(request.user, dto);
  }

  @Get('notification-preferences')
  @ApiOperation({ summary: "Get the user's notification preferences" })
  getNotificationPreferences(@Req() request: { user: Profile }) {
    return this.accountService.getNotificationPreferences(request.user);
  }

  @Patch('notification-preferences')
  @ApiOperation({ summary: "Update the user's notification preferences" })
  updateNotificationPreferences(
    @Req() request: { user: Profile },
    @Body() dto: UpdateNotificationPreferencesDto,
  ) {
    return this.accountService.updateNotificationPreferences(
      request.user,
      dto,
    );
  }
}
