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
import { PodService } from './pod.service';
import { CreatePodDto } from './dto/create-pod.dto';

const orderIdParam = parseEntityId('That booking link is not valid.');

@ApiTags('Proof of Delivery')
@Controller('orders')
@UseGuards(AuthGuard, RolesGuard)
export class PodController {
  constructor(private readonly podService: PodService) {}

  @Post(':id/pod')
  @Roles('rider')
  @ApiOperation({ summary: 'Submit proof of delivery for an order' })
  @ApiParam({ name: 'id', example: EXAMPLE_ENTITY_ID })
  create(
    @Param('id', orderIdParam) id: string,
    @Req() request: { user: Profile },
    @Body() dto: CreatePodDto,
  ) {
    return this.podService.create(id, request.user, dto);
  }
}
