import { Body, Controller, Post, Query } from '@nestjs/common';
import { ApiBody, ApiOperation, ApiQuery, ApiTags } from '@nestjs/swagger';
import { TestSupportService } from './test-support.service';

@ApiTags('Test Support')
@Controller('admin/test')
export class TestSupportController {
  constructor(private readonly testSupportService: TestSupportService) {}

  @Post('reset')
  @ApiOperation({ summary: 'Reset test data (test environments only)' })
  @ApiQuery({ name: 'test_run_id', required: false, example: 'test-run-001' })
  @ApiBody({
    schema: {
      type: 'object',
      properties: {
        testRunId: { type: 'string', example: 'test-run-001' },
        test_run_id: { type: 'string', example: 'test-run-001' },
      },
    },
  })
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
