import { ArrayMinSize, IsArray, IsString } from 'class-validator';

export class SplitBatchDto {
  @IsArray()
  @ArrayMinSize(1)
  @IsString({ each: true })
  stopIds!: string[];
}
