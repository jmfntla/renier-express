import { Body, Controller, Param, Post, Req, UseGuards } from '@nestjs/common';
import { Roles } from '../../common/decorators/roles.decorator';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { Profile } from '../../store/types';
import { PodService } from './pod.service';
import { CreatePodDto } from './dto/create-pod.dto';

@Controller('orders')
@UseGuards(AuthGuard, RolesGuard)
export class PodController {
  constructor(private readonly podService: PodService) {}

  @Post(':id/pod')
  @Roles('rider')
  create(
    @Param('id') id: string,
    @Req() request: { user: Profile },
    @Body() dto: CreatePodDto,
  ) {
    return this.podService.create(id, request.user, dto);
  }
}
