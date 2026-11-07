import { Module } from '@nestjs/common';
import { UploadModule } from '../upload/upload.module';
import { RetentionController } from './retention.controller';
import { RetentionService } from './retention.service';

@Module({
  imports: [UploadModule],
  controllers: [RetentionController],
  providers: [RetentionService],
})
export class RetentionModule {}
