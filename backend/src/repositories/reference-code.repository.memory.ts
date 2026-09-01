import { Injectable } from '@nestjs/common';
import { AppStore } from '../store/app.store';
import { ReferenceCodeRepository } from './reference-code.repository';

@Injectable()
export class InMemoryReferenceCodeRepository extends ReferenceCodeRepository {
  constructor(private readonly store: AppStore) {
    super();
  }

  nextSequence(dateKey: string): Promise<number> {
    return Promise.resolve(this.store.nextReferenceSequence(dateKey));
  }
}
