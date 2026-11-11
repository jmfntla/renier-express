import { Module } from '@nestjs/common';
import { ArchiveController } from './archive.controller';
import { ArchiveService } from './archive.service';

// The cipher (ArchiveCryptoModule) and the repositories (RepositoriesModule)
// are global, so this module only wires the unlock endpoints.
@Module({
  controllers: [ArchiveController],
  providers: [ArchiveService],
})
export class ArchiveModule {}
