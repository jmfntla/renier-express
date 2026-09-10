import { Module } from '@nestjs/common';
import { NotificationModule } from '../notification/notification.module';
import { AuthCodeService } from './auth-code.service';
import { AuthController } from './auth.controller';
import { AuthService } from './auth.service';

@Module({
  imports: [NotificationModule],
  controllers: [AuthController],
  providers: [AuthService, AuthCodeService],
  // AuthCodeService is exported because the account module runs the same
  // one-time-code machinery for email verification and change-email.
  exports: [AuthService, AuthCodeService],
})
export class AuthModule {}
