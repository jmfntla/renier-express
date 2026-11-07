-- Retention anonymizes finished bookings while preserving their financial audit.
-- Absence of retention_enabled means off; enabling is an explicit admin action.

ALTER TABLE orders ADD COLUMN IF NOT EXISTS anonymized_at TIMESTAMPTZ;
CREATE INDEX IF NOT EXISTS orders_retention_created_at_idx
  ON orders (created_at) WHERE anonymized_at IS NULL;
COMMENT ON COLUMN orders.anonymized_at IS
  'Real time at which retention removed booking personal details; NULL until anonymized.';

-- Existing notification/profile indexes do not support age-only sweeps.
CREATE INDEX IF NOT EXISTS notifications_created_at_idx ON notifications (created_at);
CREATE INDEX IF NOT EXISTS device_tokens_updated_at_idx ON device_tokens (updated_at);
CREATE INDEX IF NOT EXISTS auth_codes_expires_at_idx ON auth_codes (expires_at);
CREATE INDEX IF NOT EXISTS proof_of_delivery_created_at_idx ON proof_of_delivery (created_at);
CREATE INDEX IF NOT EXISTS proof_of_pickup_created_at_idx ON proof_of_pickup (created_at);
