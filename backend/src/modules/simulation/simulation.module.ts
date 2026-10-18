import { Module } from '@nestjs/common';
import { BatchModule } from '../batch/batch.module';
import { BookingModule } from '../booking/booking.module';
import { PickupProofModule } from '../pickup-proof/pickup-proof.module';
import { PodModule } from '../pod/pod.module';
import { StatusModule } from '../status/status.module';
import { RestorePointService } from './restore-point.service';
import { ScenarioRunner } from './scenario.runner';
import {
  SimulationController,
  SimulationUiController,
} from './simulation.controller';

/**
 * Testing harness: a simulated clock, a scenario seeder, restore points and a
 * control panel.
 *
 * Registered by AppModule only when SIMULATION_ENABLED=true, so in every other
 * environment these routes do not exist at all rather than existing and
 * refusing. simulation-disabled.e2e-spec.ts asserts that.
 */
@Module({
  imports: [
    BookingModule,
    BatchModule,
    StatusModule,
    PodModule,
    PickupProofModule,
  ],
  controllers: [SimulationController, SimulationUiController],
  providers: [ScenarioRunner, RestorePointService],
})
export class SimulationModule {}
