import { Global, Module } from '@nestjs/common';
import { PgService } from './pg.service';

/**
 * Provides the shared Postgres pool. Global so repositories can inject
 * `PgService` without importing this module everywhere. Inert unless a
 * Postgres repository actually issues a query (memory/supabase modes never do).
 */
@Global()
@Module({
  providers: [PgService],
  exports: [PgService],
})
export class PostgresModule {}
