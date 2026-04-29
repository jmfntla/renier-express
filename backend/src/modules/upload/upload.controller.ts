import {
  Body,
  Controller,
  Post,
  UploadedFile,
  UseGuards,
  UseInterceptors,
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import { ApiBody, ApiConsumes } from '@nestjs/swagger';
import { Roles } from '../../common/decorators/roles.decorator';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { UploadImageDto } from './dto/upload-image.dto';
import { UploadSignatureDto } from './dto/upload-signature.dto';
import { UploadService } from './upload.service';

@Controller('upload')
@UseGuards(AuthGuard, RolesGuard)
export class UploadController {
  constructor(private readonly uploadService: UploadService) {}

  @Post('image')
  @ApiConsumes('multipart/form-data')
  @ApiBody({
    schema: {
      type: 'object',
      required: ['bucket', 'file'],
      properties: {
        bucket: {
          type: 'string',
          enum: ['dcph-ids', 'item-photos', 'pod-photos'],
        },
        orderId: { type: 'string' },
        stopId: { type: 'string' },
        file: {
          type: 'string',
          format: 'binary',
        },
      },
    },
  })
  @UseInterceptors(FileInterceptor('file'))
  uploadImage(
    @UploadedFile() file: Express.Multer.File,
    @Body() dto: UploadImageDto,
  ) {
    return this.uploadService.uploadImage({
      bucket: dto.bucket,
      file,
      orderId: dto.orderId,
      stopId: dto.stopId,
    });
  }

  @Post('signature')
  @Roles('rider')
  @ApiConsumes('multipart/form-data')
  @ApiBody({
    schema: {
      type: 'object',
      required: ['file'],
      properties: {
        orderId: { type: 'string' },
        stopId: { type: 'string' },
        file: {
          type: 'string',
          format: 'binary',
        },
      },
    },
  })
  @UseInterceptors(FileInterceptor('file'))
  uploadSignature(
    @UploadedFile() file: Express.Multer.File,
    @Body() dto: UploadSignatureDto,
  ) {
    return this.uploadService.uploadSignature({
      file,
      orderId: dto.orderId,
      stopId: dto.stopId,
    });
  }
}
