import { Global, Module } from '@nestjs/common';
import { ArchiveCipher } from './archive-cipher';

/**
 * Global so the retention sweeper and the archive unlock module share one
 * cipher. Constructing it validates the key settings, so a malformed key
 * aborts boot here.
 */
@Global()
@Module({
  providers: [ArchiveCipher],
  exports: [ArchiveCipher],
})
export class ArchiveCryptoModule {}
