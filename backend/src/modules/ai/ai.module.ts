import { Module } from '@nestjs/common';
import { AiController } from './ai.controller';
import { AiService } from './ai.service';
import { AiBootstrapService } from './ai-bootstrap.service';
import { AiTrainingSeederService } from './ai-training-seeder.service';
import { ModelStorageService } from './model-storage.service';

@Module({
  controllers: [AiController],
  providers: [
    AiService,
    AiTrainingSeederService,
    ModelStorageService,
    AiBootstrapService,
  ],
  exports: [AiService],
})
export class AiModule {}
