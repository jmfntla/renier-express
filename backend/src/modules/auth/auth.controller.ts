import {
  Body,
  Controller,
  Get,
  Param,
  Post,
  Req,
  UseGuards,
} from '@nestjs/common';
import { Roles } from '../../common/decorators/roles.decorator';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { Profile } from '../../store/types';
import { AuthService } from './auth.service';
import { LoginDto } from './dto/login.dto';
import { RegisterDto } from './dto/register.dto';

@Controller()
export class AuthController {
  constructor(private readonly authService: AuthService) {}

  @Post('auth/register')
  register(@Body() dto: RegisterDto) {
    return this.authService.register(dto);
  }

  @Post('auth/register/invite/:token')
  registerWithInvite(@Param('token') token: string, @Body() dto: RegisterDto) {
    return this.authService.registerWithInvite(token, dto);
  }

  @Post('auth/login')
  login(@Body() dto: LoginDto) {
    return this.authService.login(dto);
  }

  @Post('auth/forgot-password')
  async forgotPassword(@Body() body: { email: string }) {
    await this.authService.forgotPassword(body.email);
    return { message: 'If an account exists, a reset link has been sent.' };
  }

  @UseGuards(AuthGuard, RolesGuard)
  @Roles('admin')
  @Post('admin/invites')
  createInvite(@Req() request: { user: Profile }) {
    return this.authService.createInvite(request.user.id);
  }

  @Get('invites/:token')
  validateInvite(@Param('token') token: string) {
    return { token, valid: true };
  }
}
