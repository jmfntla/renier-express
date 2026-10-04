import { INestApplication } from '@nestjs/common';
import { Test } from '@nestjs/testing';
import request from 'supertest';
import { App } from 'supertest/types';

/**
 * The other half of the gate: with the flag on the routes exist, and they are
 * still behind admin auth rather than open. A harness that registers itself
 * but forgets its guard is the same incident by a different route.
 */
describe('simulation routes when the flag is on', () => {
  let app: INestApplication<App>;

  beforeAll(async () => {
    process.env.SIMULATION_ENABLED = 'true';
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
    delete process.env.SIMULATION_ENABLED;
    await app?.close();
  });

  it.each([
    ['get', '/simulation/clock'],
    ['get', '/simulation/state'],
    ['get', '/simulation/actors'],
    ['get', '/simulation/runs'],
    ['post', '/simulation/tick'],
    ['post', '/simulation/clock/advance'],
    ['post', '/simulation/runs'],
    ['post', '/simulation/teardown'],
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
  ] as Array<['get' | 'post', string]>)(
    '%s %s is registered but rejects an unauthenticated caller',
    async (method, route) => {
      const response = await request(app.getHttpServer())[method](route);
      expect(response.status).not.toBe(404);
      expect([401, 403]).toContain(response.status);
    },
  );

  it('offers restore points and the visibility choice in the panel', async () => {
    // These two are the only answers to "my seeded orders are not in the app"
    // and "how do I undo this". A panel that does not surface them leaves the
    // operator at the same two dead ends the endpoints were added to fix.
    const page = await request(app.getHttpServer()).get('/simulation');
    expect(page.text).toContain('id="rpStartBtn"');
    expect(page.text).toContain('id="rpRollbackBtn"');
    expect(page.text).toContain('id="visibility"');

    const script = await request(app.getHttpServer()).get('/simulation/app.js');
    expect(script.text).toContain('/restore-points');
  });

  it('serves the control panel without a token so it can render a login form', async () => {
    const response = await request(app.getHttpServer()).get('/simulation');
    expect(response.status).toBe(200);
    expect(response.text).toContain('Simulation control');
  });

  it('serves the panel script as a same-origin file, not inline', async () => {
    // helmet sets `script-src 'self'`, so an inline <script> is blocked and the
    // page renders as an inert mock-up — it looks fine until a button does
    // nothing. Both halves of that are asserted here.
    const page = await request(app.getHttpServer()).get('/simulation');
    expect(page.text).toContain('<script src="/simulation/app.js">');
    expect(page.text).not.toMatch(/<script>[^<]/);

    const script = await request(app.getHttpServer()).get('/simulation/app.js');
    expect(script.status).toBe(200);
    expect(script.headers['content-type']).toContain('javascript');
    expect(script.text).toContain('addEventListener');
  });
});
