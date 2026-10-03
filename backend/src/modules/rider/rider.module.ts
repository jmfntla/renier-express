import { AuthModule } from '../auth/auth.module';
import { UserModule } from '../user/user.module';
import { Module } from '@nestjs/common';
import { RiderController } from './rider.controller';
import { RiderService } from './rider.service';

@Module({
  imports: [AuthModule, UserModule],
  controllers: [RiderController],
  providers: [RiderService],
  exports: [RiderService],
})
export class RiderModule {}
