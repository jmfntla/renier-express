/**
 * Persistence for the `system_config` key/value store (business settings +
 * AI model state: enabled flags, metrics, the persisted forecast, tuning
 * knobs). In memory mode this is a no-op — AppStore's in-memory map is the
 * source of truth. In postgres mode it hydrates AppStore on boot and
 * write-through persists every change so trained-model state survives restarts.
 */
export abstract class SystemConfigRepository {
  abstract getAll(): Promise<Record<string, unknown>>;
  abstract getMany(keys: string[]): Promise<Record<string, unknown>>;
  abstract set(key: string, value: unknown): Promise<void>;
}
