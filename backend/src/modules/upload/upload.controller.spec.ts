import { ForbiddenException } from '@nestjs/common';
import { UploadController } from './upload.controller';
import { UploadService } from './upload.service';
import { OrderRepository } from '../../repositories/order.repository';
import { StopRepository } from '../../repositories/stop.repository';
import { BatchRepository } from '../../repositories/batch.repository';
import { RiderProfileRepository } from '../../repositories/rider-profile.repository';
import { issueRegistrationUploadTicket } from './registration-ticket';
import { Profile } from '../../store/types';

function jpegFile(): Express.Multer.File {
  return {
    fieldname: 'file',
    originalname: 'photo.jpg',
    encoding: '7bit',
    mimetype: 'image/jpeg',
    size: 1024,
    buffer: Buffer.alloc(1024, 1),
  };
}

function member(overrides: Partial<Profile> = {}): Profile {
  return {
    id: 'member-1',
    role: 'member',
    ...overrides,
  } as Profile;
}

function makeController(overrides: {
  uploadImage?: jest.Mock;
  order?: unknown;
}) {
  const uploadImage = overrides.uploadImage ?? jest.fn().mockResolvedValue({});
  return {
    uploadImage,
    controller: new UploadController(
      { uploadImage } as unknown as UploadService,
      {
        getById: jest.fn().mockResolvedValue(overrides.order),
      } as unknown as OrderRepository,
      {
        listForOrder: jest.fn().mockResolvedValue([]),
      } as unknown as StopRepository,
      {
        getById: jest.fn().mockResolvedValue(undefined),
      } as unknown as BatchRepository,
      {
        getByProfileId: jest.fn().mockResolvedValue(undefined),
      } as unknown as RiderProfileRepository,
    ),
  };
}

describe('UploadController', () => {
  const originalSecret = process.env.JWT_SECRET;

  beforeAll(() => {
    process.env.JWT_SECRET = 'test-secret-for-registration-tickets';
  });

  afterAll(() => {
    process.env.JWT_SECRET = originalSecret;
  });

  it('routes registration DCPH uploads to the locked dcph-ids bucket', async () => {
    const { controller, uploadImage } = makeController({
      uploadImage: jest.fn().mockResolvedValue({
        bucket: 'dcph-ids',
        objectPath: '123.jpg',
        signedUrl: 'https://example.test/123.jpg',
      }),
    });

    const { ticket } = issueRegistrationUploadTicket();
    await controller.uploadRegistrationDcphId(jpegFile(), ticket);

    expect(uploadImage).toHaveBeenCalledWith({
      bucket: 'dcph-ids',
      file: expect.objectContaining({ originalname: 'photo.jpg' }),
    });
  });

  it('refuses a pre-auth registration upload without a valid ticket', async () => {
    const { controller, uploadImage } = makeController({});

    await expect(
      controller.uploadRegistrationDcphId(jpegFile(), undefined),
    ).rejects.toBeInstanceOf(ForbiddenException);
    await expect(
      controller.uploadRegistrationDcphId(jpegFile(), '123.deadbeef'),
    ).rejects.toBeInstanceOf(ForbiddenException);
    expect(uploadImage).not.toHaveBeenCalled();
  });

  it('stops a member writing into a rider-only evidence bucket', async () => {
    const { controller, uploadImage } = makeController({});

    await expect(
      controller.uploadImage({ user: member() }, jpegFile(), {
        bucket: 'pod-photos',
        orderId: 'ord-1',
      }),
    ).rejects.toBeInstanceOf(ForbiddenException);
    expect(uploadImage).not.toHaveBeenCalled();
  });

  it("stops a member attaching a photo to somebody else's order", async () => {
    const { controller, uploadImage } = makeController({
      order: { id: 'ord-1', senderId: 'someone-else' },
    });

    await expect(
      controller.uploadImage({ user: member() }, jpegFile(), {
        bucket: 'item-photos',
        orderId: 'ord-1',
      }),
    ).rejects.toThrow(/not found/i);
    expect(uploadImage).not.toHaveBeenCalled();
  });

  it('allows a member to attach a photo to their own order', async () => {
    const { controller, uploadImage } = makeController({
      order: { id: 'ord-1', senderId: 'member-1' },
    });

    await controller.uploadImage({ user: member() }, jpegFile(), {
      bucket: 'item-photos',
      orderId: 'ord-1',
    });

    expect(uploadImage).toHaveBeenCalledWith(
      expect.objectContaining({ bucket: 'item-photos', orderId: 'ord-1' }),
    );
  });
});
