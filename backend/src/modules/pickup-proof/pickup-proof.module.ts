import { Module } from '@nestjs/common';
import { StatusModule } from '../status/status.module';
import { PickupProofController } from './pickup-proof.controller';
import { PickupProofService } from './pickup-proof.service';

@Module({
  imports: [StatusModule],
  controllers: [PickupProofController],
  providers: [PickupProofService],
})
export class PickupProofModule {}
