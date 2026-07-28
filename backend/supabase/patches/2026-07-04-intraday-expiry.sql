-- Intra-day insertion expiry.
-- Same-day pickup requests give the rider 10 minutes to respond; the deadline
-- is stored on the order so a background sweep can auto-decline timed-out
-- requests and queue them for next-day batching.
BEGIN;

ALTER TABLE orders ADD COLUMN IF NOT EXISTS intraday_expires_at timestamptz;

COMMIT;
