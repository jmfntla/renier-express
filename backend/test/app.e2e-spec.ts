import { Test, TestingModule } from '@nestjs/testing';
import { INestApplication } from '@nestjs/common';
import request from 'supertest';
import { App } from 'supertest/types';
import { AppModule } from './../src/app.module';

describe('AppController (e2e)', () => {
  let app: INestApplication<App>;
  let originalUseInMemoryStore: string | undefined;

  beforeAll(() => {
    originalUseInMemoryStore = process.env.USE_IN_MEMORY_STORE;
    process.env.USE_IN_MEMORY_STORE = 'true';
  });

  beforeEach(async () => {
    const moduleFixture: TestingModule = await Test.createTestingModule({
      imports: [AppModule],
    }).compile();

    app = moduleFixture.createNestApplication();
    await app.init();
  });

  it('/ (GET)', () => {
    return request(app.getHttpServer())
      .get('/')
      .expect(200)
      .expect('Hello World!');
  });

  it('/health (GET)', () => {
    return request(app.getHttpServer())
      .get('/health')
      .expect(200)
      .expect(({ body }) => {
        expect(body.status).toBe('ok');
        expect(body.persistence).toBe('in_memory');
      });
  });

  afterEach(async () => {
    await app.close();
  });

  afterAll(() => {
    if (originalUseInMemoryStore === undefined) {
      delete process.env.USE_IN_MEMORY_STORE;
    } else {
      process.env.USE_IN_MEMORY_STORE = originalUseInMemoryStore;
    }
  });
});
