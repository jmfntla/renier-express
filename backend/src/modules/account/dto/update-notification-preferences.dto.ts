import { ApiPropertyOptional } from '@nestjs/swagger';
import { Type } from 'class-transformer';
import { IsBoolean, IsOptional, ValidateNested } from 'class-validator';

export class ChannelPrefsDto {
  @ApiPropertyOptional({ example: true })
  @IsOptional()
  @IsBoolean()
  inApp?: boolean;

  @ApiPropertyOptional({ example: true })
  @IsOptional()
  @IsBoolean()
  push?: boolean;
}

export class UpdateNotificationPreferencesDto {
  @ApiPropertyOptional({ type: ChannelPrefsDto })
  @IsOptional()
  @ValidateNested()
  @Type(() => ChannelPrefsDto)
  booking?: ChannelPrefsDto;

  @ApiPropertyOptional({ type: ChannelPrefsDto })
  @IsOptional()
  @ValidateNested()
  @Type(() => ChannelPrefsDto)
  delivery?: ChannelPrefsDto;

  @ApiPropertyOptional({ type: ChannelPrefsDto })
  @IsOptional()
  @ValidateNested()
  @Type(() => ChannelPrefsDto)
  account?: ChannelPrefsDto;

  @ApiPropertyOptional({ type: ChannelPrefsDto })
  @IsOptional()
  @ValidateNested()
  @Type(() => ChannelPrefsDto)
  marketing?: ChannelPrefsDto;
}
