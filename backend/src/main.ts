import type { Request, Response } from 'express';
import { execFileSync } from 'child_process';
import { ValidationPipe } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { NestFactory } from '@nestjs/core';
import { DocumentBuilder, SwaggerModule } from '@nestjs/swagger';
import helmet from 'helmet';
import { AppModule } from './app.module';
import { ClockService } from './common/clock/clock.service';
import { HttpExceptionFilter } from './common/filters/http-exception.filter';
import { TransformInterceptor } from './common/interceptors/transform.interceptor';
import {
  SIMULATED_CLOCK_HEADER,
  simulationRequestMiddleware,
} from './common/simulation-request.middleware';
import { resolvePersistenceMode } from './common/utils/persistence-mode';

function assertRequiredConfig() {
  const mode = (process.env.PERSISTENCE_MODE ?? '').trim().toLowerCase();
  if (mode === 'postgres') {
    const missing = ['DATABASE_URL', 'JWT_SECRET'].filter(
      (key) => !process.env[key],
    );
    if (missing.length > 0) {
      throw new Error(
        `PERSISTENCE_MODE=postgres requires these env vars: ${missing.join(', ')}`,
      );
    }
  }
}

/**
 * In postgres mode, apply DB migrations before the app starts (the app runs
 * inside Railway where the internal DATABASE_URL is reachable, so no manual
 * step is needed). Idempotent. Disable with MIGRATE_ON_BOOT=false. Optionally
 * seed staging accounts with SEED_ON_BOOT=true (off by default — not for prod).
 * A failure here aborts boot on purpose: a broken migration must not serve.
 */
function runStartupDbTasks() {
  const mode = (process.env.PERSISTENCE_MODE ?? '').trim().toLowerCase();
  if (mode !== 'postgres') {
    return;
  }
  if (process.env.MIGRATE_ON_BOOT !== 'false') {
    console.log('[boot] applying database migrations...');
    execFileSync('node', ['scripts/migrate.js'], { stdio: 'inherit' });
  }
  if (process.env.SEED_ON_BOOT === 'true') {
    console.log('[boot] seeding database...');
    execFileSync('node', ['scripts/seed-postgres.js'], { stdio: 'inherit' });
  }
}

async function bootstrap() {
  assertRequiredConfig();
  runStartupDbTasks();
  const app = await NestFactory.create(AppModule);
  const configService = app.get(ConfigService);

  // Refuse to boot in production with the in-memory (demo) store: it keeps
  // plaintext passwords and ephemeral, non-shared state.
  if (
    process.env.NODE_ENV === 'production' &&
    resolvePersistenceMode(configService) === 'memory'
  ) {
    throw new Error(
      'Refusing to start in production with the in-memory store. Set ' +
        'PERSISTENCE_MODE=postgres and provide DATABASE_URL and JWT_SECRET.',
    );
  }

  app.use(helmet());

  // Restrict CORS to an explicit allowlist when configured. The mobile client
  // is not a browser (CORS does not apply to it), so this primarily protects
  // browser callers such as the admin web app. Falls back to reflecting the
  // origin only when no allowlist is set.
  const corsOrigins = (configService.get<string>('CORS_ALLOWED_ORIGINS') ?? '')
    .split(',')
    .map((origin) => origin.trim())
    .filter(Boolean);
  app.enableCors({
    origin: corsOrigins.length > 0 ? corsOrigins : true,
    credentials: false,
    // A browser client cannot read a response header it has not been told
    // about, so the clock header below would be invisible to one without this.
    exposedHeaders: [SIMULATED_CLOCK_HEADER],
  });

  // See simulation-request.middleware.ts: announces the simulated clock on
  // every response so a client can follow it, and gates the run-tag read
  // scoping behind the same flag that gates the rest of the harness.
  app.use(
    simulationRequestMiddleware(
      app.get(ClockService),
      process.env.SIMULATION_ENABLED === 'true',
    ),
  );
  app.useGlobalPipes(
    new ValidationPipe({
      whitelist: true,
      transform: true,
      forbidNonWhitelisted: true,
    }),
  );
  app.useGlobalFilters(new HttpExceptionFilter());
  app.useGlobalInterceptors(new TransformInterceptor());

  const config = new DocumentBuilder()
    .setTitle('Renier Express API')
    .setDescription('Kickoff sprint API contracts for Renier Express')
    .setVersion('1.0.0')
    .addBearerAuth()
    .addSecurityRequirements('bearer')
    .build();
  SwaggerModule.setup('docs', app, SwaggerModule.createDocument(app, config));
  await app.listen(process.env.PORT ?? 3000);
}
bootstrap();
