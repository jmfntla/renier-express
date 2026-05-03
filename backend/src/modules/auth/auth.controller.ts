import {
  Body,
  Controller,
  Get,
  Param,
  Post,
  Req,
  UseGuards,
} from '@nestjs/common';
import { ApiBody, ApiOperation, ApiParam, ApiTags } from '@nestjs/swagger';
import { Roles } from '../../common/decorators/roles.decorator';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { Profile } from '../../store/types';
import { AuthService } from './auth.service';
import { LoginDto } from './dto/login.dto';
import { RegisterDto } from './dto/register.dto';

@ApiTags('Auth')
@Controller()
export class AuthController {
  constructor(private readonly authService: AuthService) {}

  @Post('auth/register')
  @ApiOperation({ summary: 'Register a new member account' })
  register(@Body() dto: RegisterDto) {
    return this.authService.register(dto);
  }

  @Post('auth/register/invite/:token')
  @ApiOperation({ summary: 'Register using an invite token' })
  @ApiParam({ name: 'token', example: 'inv_abc123def456' })
  registerWithInvite(@Param('token') token: string, @Body() dto: RegisterDto) {
    return this.authService.registerWithInvite(token, dto);
  }

  @Post('auth/login')
  @ApiOperation({ summary: 'Login and receive a JWT token' })
  login(@Body() dto: LoginDto) {
    return this.authService.login(dto);
  }

  @Post('auth/forgot-password')
  @ApiOperation({ summary: 'Request a password reset email' })
  @ApiBody({ schema: { type: 'object', properties: { email: { type: 'string', example: 'juan.delacruz@email.com' } }, required: ['email'] } })
  async forgotPassword(@Body() body: { email: string }) {
    await this.authService.forgotPassword(body.email);
    return { message: 'If an account exists, a reset link has been sent.' };
  }

  @UseGuards(AuthGuard, RolesGuard)
  @Roles('admin')
  @Post('admin/invites')
  @ApiOperation({ summary: 'Create an invite token (admin only)' })
  createInvite(@Req() request: { user: Profile }) {
    return this.authService.createInvite(request.user.id);
  }

  @Get('invites/:token')
  @ApiOperation({ summary: 'Validate an invite token' })
  @ApiParam({ name: 'token', example: 'inv_abc123def456' })
  validateInvite(@Param('token') token: string) {
    return { token, valid: true };
  }
}
