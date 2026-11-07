import { Logger } from '@nestjs/common';
import { DeleteObjectCommand } from '@aws-sdk/client-s3';
import { ConfigService } from '@nestjs/config';
import { UploadService } from './upload.service';

// Uploads are validated against the file's actual leading bytes, not the
// client-supplied MIME header, so fixtures carry real magic numbers.
const JPEG_MAGIC = [0xff, 0xd8, 0xff];
const PNG_MAGIC = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];

function withMagic(signature: number[], size: number): Buffer {
  const buffer = Buffer.alloc(size, 1);
  Buffer.from(signature).copy(buffer, 0);
  return buffer;
}

function jpegFile(size = 1024): Express.Multer.File {
  return {
    fieldname: 'file',
    originalname: 'photo.jpg',
    encoding: '7bit',
    mimetype: 'image/jpeg',
    size,
    buffer: withMagic(JPEG_MAGIC, size),
  } as unknown as Express.Multer.File;
}

function pngFile(size = 1024): Express.Multer.File {
  return {
    fieldname: 'file',
    originalname: 'sig.png',
    encoding: '7bit',
    mimetype: 'image/png',
    size,
    buffer: withMagic(PNG_MAGIC, size),
  } as unknown as Express.Multer.File;
}

/** A file that lies about its type: JPEG header, non-image bytes. */
function disguisedFile(size = 1024): Express.Multer.File {
  return {
    fieldname: 'file',
    originalname: 'payload.jpg',
    encoding: '7bit',
    mimetype: 'image/jpeg',
    size,
    buffer: Buffer.alloc(size, 1),
  } as unknown as Express.Multer.File;
}

/** Object storage is unconfigured, which is the dev/demo shape. */
function service(): UploadService {
  return new UploadService({
    get: () => 'memory',
  } as unknown as ConfigService);
}

describe('UploadService', () => {
  const originalBucket = process.env.S3_BUCKET;

  beforeEach(() => {
    delete process.env.S3_BUCKET;
  });

  afterAll(() => {
    if (originalBucket === undefined) {
      delete process.env.S3_BUCKET;
    } else {
      process.env.S3_BUCKET = originalBucket;
    }
  });

  it('deletes only the exact namespaced key, never listing shared storage', async () => {
    process.env.S3_BUCKET = 'shared-bucket';
    const upload = service();
    const send = jest.fn().mockResolvedValue({});
    Object.defineProperty(upload, 's3', { get: () => ({ send }) });
    expect(await upload.deleteObject('avatars', 'member/photo.jpg')).toBe(true);
    expect(await upload.deleteObject('dcph-ids', 'id.jpg')).toBe(true);
    expect(send).toHaveBeenCalledTimes(2);
    expect(send.mock.calls[0][0]).toBeInstanceOf(DeleteObjectCommand);
    expect(send.mock.calls.map(([command]) => command.input)).toEqual([
      { Bucket: 'shared-bucket', Key: 'avatars/member/photo.jpg' },
      { Bucket: 'shared-bucket', Key: 'dcph-ids/id.jpg' },
    ]);
    const warn = jest
      .spyOn(Logger.prototype, 'warn')
      .mockImplementation(() => undefined);
    send.mockRejectedValue(new Error('private storage credential details'));
    expect(await upload.deleteObject('avatars', 'member/photo.jpg')).toBe(
      false,
    );
    expect(warn).toHaveBeenCalledWith('Object deletion failed');
    warn.mockRestore();
  });

  it('skips deletion when S3 is unset or the path is empty', async () => {
    const upload = service();
    const send = jest.fn();
    Object.defineProperty(upload, 's3', { get: () => ({ send }) });
    expect(await upload.deleteObject('avatars', 'photo.jpg')).toBe(false);
    process.env.S3_BUCKET = 'shared-bucket';
    expect(await upload.deleteObject('avatars', ' ')).toBe(false);
    expect(send).not.toHaveBeenCalled();
  });

  it('builds POD object paths under {orderId}/{stopId}-{ts}.jpg', () => {
    expect(
      service().buildObjectPath({
        bucket: 'pod-photos',
        ext: 'jpg',
        orderId: 'order-1',
        stopId: 'stop-2',
        now: new Date(1700000000000),
      }),
    ).toBe('order-1/stop-2-1700000000000.jpg');
  });

  it('rejects an image whose declared type is not JPEG', async () => {
    await expect(
      service().uploadImage({ bucket: 'item-photos', file: pngFile() }),
    ).rejects.toThrow(/must be JPEG/i);
  });

  it('rejects a file that claims to be a JPEG but is not', async () => {
    await expect(
      service().uploadImage({ bucket: 'item-photos', file: disguisedFile() }),
    ).rejects.toThrow(/must be JPEG/i);
  });

  it('rejects an oversized image before looking at its contents', async () => {
    await expect(
      service().uploadImage({
        bucket: 'item-photos',
        file: jpegFile(6 * 1024 * 1024),
      }),
    ).rejects.toThrow(/5 MB/i);
  });

  it('requires PNG for signatures', async () => {
    await expect(
      service().uploadSignature({ file: jpegFile() }),
    ).rejects.toThrow(/must be PNG/i);
  });

  it('throws when no file is provided', async () => {
    await expect(
      service().uploadImage({ bucket: 'item-photos', file: undefined }),
    ).rejects.toThrow();
  });

  it('reports clearly when object storage is not configured', async () => {
    await expect(
      service().uploadImage({ bucket: 'pod-photos', file: jpegFile() }),
    ).rejects.toThrow(/object storage/i);
  });

  it('returns no signed URL rather than failing when storage is unconfigured', async () => {
    await expect(
      service().createSignedUrl('pod-photos', 'order-1/photo.jpg'),
    ).resolves.toBeUndefined();
  });
});
