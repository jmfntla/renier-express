import { Global, Module } from '@nestjs/common';
import { ClockService } from './clock.service';

/**
 * Global so services can inject the clock without every module re-importing
 * it. Mirrors how RepositoriesModule and StoreModule are wired.
 */
@Global()
@Module({
  providers: [ClockService],
  exports: [ClockService],
})
export class ClockModule {}
