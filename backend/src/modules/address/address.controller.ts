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
import {
  EXAMPLE_ENTITY_ID,
  parseEntityId,
} from '../../common/pipes/parse-entity-id.pipe';
import { AddressService } from './address.service';

const addressIdParam = parseEntityId('That address link is not valid.');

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
  @ApiParam({ name: 'id', example: EXAMPLE_ENTITY_ID })
  update(
    @Req() request: { user: Profile },
    @Param('id', addressIdParam) id: string,
    @Body() dto: AddressDto,
  ) {
    return this.addressService.update(request.user, id, dto);
  }

  @Delete(':id')
  @ApiOperation({ summary: 'Delete a saved address' })
  @ApiParam({ name: 'id', example: EXAMPLE_ENTITY_ID })
  delete(
    @Req() request: { user: Profile },
    @Param('id', addressIdParam) id: string,
  ) {
    return this.addressService.delete(request.user, id);
  }
}
