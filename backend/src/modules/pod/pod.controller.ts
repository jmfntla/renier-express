import { Body, Controller, Param, Post, Req, UseGuards } from '@nestjs/common';
import { ApiOperation, ApiParam, ApiTags } from '@nestjs/swagger';
import { Roles } from '../../common/decorators/roles.decorator';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { Profile } from '../../store/types';
import { PodService } from './pod.service';
import { CreatePodDto } from './dto/create-pod.dto';

@ApiTags('Proof of Delivery')
@Controller('orders')
@UseGuards(AuthGuard, RolesGuard)
export class PodController {
  constructor(private readonly podService: PodService) {}

  @Post(':id/pod')
  @Roles('rider')
  @ApiOperation({ summary: 'Submit proof of delivery for an order' })
  @ApiParam({ name: 'id', example: 'ord-001-abc' })
  create(
    @Param('id') id: string,
    @Req() request: { user: Profile },
    @Body() dto: CreatePodDto,
  ) {
    return this.podService.create(id, request.user, dto);
  }
}
