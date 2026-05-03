import { IsString } from 'class-validator';

export class MergeBatchesDto {
  @IsString()
  sourceBatchId!: string;

  @IsString()
  targetBatchId!: string;
}
