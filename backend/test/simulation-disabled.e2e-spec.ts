import { INestApplication } from '@nestjs/common';
import { Test } from '@nestjs/testing';
import request from 'supertest';
import { App } from 'supertest/types';

/**
 * The layer teams skip.
 *
 * Bootstrap-time exclusion and a startup assertion both rest on
 * SIMULATION_ENABLED being what someone believed it was. This asserts the
 * observable consequence instead: with the flag off, the simulation routes do
 * not exist. A reachable clock-manipulation endpoint in production is not
 * something you want to discover from the outside.
 *
 * AppModule reads the flag once, at import time, so the environment is set
 * before it is required and the whole scenario lives in its own file — Jest
 * gives each file a fresh module registry, and resetting the registry mid-file
 * would reload @nestjs/core and break Reflector identity.
 */
describe('simulation routes are absent when the flag is off', () => {
  const ROUTES: Array<['get' | 'post', string]> = [
    ['get', '/simulation'],
    ['get', '/simulation/clock'],
    ['post', '/simulation/clock/advance'],
    ['post', '/simulation/clock/set'],
    ['post', '/simulation/clock/reset'],
    ['post', '/simulation/tick'],
    ['post', '/simulation/runs'],
    ['get', '/simulation/runs'],
    ['post', '/simulation/teardown'],
    ['get', '/simulation/state'],
    ['get', '/simulation/actors'],
    ['get', '/simulation/restore-points'],
    ['post', '/simulation/restore-points'],
    [
      'post',
      '/simulation/restore-points/00000000-0000-0000-0000-000000000000/rollback',
    ],
    [
      'post',
      '/simulation/restore-points/00000000-0000-0000-0000-000000000000/release',
    ],
  ];

  let app: INestApplication<App>;

  beforeAll(async () => {
    delete process.env.SIMULATION_ENABLED;
    process.env.PERSISTENCE_MODE = 'memory';
    // eslint-disable-next-line @typescript-eslint/no-require-imports
    const { AppModule } = require('../src/app.module') as {
      AppModule: new () => unknown;
    };
    const moduleRef = await Test.createTestingModule({
      imports: [AppModule],
    }).compile();
    app = moduleRef.createNestApplication();
    await app.init();
  });

  afterAll(async () => {
    await app?.close();
  });

  it.each(ROUTES)('%s %s returns 404', async (method, route) => {
    const response = await request(app.getHttpServer())[method](route);
    expect(response.status).toBe(404);
  });
});
