import { Injectable } from '@nestjs/common';
import { withRequestTestRunId } from '../common/request-context';
import { AppStore } from '../store/app.store';
import { Remittance } from '../store/types';
import {
  CreateRemittanceInput,
  RemittanceRepository,
} from './remittance.repository';

@Injectable()
export class InMemoryRemittanceRepository extends RemittanceRepository {
  constructor(private readonly store: AppStore) {
    super();
  }

  create(input: CreateRemittanceInput): Promise<Remittance> {
    return Promise.resolve(
      this.store.createRemittance(withRequestTestRunId(input)),
    );
  }

  listForRider(riderId: string): Promise<Remittance[]> {
    return Promise.resolve(this.store.listRemittancesForRider(riderId));
  }

  totalsByRider(): Promise<Record<string, number>> {
    const totals: Record<string, number> = {};
    for (const item of this.store.listRemittances()) {
      totals[item.riderId] = (totals[item.riderId] ?? 0) + item.amountPhp;
    }
    return Promise.resolve(totals);
  }
}
