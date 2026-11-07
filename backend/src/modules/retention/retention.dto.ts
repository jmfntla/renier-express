import { IsBoolean, IsInt, ValidateIf, Max, Min } from 'class-validator';

export const RETENTION_BOUNDS = {
  retention_orders_anonymize_after_days: { default: 1825, min: 365, max: 3650 },
  retention_evidence_delete_after_days: { default: 365, min: 30, max: 3650 },
  retention_notifications_delete_after_days: { default: 90, min: 7, max: 3650 },
  retention_auth_codes_delete_after_hours: { default: 24, min: 1, max: 720 },
  retention_device_tokens_delete_after_days: { default: 90, min: 7, max: 3650 },
} as const;

export const RETENTION_SETTINGS = Object.fromEntries(
  Object.entries(RETENTION_BOUNDS).map(([key, value]) => [key, value.default]),
) as Record<keyof typeof RETENTION_BOUNDS, number>;

export class UpdateRetentionDto {
  @ValidateIf((_, value) => value !== undefined)
  @IsBoolean()
  enabled?: boolean;

  @ValidateIf((_, value) => value !== undefined)
  @IsInt()
  @Min(RETENTION_BOUNDS.retention_orders_anonymize_after_days.min)
  @Max(RETENTION_BOUNDS.retention_orders_anonymize_after_days.max)
  retention_orders_anonymize_after_days?: number;

  @ValidateIf((_, value) => value !== undefined)
  @IsInt()
  @Min(RETENTION_BOUNDS.retention_evidence_delete_after_days.min)
  @Max(RETENTION_BOUNDS.retention_evidence_delete_after_days.max)
  retention_evidence_delete_after_days?: number;

  @ValidateIf((_, value) => value !== undefined)
  @IsInt()
  @Min(RETENTION_BOUNDS.retention_notifications_delete_after_days.min)
  @Max(RETENTION_BOUNDS.retention_notifications_delete_after_days.max)
  retention_notifications_delete_after_days?: number;

  @ValidateIf((_, value) => value !== undefined)
  @IsInt()
  @Min(RETENTION_BOUNDS.retention_auth_codes_delete_after_hours.min)
  @Max(RETENTION_BOUNDS.retention_auth_codes_delete_after_hours.max)
  retention_auth_codes_delete_after_hours?: number;

  @ValidateIf((_, value) => value !== undefined)
  @IsInt()
  @Min(RETENTION_BOUNDS.retention_device_tokens_delete_after_days.min)
  @Max(RETENTION_BOUNDS.retention_device_tokens_delete_after_days.max)
  retention_device_tokens_delete_after_days?: number;
}
