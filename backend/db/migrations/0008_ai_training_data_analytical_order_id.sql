-- Let ai_training_data hold analytical rows: order_id as a free-text label
-- rather than a UUID foreign key into orders.
--
-- The baseline originally declared `order_id UUID NOT NULL REFERENCES
-- orders(id)`, on the assumption that every training row was written by a
-- proof-of-delivery for a real order. The bundled historical dataset broke
-- that assumption: its 6,806 deliveries and 365-day calendar are analytical
-- records with no order behind them, so they carry synthetic labels
-- (`seed-<n>`, `seed-calendar-<date>`) and the imported rows the admin API
-- accepts carry `imported-<n>`.
--
-- The baseline was later edited in place to say `order_id TEXT`, which fixed
-- new databases and nothing else: the runner is forward-only and keyed on the
-- filename, so every database provisioned before that edit had already
-- recorded 0001_baseline.sql as applied and kept the UUID column. Those
-- deployments reject the dataset on insert -- AiTrainingSeederService catches
-- the error and warns about exactly this migration, which until now did not
-- exist. This is it.
--
-- Idempotent and safe to run against a database that already has the TEXT
-- column: every step is conditional, so it is a no-op there.

-- The FK first; the column type cannot change underneath it.
ALTER TABLE ai_training_data
  DROP CONSTRAINT IF EXISTS ai_training_data_order_id_fkey;

DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM information_schema.columns
     WHERE table_name = 'ai_training_data'
       AND column_name = 'order_id'
       AND data_type <> 'text'
  ) THEN
    ALTER TABLE ai_training_data
      ALTER COLUMN order_id TYPE TEXT USING order_id::text;
  END IF;
END
$$;

-- Calendar-only rows for closure days have no delivery behind them at all.
ALTER TABLE ai_training_data
  ALTER COLUMN order_id DROP NOT NULL;
