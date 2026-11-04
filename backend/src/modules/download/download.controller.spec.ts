import { INestApplication } from '@nestjs/common';
import { Test } from '@nestjs/testing';
import helmet from 'helmet';
import request from 'supertest';
import type { App } from 'supertest/types';
import { DownloadController } from './download.controller';
import { DownloadService } from './download.service';

describe('DownloadController images', () => {
  let app: INestApplication<App>;

  beforeAll(async () => {
    const moduleRef = await Test.createTestingModule({
      controllers: [DownloadController],
      providers: [
        {
          provide: DownloadService,
          useValue: { isConfigured: () => false },
        },
      ],
    }).compile();
    app = moduleRef.createNestApplication();
    // main.ts runs helmet in front of every route. Its default for this header
    // is same-origin, which is what the route has to override.
    app.use(helmet());
    await app.init();
  });

  afterAll(async () => {
    await app.close();
  });

  it('logo is served cross-origin', async () => {
    const response = await request(app.getHttpServer())
      .get('/download/img/logo.png')
      .expect(200);

    expect(response.headers['content-type']).toBe('image/png');
    expect(response.headers['cross-origin-resource-policy']).toBe(
      'cross-origin',
    );
  });

  it('unknown image is still refused', async () => {
    await request(app.getHttpServer())
      .get('/download/img/secrets.png')
      .expect(404);
    await request(app.getHttpServer())
      .get('/download/img/..%2F..%2Fdownload.module.ts')
      .expect(404);
  });

  it('leaves helmet alone on the other routes', async () => {
    const response = await request(app.getHttpServer()).get('/download');

    expect(response.headers['cross-origin-resource-policy']).toBe(
      'same-origin',
    );
  });
});
