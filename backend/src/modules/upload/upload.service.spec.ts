import { ConfigService } from '@nestjs/config';
import { Test } from '@nestjs/testing';
import { SupabaseService } from '../../supabase/supabase.service';
import { UploadService } from './upload.service';

interface StorageMock {
  uploadResult: { error: { message: string } | null };
  signedUrlResult: {
    data: { signedUrl: string } | null;
    error: { message: string } | null;
  };
  uploadCalls: Array<{ bucket: string; path: string; contentType: string }>;
  signCalls: Array<{ bucket: string; path: string; ttl: number }>;
}

function buildSupabaseMock(state: StorageMock): SupabaseService {
  const fromImpl = (bucket: string) => ({
    upload: (path: string, _buffer: Buffer, opts: { contentType: string }) => {
      state.uploadCalls.push({ bucket, path, contentType: opts.contentType });
      return Promise.resolve(state.uploadResult);
    },
    createSignedUrl: (path: string, ttl: number) => {
      state.signCalls.push({ bucket, path, ttl });
      return Promise.resolve(state.signedUrlResult);
    },
  });
  return {
    adminClient: { storage: { from: fromImpl } },
    authClient: undefined,
    client: { storage: { from: fromImpl } },
  } as unknown as SupabaseService;
}

function jpegFile(size = 1024): Express.Multer.File {
  return {
    fieldname: 'file',
    originalname: 'photo.jpg',
    encoding: '7bit',
    mimetype: 'image/jpeg',
    size,
    buffer: Buffer.alloc(size, 1),
  };
}

function pngFile(size = 1024): Express.Multer.File {
  return {
    fieldname: 'file',
    originalname: 'sig.png',
    encoding: '7bit',
    mimetype: 'image/png',
    size,
    buffer: Buffer.alloc(size, 1),
  };
}

async function build(state: StorageMock): Promise<UploadService> {
  const moduleRef = await Test.createTestingModule({
    providers: [
      UploadService,
      { provide: SupabaseService, useValue: buildSupabaseMock(state) },
      {
        provide: ConfigService,
        useValue: {
          get: (key: string) =>
            key === 'USE_IN_MEMORY_STORE' ? 'false' : undefined,
        },
      },
    ],
  }).compile();
  return moduleRef.get(UploadService);
}

function emptyState(): StorageMock {
  return {
    uploadResult: { error: null },
    signedUrlResult: {
      data: { signedUrl: 'https://example.test/signed' },
      error: null,
    },
    uploadCalls: [],
    signCalls: [],
  };
}

describe('UploadService', () => {
  it('builds POD object paths under {orderId}/{stopId}-{ts}.jpg', () => {
    const path = new UploadService(
      { adminClient: undefined } as unknown as SupabaseService,
      {
        get: () => 'false',
      } as unknown as ConfigService,
    ).buildObjectPath({
      bucket: 'pod-photos',
      ext: 'jpg',
      orderId: 'order-1',
      stopId: 'stop-2',
      now: new Date(1700000000000),
    });
    expect(path).toBe('order-1/stop-2-1700000000000.jpg');
  });

  it('uploads JPEG image and returns signed URL', async () => {
    const state = emptyState();
    const service = await build(state);
    const result = await service.uploadImage({
      bucket: 'pod-photos',
      file: jpegFile(),
      orderId: 'o1',
      stopId: 's1',
    });
    expect(result.bucket).toBe('pod-photos');
    expect(result.objectPath).toMatch(/^o1\/s1-\d+\.jpg$/);
    expect(result.signedUrl).toBe('https://example.test/signed');
    expect(state.uploadCalls).toHaveLength(1);
    expect(state.uploadCalls[0].bucket).toBe('pod-photos');
    expect(state.uploadCalls[0].contentType).toBe('image/jpeg');
    expect(state.signCalls[0].ttl).toBe(3600);
  });

  it('rejects non-JPEG image upload', async () => {
    const service = await build(emptyState());
    await expect(
      service.uploadImage({
        bucket: 'pod-photos',
        file: pngFile(),
      }),
    ).rejects.toThrow('Image must be JPEG');
  });

  it('rejects oversized image', async () => {
    const service = await build(emptyState());
    await expect(
      service.uploadImage({
        bucket: 'pod-photos',
        file: jpegFile(6 * 1024 * 1024),
      }),
    ).rejects.toThrow('5 MB');
  });

  it('routes signature uploads to signatures bucket and requires PNG', async () => {
    const state = emptyState();
    const service = await build(state);
    await service.uploadSignature({
      file: pngFile(),
      orderId: 'o1',
      stopId: 's1',
    });
    expect(state.uploadCalls[0].bucket).toBe('signatures');
    expect(state.uploadCalls[0].path).toMatch(/^o1\/s1-\d+\.png$/);

    await expect(
      service.uploadSignature({ file: jpegFile() }),
    ).rejects.toThrow('Signature must be PNG');
  });

  it('throws when no file is provided', async () => {
    const service = await build(emptyState());
    await expect(
      service.uploadImage({ bucket: 'pod-photos', file: undefined }),
    ).rejects.toThrow('File is required');
  });

  it('throws NotImplemented in memory mode', async () => {
    const moduleRef = await Test.createTestingModule({
      providers: [
        UploadService,
        {
          provide: SupabaseService,
          useValue: { adminClient: undefined } as unknown as SupabaseService,
        },
        {
          provide: ConfigService,
          useValue: { get: () => 'true' },
        },
      ],
    }).compile();
    const service = moduleRef.get(UploadService);
    await expect(
      service.uploadImage({ bucket: 'pod-photos', file: jpegFile() }),
    ).rejects.toThrow('Supabase persistence');
  });
});
