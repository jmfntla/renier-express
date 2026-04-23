import { Global, Module } from '@nestjs/common';
import { AppStore } from './app.store';

@Global()
@Module({
  providers: [AppStore],
  exports: [AppStore],
})
export class StoreModule {}
