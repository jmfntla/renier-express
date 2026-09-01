import { Injectable } from '@nestjs/common';
import { UnitOfWork } from './unit-of-work';

/**
 * Memory mode mutates plain arrays inside a single Node process, so there is
 * nothing to begin or roll back and no concurrent writer to lock out. Running
 * the callback directly keeps the transactional call sites identical across
 * modes.
 */
@Injectable()
export class InMemoryUnitOfWork extends UnitOfWork {
  run<T>(fn: () => Promise<T>): Promise<T> {
    return fn();
  }

  lock(): Promise<void> {
    return Promise.resolve();
  }
}
