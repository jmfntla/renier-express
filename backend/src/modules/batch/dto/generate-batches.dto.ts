import { ApiProperty, ApiPropertyOptional } from '@nestjs/swagger';
import { IsArray, IsDateString, IsInt, IsOptional, Min } from 'class-validator';

export class GenerateBatchesDto {
  @ApiProperty({ example: '2026-05-05' })
  @IsDateString()
  date!: string;

  /** Hard cap on how many stops a single batch may contain. Overrides the system-level max_stops_per_batch config for this generation run. */
  @ApiPropertyOptional({ example: 20 })
  @IsOptional()
  @IsInt()
  @Min(1)
  maxStopsPerBatch?: number;

  /** Batches with fewer stops than this threshold are merged into their nearest neighbour. Must be less than maxStopsPerBatch when both are provided. */
  @ApiPropertyOptional({ example: 8 })
  @IsOptional()
  @IsInt()
  @Min(1)
  minStopsPerBatch?: number;

  /** Per-stop centroid exclusions recorded when the admin manually removed stops from a batch. Prevents those stops from rejoining a geographically identical cluster on re-generation. */
  @ApiPropertyOptional({ example: [{ stopId: 'abc', lat: 14.55, lng: 121.0 }] })
  @IsOptional()
  @IsArray()
  excludedAssignments?: Array<{ stopId: string; lat: number; lng: number }>;

  /** Explicit list of rider IDs the admin confirmed as available today. When provided, overrides the system-level isAvailable flag so batches are only auto-assigned to these riders. */
  @ApiPropertyOptional({ example: ['rider-id-1', 'rider-id-2'] })
  @IsOptional()
  @IsArray()
  availableRiderIds?: string[];
}
