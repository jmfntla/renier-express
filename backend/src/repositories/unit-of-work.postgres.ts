import { Injectable } from '@nestjs/common';
import { PgService } from '../postgres/pg.service';
import { UnitOfWork } from './unit-of-work';

@Injectable()
export class PostgresUnitOfWork extends UnitOfWork {
  constructor(private readonly pg: PgService) {
    super();
  }

  run<T>(fn: () => Promise<T>): Promise<T> {
    return this.pg.withTransaction(fn);
  }

  lock(key: string): Promise<void> {
    return this.pg.lockKey(key);
  }
}
