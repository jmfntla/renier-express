import { ApiProperty } from '@nestjs/swagger';
import {
  ArrayMaxSize,
  ArrayNotEmpty,
  IsArray,
  IsString,
} from 'class-validator';

export class SetCoverageZoneDto {
  @ApiProperty({
    example: ['North Metro', 'Caloocan', 'Valenzuela'],
    description:
      'Free-text service areas. Matched against the keyword table in ' +
      'rider-area-matching.ts to bucket the rider for hub assignment, so ' +
      'town names work as well as area names.',
    type: [String],
  })
  @IsArray()
  @ArrayNotEmpty()
  @ArrayMaxSize(20)
  @IsString({ each: true })
  coverageZone!: string[];
}
