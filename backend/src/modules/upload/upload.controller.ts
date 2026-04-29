import {
  Body,
  Controller,
  Post,
  UploadedFile,
  UseGuards,
  UseInterceptors,
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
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
