-- Cache the delivery ETA on the order, computed once when it goes out for
-- delivery.
--
-- The estimate was already being computed at dispatch and written through
-- `AiService.computeAndStoreEta`, but the columns it wrote to only ever
-- existed on the in-memory store used by unit tests. Against Postgres the
-- write went nowhere, so `GET /ai/eta/:orderId` had nothing to read and fell
-- back to spawning a Python interpreter and loading the XGBoost artifact on
-- every request -- roughly three seconds per view of a tracking page a
-- recipient refreshes while waiting.
--
-- `estimated_delivery_minutes` is minutes-to-arrival *as of*
-- `eta_computed_at`, not an absolute time. The pair is what a reader needs:
-- the stored minutes alone would show the same number all trip, so the read
-- path reconstitutes the arrival instant and subtracts the current time. They
-- are stored this way round because minutes are what the model predicts and
-- what the training rows hold, so the column matches its source.
--
-- All three are nullable: orders that predate this migration have no estimate
-- and must read as "not computed yet" rather than as some backfilled guess.
-- The read path recomputes and caches on a miss, so they fill in on first use.

ALTER TABLE orders
  ADD COLUMN IF NOT EXISTS estimated_delivery_minutes INTEGER,
  ADD COLUMN IF NOT EXISTS eta_source TEXT,
  ADD COLUMN IF NOT EXISTS eta_computed_at TIMESTAMPTZ;

-- A duration, so zero and negatives are not "unknown", they are wrong. The
-- upper bound is a generous same-day delivery leg: anything past twelve hours
-- is a broken prediction rather than a journey, and storing it would put an
-- unrenderable countdown on a tracking page.
ALTER TABLE orders
  DROP CONSTRAINT IF EXISTS orders_estimated_delivery_minutes_sane;
ALTER TABLE orders
  ADD CONSTRAINT orders_estimated_delivery_minutes_sane CHECK (
    estimated_delivery_minutes IS NULL
    OR (estimated_delivery_minutes > 0 AND estimated_delivery_minutes <= 720)
  );

-- Only the two producers the service knows how to label. A value outside this
-- set would make `source` unreadable to the tracking page and would quietly
-- break the provenance check that distinguishes a model answer from the flat
-- fallback.
ALTER TABLE orders
  DROP CONSTRAINT IF EXISTS orders_eta_source_known;
ALTER TABLE orders
  ADD CONSTRAINT orders_eta_source_known CHECK (
    eta_source IS NULL OR eta_source IN ('xgboost', 'rule_based')
  );

COMMENT ON COLUMN orders.estimated_delivery_minutes IS
  'Predicted minutes from eta_computed_at to arrival. NOT minutes from now -- a reader must rebase it on eta_computed_at to get a live countdown.';
COMMENT ON COLUMN orders.eta_source IS
  'What produced the estimate: xgboost (the trained model) or rule_based (the flat default window). NULL means no estimate is cached.';
COMMENT ON COLUMN orders.eta_computed_at IS
  'When the cached estimate was computed, normally the out_for_delivery transition. The anchor estimated_delivery_minutes is measured from.';
