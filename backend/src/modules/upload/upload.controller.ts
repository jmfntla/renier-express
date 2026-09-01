import {
  BadRequestException,
  Body,
  Controller,
  ForbiddenException,
  Headers,
  NotFoundException,
  Post,
  Req,
  UploadedFile,
  UseGuards,
  UseInterceptors,
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import { Throttle } from '@nestjs/throttler';
import {
  ApiBody,
  ApiConsumes,
  ApiHeader,
  ApiOperation,
  ApiTags,
} from '@nestjs/swagger';
import { Roles } from '../../common/decorators/roles.decorator';
import { AuthGuard } from '../../common/guards/auth.guard';
import { RolesGuard } from '../../common/guards/roles.guard';
import { OrderRepository } from '../../repositories/order.repository';
import { RiderProfileRepository } from '../../repositories/rider-profile.repository';
import { StopRepository } from '../../repositories/stop.repository';
import { BatchRepository } from '../../repositories/batch.repository';
import { Profile } from '../../store/types';
import { UploadImageDto } from './dto/upload-image.dto';
import { UploadSignatureDto } from './dto/upload-signature.dto';
import {
  assertBucketAllowedForRole,
  requiresOrderOwnership,
} from './upload-authorization';
import {
  issueRegistrationUploadTicket,
  isValidRegistrationUploadTicket,
} from './registration-ticket';
import { UploadService } from './upload.service';

const REGISTRATION_TICKET_HEADER = 'x-registration-upload-ticket';

@ApiTags('Uploads')
@Controller('upload')
export class UploadController {
  constructor(
    private readonly uploadService: UploadService,
    private readonly orders: OrderRepository,
    private readonly stops: StopRepository,
    private readonly batches: BatchRepository,
    private readonly riderProfiles: RiderProfileRepository,
  ) {}

  /**
   * An uploader must be able to point at the order they claim the file belongs
   * to. Without this any signed-in member could attach a photo to somebody
   * else's delivery.
   */
  private async assertOrderAccess(
    user: Profile,
    orderId: string | undefined,
  ): Promise<void> {
    if (!orderId) {
      throw new BadRequestException(
        'orderId is required when uploading to this bucket',
      );
    }

    const order = await this.orders.getById(orderId);
    if (!order) {
      throw new NotFoundException('Order not found');
    }

    if (user.role === 'admin') {
      return;
    }

    if (user.role === 'member') {
      if (order.senderId !== user.id) {
        throw new NotFoundException('Order not found');
      }
      return;
    }

    // Riders may only attach evidence to an order on one of their own batches.
    const rider = await this.riderProfiles.getByProfileId(user.id);
    if (!rider) {
      throw new ForbiddenException('Rider profile not found');
    }
    const stops = await this.stops.listForOrder(orderId);
    const batchIds = [
      ...new Set(
        stops.map((stop) => stop.batchId).filter((id): id is string => !!id),
      ),
    ];
    const batches = await Promise.all(
      batchIds.map((batchId) => this.batches.getById(batchId)),
    );
    if (!batches.some((batch) => batch?.assignedRiderId === rider.id)) {
      throw new NotFoundException('Order not found');
    }
  }

  @Post('image')
  @UseGuards(AuthGuard, RolesGuard)
  @Throttle({ default: { limit: 30, ttl: 60_000 } })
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
  async uploadImage(
    @Req() request: { user: Profile },
    @UploadedFile() file: Express.Multer.File,
    @Body() dto: UploadImageDto,
  ) {
    assertBucketAllowedForRole(dto.bucket, request.user.role);
    if (requiresOrderOwnership(dto.bucket)) {
      await this.assertOrderAccess(request.user, dto.orderId);
    }

    return this.uploadService.uploadImage({
      bucket: dto.bucket,
      file,
      orderId: dto.orderId,
      stopId: dto.stopId,
    });
  }

  @Post('registration/ticket')
  @Throttle({ default: { limit: 5, ttl: 60_000 } })
  @ApiOperation({
    summary:
      'Get a short-lived ticket authorizing one pre-auth ID photo upload',
  })
  registrationTicket() {
    return issueRegistrationUploadTicket();
  }

  @Post('registration/dcph-id')
  @Throttle({ default: { limit: 5, ttl: 60_000 } })
  @ApiOperation({
    summary: 'Upload a DCPH ID photo during registration before auth exists',
  })
  @ApiHeader({
    name: REGISTRATION_TICKET_HEADER,
    description:
      'Ticket from POST /upload/registration/ticket. Required — the endpoint cannot use the auth guard because no account exists yet.',
    required: true,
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
  async uploadRegistrationDcphId(
    @UploadedFile() file: Express.Multer.File,
    @Headers(REGISTRATION_TICKET_HEADER) ticket?: string,
  ) {
    if (!isValidRegistrationUploadTicket(ticket)) {
      throw new ForbiddenException(
        'Start registration again — this upload link has expired.',
      );
    }
    return this.uploadService.uploadImage({
      bucket: 'dcph-ids',
      file,
    });
  }

  @Post('signature')
  @UseGuards(AuthGuard, RolesGuard)
  @Roles('rider')
  @Throttle({ default: { limit: 30, ttl: 60_000 } })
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
  async uploadSignature(
    @Req() request: { user: Profile },
    @UploadedFile() file: Express.Multer.File,
    @Body() dto: UploadSignatureDto,
  ) {
    await this.assertOrderAccess(request.user, dto.orderId);
    return this.uploadService.uploadSignature({
      file,
      orderId: dto.orderId,
      stopId: dto.stopId,
    });
  }
}
