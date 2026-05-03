import { IsInt, IsOptional, IsString } from 'class-validator';

export class MoveStopDto {
  @IsOptional()
  @IsString()
  targetBatchId?: string | null;

  @IsOptional()
  @IsInt()
  routeSequenceIndex?: number;
}
