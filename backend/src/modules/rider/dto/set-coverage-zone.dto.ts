import { ApiProperty } from '@nestjs/swagger';
import {
  ArrayMaxSize,
  ArrayNotEmpty,
  IsArray,
  IsString,
} from 'class-validator';

export class SetCoverageZoneDto {
  @ApiProperty({
    example: ['North Metro', 'Central Metro'],
    description:
      'Bookable area names from GET /settings. A town inside an area, such ' +
      'as Caloocan, is stored as that area; anything else is refused.',
    type: [String],
  })
  @IsArray()
  @ArrayNotEmpty()
  @ArrayMaxSize(20)
  @IsString({ each: true })
  coverageZone!: string[];
}
