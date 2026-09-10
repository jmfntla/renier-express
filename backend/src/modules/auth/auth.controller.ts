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
import { Throttle } from '@nestjs/throttler';
import { Roles } from '../../common/decorators/roles.decorator';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { Profile } from '../../store/types';
import { AuthService } from './auth.service';
import { ForgotPasswordDto } from './dto/forgot-password.dto';
import { LoginDto } from './dto/login.dto';
import { RegisterDto } from './dto/register.dto';
import { ResetPasswordDto } from './dto/reset-password.dto';

@ApiTags('Auth')
@Controller()
export class AuthController {
  constructor(private readonly authService: AuthService) {}

  @Post('auth/register')
  @Throttle({ default: { limit: 10, ttl: 60_000 } })
  @ApiOperation({
    summary:
      'Register a new member account. Optional inviteCode enables immediate approval.',
  })
  register(@Body() dto: RegisterDto) {
    return this.authService.register(dto);
  }

  @Post('auth/register/invite/:token')
  @Throttle({ default: { limit: 10, ttl: 60_000 } })
  @ApiOperation({
    summary:
      'Legacy alias: register using an invite code/token passed in the URL',
  })
  @ApiParam({ name: 'token', example: 'Ab3dE6fGh1' })
  registerWithInvite(@Param('token') token: string, @Body() dto: RegisterDto) {
    return this.authService.registerWithInvite(token, dto);
  }

  @Post('auth/login')
  @Throttle({ default: { limit: 10, ttl: 60_000 } })
  @ApiOperation({ summary: 'Login and receive a JWT token' })
  login(@Body() dto: LoginDto) {
    return this.authService.login(dto);
  }

  @Post('auth/forgot-password')
  @Throttle({ default: { limit: 5, ttl: 60_000 } })
  @ApiOperation({
    summary: 'Request a password reset code by email',
  })
  forgotPassword(@Body() dto: ForgotPasswordDto) {
    // The service owns the wording: it is deliberately identical for known and
    // unknown emails so this cannot be used to enumerate accounts.
    return this.authService.forgotPassword(dto.email);
  }

  @Post('auth/reset-password')
  // Tighter than forgot-password: this one takes guesses at a live code. The
  // per-code attempt counter is the real defence, but a shared limit stops a
  // caller spreading guesses across many accounts to stay under it.
  @Throttle({ default: { limit: 10, ttl: 60_000 } })
  @ApiOperation({
    summary: 'Set a new password using the emailed 6-digit code',
  })
  resetPassword(@Body() dto: ResetPasswordDto) {
    return this.authService.resetPassword(dto);
  }

  @UseGuards(AuthGuard)
  @Post('auth/logout-all')
  @ApiOperation({
    summary: 'Sign out on every device by revoking issued tokens',
  })
  logoutEverywhere(@Req() request: { user: Profile }) {
    return this.authService.logoutEverywhere(request.user);
  }

  @UseGuards(AuthGuard, RolesGuard)
  @Roles('admin')
  @Post('admin/invite-codes')
  @ApiOperation({ summary: 'Create a one-time invite code (admin only)' })
  createInviteCode(@Req() request: { user: Profile }) {
    return this.authService.createInvite(request.user.id);
  }

  @UseGuards(AuthGuard, RolesGuard)
  @Roles('admin')
  @Get('admin/invite-codes')
  @ApiOperation({
    summary:
      'List every invite code with its status: active, used, or expired (admin only)',
  })
  listInviteCodes() {
    return this.authService.listInvites();
  }

  @UseGuards(AuthGuard, RolesGuard)
  @Roles('admin')
  @Post('admin/invites')
  @ApiOperation({ summary: 'Legacy alias: create a one-time invite code' })
  createInvite(@Req() request: { user: Profile }) {
    return this.authService.createInvite(request.user.id);
  }

  @Get('invite-codes/:token')
  @ApiOperation({ summary: 'Validate an invite code' })
  @ApiParam({ name: 'token', example: 'Ab3dE6fGh1' })
  validateInviteCode(@Param('token') token: string) {
    return this.authService.validateInvite(token);
  }

  @Get('invites/:token')
  @ApiOperation({ summary: 'Legacy alias: validate an invite code/token' })
  @ApiParam({ name: 'token', example: 'Ab3dE6fGh1' })
  validateInvite(@Param('token') token: string) {
    return this.authService.validateInvite(token);
  }
}
