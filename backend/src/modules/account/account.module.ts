import { Module } from '@nestjs/common';
import { UploadModule } from '../upload/upload.module';
import { AccountController } from './account.controller';
import { AccountService } from './account.service';

@Module({
  imports: [UploadModule],
  controllers: [AccountController],
  providers: [AccountService],
  exports: [AccountService],
})
export class AccountModule {}
