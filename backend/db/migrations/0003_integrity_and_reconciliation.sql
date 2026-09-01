-- Fixes for the implementation audit: RX-01..RX-05, RX-09.
--
-- 1. Rider attribution + commission snapshot on stops (RX-03). Earnings were
--    derived live from `batches.assigned_rider_id` and the *current*
--    commission rate, so reassigning a batch moved historical earnings and
--    changing the rate retroactively revalued every past delivery.
-- 2. COD shortfall capture on proof_of_delivery, plus a remittances ledger so
--    cash collected can be reconciled against cash handed in (RX-02).
-- 3. An atomic per-day counter for booking reference codes, replacing the
--    racy `COUNT(*) + 1` scheme (RX-04).
-- 4. `profiles.token_version` so issued JWTs can be revoked without waiting
--    out their 30-day lifetime (RX-09).

-- ---------------------------------------------------------------- RX-03 ----

ALTER TABLE stops
  ADD COLUMN IF NOT EXISTS completed_by_rider_id UUID REFERENCES rider_profiles(id),
  ADD COLUMN IF NOT EXISTS commission_php NUMERIC(12,2);

COMMENT ON COLUMN stops.completed_by_rider_id IS
  'Rider who actually completed this stop, captured at completion. Never derived from the batch, which can be reassigned afterwards.';
COMMENT ON COLUMN stops.commission_php IS
  'Commission rate in force when this stop was completed. Earnings read this snapshot, never the live setting.';

-- Backfill: the best available attribution for already-completed stops is the
-- batch assignment as it stands now, priced at the current rate. Wrong for any
-- historical rate change, but it freezes the damage instead of letting every
-- future rate change keep rewriting the past.
UPDATE stops s
SET completed_by_rider_id = b.assigned_rider_id
FROM batches b
WHERE s.batch_id = b.id
  AND s.is_completed = true
  AND s.completed_by_rider_id IS NULL
  AND b.assigned_rider_id IS NOT NULL;

UPDATE stops
SET commission_php = COALESCE(
  (SELECT (value #>> '{}')::numeric FROM system_config WHERE key = 'rider_commission_php'),
  50
)
WHERE is_completed = true
  AND type = 'delivery'
  AND commission_php IS NULL;

CREATE INDEX IF NOT EXISTS stops_completed_by_rider_idx
  ON stops(completed_by_rider_id, completed_at DESC);

-- ---------------------------------------------------------------- RX-02 ----

ALTER TABLE proof_of_delivery
  ADD COLUMN IF NOT EXISTS collection_shortfall_reason TEXT;

COMMENT ON COLUMN proof_of_delivery.collection_shortfall_reason IS
  'Required when amount_collected is below the order total. Turns an unexplained short payment into a recorded, reviewable exception.';

CREATE TABLE IF NOT EXISTS remittances (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  test_run_id TEXT,
  rider_id UUID NOT NULL REFERENCES rider_profiles(id),
  amount_php NUMERIC(12,2) NOT NULL CHECK (amount_php > 0),
  remitted_on DATE NOT NULL,
  recorded_by UUID NOT NULL REFERENCES profiles(id),
  note TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS remittances_rider_idx ON remittances(rider_id, remitted_on DESC);
CREATE INDEX IF NOT EXISTS remittances_test_run_id_idx ON remittances(test_run_id);

-- ---------------------------------------------------------------- RX-04 ----

-- One row per Philippine date. Incremented with a single atomic UPSERT, so
-- concurrent bookings can never compute the same sequence number.
CREATE TABLE IF NOT EXISTS reference_code_counters (
  date_key TEXT PRIMARY KEY,
  next_value INT NOT NULL
);

-- Seed from existing data so codes continue where they left off rather than
-- colliding with already-issued ones.
INSERT INTO reference_code_counters (date_key, next_value)
SELECT
  to_char(created_at AT TIME ZONE 'Asia/Manila', 'YYYYMMDD'),
  COUNT(*)
FROM orders
GROUP BY 1
ON CONFLICT (date_key) DO NOTHING;

-- ---------------------------------------------------------------- RX-09 ----

ALTER TABLE profiles
  ADD COLUMN IF NOT EXISTS token_version INT NOT NULL DEFAULT 0;

COMMENT ON COLUMN profiles.token_version IS
  'Bumped on logout-all, password change, and suspension. Tokens carrying an older value are rejected, giving revocation without a session table.';
