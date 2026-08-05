-- AI training data: allow analytical / bulk-seeded rows.
-- The historical dataset used to train Prophet/XGBoost is analytical: its rows
-- are not tied to real orders (IDs like "ORD-000216"). This relaxes order_id
-- from a UUID foreign key into orders() to a free-text, nullable label so the
-- startup seeder can bulk-load the dataset. Real POD-written rows still store
-- their order UUID as text; nothing else references this column relationally.
BEGIN;

ALTER TABLE ai_training_data
  DROP CONSTRAINT IF EXISTS ai_training_data_order_id_fkey;

ALTER TABLE ai_training_data
  ALTER COLUMN order_id TYPE TEXT USING order_id::text;

ALTER TABLE ai_training_data
  ALTER COLUMN order_id DROP NOT NULL;

COMMIT;
