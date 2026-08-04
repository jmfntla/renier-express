-- Cache the XGBoost delivery ETA on the order.
-- Computed once when the order goes out_for_delivery (see StatusService), so
-- member/rider screens read a stored value instead of triggering a Python
-- prediction per view.
BEGIN;

ALTER TABLE orders
  ADD COLUMN IF NOT EXISTS estimated_delivery_minutes DOUBLE PRECISION;
ALTER TABLE orders ADD COLUMN IF NOT EXISTS eta_source TEXT;
ALTER TABLE orders ADD COLUMN IF NOT EXISTS eta_computed_at TIMESTAMPTZ;

COMMIT;
