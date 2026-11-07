import { Module } from '@nestjs/common';
import { AuthModule } from '../auth/auth.module';
import { UploadModule } from '../upload/upload.module';
import { AccountController } from './account.controller';
import { DataExportService } from './data-export.service';
import { AccountService } from './account.service';

@Module({
  imports: [UploadModule, AuthModule],
  controllers: [AccountController],
  providers: [AccountService, DataExportService],
  exports: [AccountService],
})
export class AccountModule {}
