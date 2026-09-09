import {
  Body,
  Controller,
  Get,
  Param,
  Post,
  Req,
  UseGuards,
} from '@nestjs/common';
import { ApiOperation, ApiParam, ApiTags } from '@nestjs/swagger';
import { Roles } from '../../common/decorators/roles.decorator';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { Profile } from '../../store/types';
import { RecordRemittanceDto } from './dto/record-remittance.dto';
import {
  EXAMPLE_ENTITY_ID,
  parseEntityId,
} from '../../common/pipes/parse-entity-id.pipe';
import { ReconciliationService } from './reconciliation.service';

const riderIdParam = parseEntityId('That rider link is not valid.');

@ApiTags('Admin — Cash reconciliation')
@Controller('admin/cash')
@UseGuards(AuthGuard, RolesGuard)
@Roles('admin')
export class ReconciliationController {
  constructor(private readonly reconciliation: ReconciliationService) {}

  @Get('positions')
  @ApiOperation({
    summary: 'Cash collected vs handed in per rider, and what is outstanding',
  })
  positions() {
    return this.reconciliation.cashPositions();
  }

  @Get('shortfalls')
  @ApiOperation({ summary: 'Deliveries closed for less than the amount due' })
  shortfalls() {
    return this.reconciliation.shortfalls();
  }

  @Get('riders/:riderId/remittances')
  @ApiOperation({ summary: 'Cash hand-in history for one rider' })
  @ApiParam({ name: 'riderId', example: EXAMPLE_ENTITY_ID })
  list(@Param('riderId', riderIdParam) riderId: string) {
    return this.reconciliation.listRemittances(riderId);
  }

  @Post('riders/:riderId/remittances')
  @ApiOperation({ summary: 'Record cash handed in by a rider' })
  @ApiParam({ name: 'riderId', example: EXAMPLE_ENTITY_ID })
  record(
    @Req() request: { user: Profile },
    @Param('riderId', riderIdParam) riderId: string,
    @Body() dto: RecordRemittanceDto,
  ) {
    return this.reconciliation.recordRemittance(request.user, riderId, dto);
  }
}
