import {
  Body,
  Controller,
  Delete,
  Get,
  Patch,
  Post,
  Req,
  UseGuards,
} from '@nestjs/common';
import { ApiOperation, ApiTags } from '@nestjs/swagger';
import { Throttle } from '@nestjs/throttler';
import { AuthGuard } from '../../common/guards/auth.guard';
import { Profile } from '../../store/types';
import { DataExportService } from './data-export.service';
import { AcceptTermsDto } from './dto/accept-terms.dto';
import { AccountService } from './account.service';
import { ChangePasswordDto } from './dto/change-password.dto';
import { ChangeEmailDto } from './dto/change-email.dto';
import { EmailCodeDto } from './dto/email-code.dto';
import { UpdateProfileDto } from './dto/update-profile.dto';
import { UpdateNotificationPreferencesDto } from './dto/update-notification-preferences.dto';

@ApiTags('Account')
@Controller('me')
@UseGuards(AuthGuard)
export class AccountController {
  constructor(
    private readonly accountService: AccountService,
    private readonly dataExport: DataExportService,
  ) {}

  @Get('export')
  @Throttle({ default: { limit: 3, ttl: 60_000 } })
  export(@Req() request: { user: Profile }) {
    return this.dataExport.export(request.user);
  }

  @Post('accept-terms')
  acceptTerms(
    @Req() request: { user: Profile },
    @Body() dto: AcceptTermsDto,
  ) {
    return this.accountService.acceptTerms(request.user, dto.version);
  }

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
  @Throttle({ default: { limit: 5, ttl: 60_000 } })
  @ApiOperation({
    summary:
      "Start changing the authenticated user's email; mails a code to the new address",
  })
  changeEmail(@Req() request: { user: Profile }, @Body() dto: ChangeEmailDto) {
    return this.accountService.changeEmail(request.user, dto);
  }

  @Post('change-email/confirm')
  @Throttle({ default: { limit: 10, ttl: 60_000 } })
  @ApiOperation({
    summary: 'Finish an email change with the code sent to the new address',
  })
  confirmEmailChange(
    @Req() request: { user: Profile },
    @Body() dto: EmailCodeDto,
  ) {
    return this.accountService.confirmEmailChange(request.user, dto);
  }

  @Delete('change-email')
  @ApiOperation({ summary: 'Abandon a pending email change' })
  cancelEmailChange(@Req() request: { user: Profile }) {
    return this.accountService.cancelEmailChange(request.user);
  }

  @Post('verify-email')
  @Throttle({ default: { limit: 10, ttl: 60_000 } })
  @ApiOperation({
    summary: 'Confirm the email on the account with the emailed code',
  })
  verifyEmail(@Req() request: { user: Profile }, @Body() dto: EmailCodeDto) {
    return this.accountService.verifyEmail(request.user, dto);
  }

  @Post('resend-verification')
  // The cooldown in AuthCodeService is the real limit; this stops a client
  // from burning through the round trips that discover it.
  @Throttle({ default: { limit: 5, ttl: 60_000 } })
  @ApiOperation({ summary: 'Send another email confirmation code' })
  resendVerification(@Req() request: { user: Profile }) {
    return this.accountService.resendVerification(request.user);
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

  @Post('onboarding/complete')
  @ApiOperation({ summary: "Record the account's first onboarding completion" })
  completeOnboarding(@Req() request: { user: Profile }) {
    return this.accountService.completeOnboarding(request.user);
  }
}
