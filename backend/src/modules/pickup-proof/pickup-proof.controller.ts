import { Body, Controller, Param, Post, Req, UseGuards } from '@nestjs/common';
import { ApiOperation, ApiParam, ApiTags } from '@nestjs/swagger';
import { Roles } from '../../common/decorators/roles.decorator';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { Profile } from '../../store/types';
import {
  EXAMPLE_ENTITY_ID,
  parseEntityId,
} from '../../common/pipes/parse-entity-id.pipe';
import { CreatePickupProofDto } from './dto/create-pickup-proof.dto';
import { PickupProofService } from './pickup-proof.service';

const orderIdParam = parseEntityId('That booking link is not valid.');

@ApiTags('Proof of Pickup')
@Controller('orders')
@UseGuards(AuthGuard, RolesGuard)
export class PickupProofController {
  constructor(private readonly pickupProofService: PickupProofService) {}

  @Post(':id/pickup-proof')
  @Roles('rider')
  @ApiOperation({ summary: 'Submit proof of pickup for an order' })
  @ApiParam({ name: 'id', example: EXAMPLE_ENTITY_ID })
  create(
    @Param('id', orderIdParam) id: string,
    @Req() request: { user: Profile },
    @Body() dto: CreatePickupProofDto,
  ) {
    return this.pickupProofService.create(id, request.user, dto);
  }
}
