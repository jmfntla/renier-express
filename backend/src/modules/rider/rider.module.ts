import { AuthModule } from '../auth/auth.module';
import { UserModule } from '../user/user.module';
import { Module } from '@nestjs/common';
import { RiderController } from './rider.controller';
import { RiderCoverageService } from './rider-coverage.service';
import { RiderService } from './rider.service';

@Module({
  imports: [AuthModule, UserModule],
  controllers: [RiderController],
  providers: [RiderService, RiderCoverageService],
  exports: [RiderService, RiderCoverageService],
})
export class RiderModule {}
