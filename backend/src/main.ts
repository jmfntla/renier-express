import type { NextFunction, Request, Response } from 'express';
import { ValidationPipe } from '@nestjs/common';
import { NestFactory } from '@nestjs/core';
import { DocumentBuilder, SwaggerModule } from '@nestjs/swagger';
import helmet from 'helmet';
import { AppModule } from './app.module';
import { HttpExceptionFilter } from './common/filters/http-exception.filter';
import { TransformInterceptor } from './common/interceptors/transform.interceptor';
import { runWithRequestContext } from './common/request-context';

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

async function bootstrap() {
  assertRequiredConfig();
  const app = await NestFactory.create(AppModule);
  app.use(helmet());
  app.enableCors();
  app.use((request: Request, _response: Response, next: NextFunction) => {
    const raw = request.headers['x-test-run-id'];
    const testRunId = Array.isArray(raw) ? raw[0] : raw;
    runWithRequestContext(
      {
        testRunId: testRunId?.trim() || undefined,
      },
      next,
    );
  });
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
