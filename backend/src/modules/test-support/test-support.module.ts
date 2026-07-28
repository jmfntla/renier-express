import { Module } from '@nestjs/common';
import { TestResetGuard } from './test-reset.guard';
import { TestSupportController } from './test-support.controller';
import { TestSupportService } from './test-support.service';

@Module({
  controllers: [TestSupportController],
  providers: [TestSupportService, TestResetGuard],
})
export class TestSupportModule {}
