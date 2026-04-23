import {
  Body,
  Controller,
  Delete,
  Get,
  Param,
  Patch,
  Post,
  Req,
  UseGuards,
} from '@nestjs/common';
import { AuthGuard } from '../../common/guards/auth.guard';
import { Profile } from '../../store/types';
import { AddressDto } from './dto/address.dto';
import { AddressService } from './address.service';

@Controller('addresses')
@UseGuards(AuthGuard)
export class AddressController {
  constructor(private readonly addressService: AddressService) {}

  @Get()
  list(@Req() request: { user: Profile }) {
    return this.addressService.list(request.user);
  }

  @Post()
  create(@Req() request: { user: Profile }, @Body() dto: AddressDto) {
    return this.addressService.create(request.user, dto);
  }

  @Patch(':id')
  update(
    @Req() request: { user: Profile },
    @Param('id') id: string,
    @Body() dto: AddressDto,
  ) {
    return this.addressService.update(request.user, id, dto);
  }

  @Delete(':id')
  delete(@Req() request: { user: Profile }, @Param('id') id: string) {
    return this.addressService.delete(request.user, id);
  }
}
