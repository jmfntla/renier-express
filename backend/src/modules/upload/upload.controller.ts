import {
  Body,
  Controller,
  Post,
  UploadedFile,
  UseGuards,
  UseInterceptors,
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import { ApiBody, ApiConsumes, ApiOperation, ApiTags } from '@nestjs/swagger';
import { Roles } from '../../common/decorators/roles.decorator';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { UploadImageDto } from './dto/upload-image.dto';
import { UploadSignatureDto } from './dto/upload-signature.dto';
import { UploadService } from './upload.service';

@ApiTags('Uploads')
@Controller('upload')
export class UploadController {
  constructor(private readonly uploadService: UploadService) {}

  @Post('image')
  @UseGuards(AuthGuard, RolesGuard)
  @ApiOperation({
    summary: 'Upload an image (ID photo, item photo, pickup proof, POD photo)',
  })
  @ApiConsumes('multipart/form-data')
  @ApiBody({
    schema: {
      type: 'object',
      required: ['bucket', 'file'],
      properties: {
        bucket: {
          type: 'string',
          enum: [
            'dcph-ids',
            'item-photos',
            'pod-photos',
            'pickup-photos',
            'avatars',
          ],
          example: 'item-photos',
        },
        orderId: { type: 'string', example: 'ord-001-abc' },
        stopId: { type: 'string', example: 'stop-001-abc' },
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

  @Post('registration/dcph-id')
  @ApiOperation({
    summary: 'Upload a DCPH ID photo during registration before auth exists',
  })
  @ApiConsumes('multipart/form-data')
  @ApiBody({
    schema: {
      type: 'object',
      required: ['file'],
      properties: {
        file: {
          type: 'string',
          format: 'binary',
        },
      },
    },
  })
  @UseInterceptors(FileInterceptor('file'))
  uploadRegistrationDcphId(@UploadedFile() file: Express.Multer.File) {
    return this.uploadService.uploadImage({
      bucket: 'dcph-ids',
      file,
    });
  }

  @Post('signature')
  @UseGuards(AuthGuard, RolesGuard)
  @Roles('rider')
  @ApiOperation({ summary: 'Upload a signature capture' })
  @ApiConsumes('multipart/form-data')
  @ApiBody({
    schema: {
      type: 'object',
      required: ['file'],
      properties: {
        orderId: { type: 'string', example: 'ord-001-abc' },
        stopId: { type: 'string', example: 'stop-001-abc' },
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
