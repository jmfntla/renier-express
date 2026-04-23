import { IsDateString } from 'class-validator';

export class GenerateBatchesDto {
  @IsDateString()
  date!: string;
}
