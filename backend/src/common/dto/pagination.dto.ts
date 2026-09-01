import { ApiPropertyOptional } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import { IsInt, IsOptional, IsString, Max, Min } from 'class-validator';

/**
 * Standard paging for list endpoints.
 *
 * Every list except notifications used to return the complete table, and the
 * admin screen faked paging by slicing an already-downloaded array. `limit` is
 * capped so a client cannot ask for everything by accident.
 */
export class PaginationQueryDto {
  @ApiPropertyOptional({ example: 20, minimum: 1, maximum: 200, default: 50 })
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(1)
  @Max(200)
  limit?: number;

  @ApiPropertyOptional({ example: 0, minimum: 0, default: 0 })
  @IsOptional()
  @Type(() => Number)
  @IsInt()
  @Min(0)
  offset?: number;

  @ApiPropertyOptional({
    example: 'RE-20260901',
    description:
      'Free-text match on reference code, recipient, or address. Applied in the database, not on the client.',
  })
  @IsOptional()
  @IsString()
  search?: string;
}

export interface Page<T> {
  items: T[];
  total: number;
  limit: number;
  offset: number;
  hasMore: boolean;
}

export const DEFAULT_PAGE_LIMIT = 50;

export function buildPage<T>(
  items: T[],
  total: number,
  query: PaginationQueryDto,
): Page<T> {
  const limit = query.limit ?? DEFAULT_PAGE_LIMIT;
  const offset = query.offset ?? 0;
  return {
    items,
    total,
    limit,
    offset,
    hasMore: offset + items.length < total,
  };
}
