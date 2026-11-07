import { Module } from '@nestjs/common';
import { AuthModule } from '../auth/auth.module';
import { AccountModule } from '../account/account.module';
import { NotificationModule } from '../notification/notification.module';
import { UploadModule } from '../upload/upload.module';
import { RiderModule } from '../rider/rider.module';
import { ReconciliationModule } from '../reconciliation/reconciliation.module';
import {
  AccountDeletionController,
  AdminDeletionRequestsController,
} from './account-deletion.controller';
import { AccountDeletionService } from './account-deletion.service';
@Module({
  imports: [
    AuthModule,
    AccountModule,
    NotificationModule,
    UploadModule,
    RiderModule,
    ReconciliationModule,
  ],
  controllers: [AccountDeletionController, AdminDeletionRequestsController],
  providers: [AccountDeletionService],
  exports: [AccountDeletionService],
})
export class AccountDeletionModule {}
