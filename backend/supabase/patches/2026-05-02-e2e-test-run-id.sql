ALTER TABLE profiles
  ADD COLUMN IF NOT EXISTS test_run_id TEXT;

ALTER TABLE orders
  ADD COLUMN IF NOT EXISTS test_run_id TEXT;

ALTER TABLE order_status_history
  ADD COLUMN IF NOT EXISTS test_run_id TEXT;

ALTER TABLE batches
  ADD COLUMN IF NOT EXISTS test_run_id TEXT;

ALTER TABLE stops
  ADD COLUMN IF NOT EXISTS test_run_id TEXT;

ALTER TABLE proof_of_delivery
  ADD COLUMN IF NOT EXISTS test_run_id TEXT;

ALTER TABLE rider_locations
  ADD COLUMN IF NOT EXISTS test_run_id TEXT;

ALTER TABLE notifications
  ADD COLUMN IF NOT EXISTS test_run_id TEXT;

ALTER TABLE device_tokens
  ADD COLUMN IF NOT EXISTS test_run_id TEXT;

ALTER TABLE ai_training_data
  ADD COLUMN IF NOT EXISTS test_run_id TEXT;

CREATE INDEX IF NOT EXISTS profiles_test_run_id_idx
  ON profiles(test_run_id);

CREATE INDEX IF NOT EXISTS orders_test_run_id_idx
  ON orders(test_run_id);

CREATE INDEX IF NOT EXISTS order_status_history_test_run_id_idx
  ON order_status_history(test_run_id);

CREATE INDEX IF NOT EXISTS batches_test_run_id_idx
  ON batches(test_run_id);

CREATE INDEX IF NOT EXISTS stops_test_run_id_idx
  ON stops(test_run_id);

CREATE INDEX IF NOT EXISTS proof_of_delivery_test_run_id_idx
  ON proof_of_delivery(test_run_id);

CREATE INDEX IF NOT EXISTS rider_locations_test_run_id_idx
  ON rider_locations(test_run_id);

CREATE INDEX IF NOT EXISTS notifications_test_run_id_idx
  ON notifications(test_run_id);

CREATE INDEX IF NOT EXISTS device_tokens_test_run_id_idx
  ON device_tokens(test_run_id);

CREATE INDEX IF NOT EXISTS ai_training_data_test_run_id_idx
  ON ai_training_data(test_run_id);
