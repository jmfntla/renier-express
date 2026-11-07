import { Injectable } from '@nestjs/common';
import { SystemConfigRepository } from './system-config.repository';

/**
 * Memory mode keeps all config in AppStore's in-memory map, so there is nothing
 * external to hydrate from or persist to.
 */
@Injectable()
export class InMemorySystemConfigRepository extends SystemConfigRepository {
  getAll(): Promise<Record<string, unknown>> {
    return Promise.resolve({});
  }

  getMany(_keys: string[]): Promise<Record<string, unknown>> {
    return Promise.resolve({});
  }

  set(): Promise<void> {
    return Promise.resolve();
  }
}
