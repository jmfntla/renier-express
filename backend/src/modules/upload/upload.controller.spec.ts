import { UploadController } from './upload.controller';
import { UploadService } from './upload.service';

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

describe('UploadController', () => {
  it('routes registration DCPH uploads to the locked dcph-ids bucket', async () => {
    const uploadImage = jest.fn().mockResolvedValue({
      bucket: 'dcph-ids',
      objectPath: '123.jpg',
      signedUrl: 'https://example.test/123.jpg',
    });
    const controller = new UploadController({
      uploadImage,
    } as unknown as UploadService);

    await controller.uploadRegistrationDcphId(jpegFile());

    expect(uploadImage).toHaveBeenCalledWith({
      bucket: 'dcph-ids',
      file: expect.objectContaining({ originalname: 'photo.jpg' }),
    });
  });
});
