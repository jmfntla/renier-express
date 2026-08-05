import { Module } from '@nestjs/common';
import { AiController } from './ai.controller';
import { AiService } from './ai.service';
import { AiTrainingSeederService } from './ai-training-seeder.service';

@Module({
  controllers: [AiController],
  providers: [AiService, AiTrainingSeederService],
  exports: [AiService],
})
export class AiModule {}
