import { Body, Controller, Post, Query } from '@nestjs/common';
import { TestSupportService } from './test-support.service';

@Controller('admin/test')
export class TestSupportController {
  constructor(private readonly testSupportService: TestSupportService) {}

  @Post('reset')
  reset(
    @Query('test_run_id') testRunIdFromQuery?: string,
    @Body() body?: { testRunId?: string; test_run_id?: string },
  ) {
    const testRunId =
      body?.testRunId?.trim() ||
      body?.test_run_id?.trim() ||
      testRunIdFromQuery?.trim();
    return this.testSupportService.reset(testRunId);
  }
}
