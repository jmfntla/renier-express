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
import { ApiOperation, ApiParam, ApiTags } from '@nestjs/swagger';
import { AuthGuard } from '../../common/guards/auth.guard';
import { Profile } from '../../store/types';
import { AddressDto } from './dto/address.dto';
import { AddressService } from './address.service';

@ApiTags('Addresses')
@Controller('addresses')
@UseGuards(AuthGuard)
export class AddressController {
  constructor(private readonly addressService: AddressService) {}

  @Get()
  @ApiOperation({ summary: 'List saved addresses for the current user' })
  list(@Req() request: { user: Profile }) {
    return this.addressService.list(request.user);
  }

  @Post()
  @ApiOperation({ summary: 'Create a new saved address' })
  create(@Req() request: { user: Profile }, @Body() dto: AddressDto) {
    return this.addressService.create(request.user, dto);
  }

  @Patch(':id')
  @ApiOperation({ summary: 'Update a saved address' })
  @ApiParam({ name: 'id', example: 'addr-001-abc' })
  update(
    @Req() request: { user: Profile },
    @Param('id') id: string,
    @Body() dto: AddressDto,
  ) {
    return this.addressService.update(request.user, id, dto);
  }

  @Delete(':id')
  @ApiOperation({ summary: 'Delete a saved address' })
  @ApiParam({ name: 'id', example: 'addr-001-abc' })
  delete(@Req() request: { user: Profile }, @Param('id') id: string) {
    return this.addressService.delete(request.user, id);
  }
}
