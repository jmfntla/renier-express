import { Module } from '@nestjs/common';
import { TestSupportController } from './test-support.controller';
import { TestSupportService } from './test-support.service';

@Module({
  controllers: [TestSupportController],
  providers: [TestSupportService],
})
export class TestSupportModule {}
