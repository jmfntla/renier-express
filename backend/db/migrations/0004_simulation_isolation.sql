-- Seeded-data isolation for the simulation harness.
--
-- `test_run_id` already existed on every operational table, but nothing
-- enforced it: the repositories set it on insert and filter on it by
-- convention, so one hand-written query that forgets the predicate mixes
-- seeded rows into real ones with no error and no trace. This makes the
-- database enforce what was previously a habit.
--
-- Two parts:
--   1. `profiles.test_run_id` gains an index (it was the one tagged table
--      without one, and teardown deletes from it by tag).
--   2. Row Level Security with a session-scoped predicate. When
--      `renier.test_run_id` is set on the connection, only rows carrying that
--      tag are visible; when it is unset — every normal request — the policy
--      is a no-op and all rows are visible exactly as before.
--
-- The policy is permissive-by-default on purpose. A restrictive default would
-- make an unset session variable hide the entire production dataset, which
-- turns a missing GUC into an outage. The goal here is scoping seeded reads
-- and making a scoped delete provable, not multi-tenant security.

-- ------------------------------------------------------------------ index --

CREATE INDEX IF NOT EXISTS profiles_test_run_id_lookup_idx
  ON profiles(test_run_id)
  WHERE test_run_id IS NOT NULL;

-- --------------------------------------------------------------- function --

-- Current run tag for this connection, or NULL when unset.
-- `true` as the second argument makes a missing setting return NULL instead of
-- raising, so a connection that never sets it behaves normally.
CREATE OR REPLACE FUNCTION renier_current_test_run_id()
RETURNS TEXT
LANGUAGE sql
STABLE
AS $$
  SELECT NULLIF(current_setting('renier.test_run_id', true), '')
$$;

COMMENT ON FUNCTION renier_current_test_run_id() IS
  'Run tag scoping the current connection. NULL for ordinary traffic, which makes every RLS policy below a no-op.';

-- ------------------------------------------------------------------- RLS ---

DO $$
DECLARE
  target TEXT;
  tagged_tables TEXT[] := ARRAY[
    'orders', 'stops', 'batches', 'order_status_history',
    'proof_of_delivery', 'proof_of_pickup', 'ratings', 'notifications',
    'device_tokens', 'rider_locations', 'ai_training_data', 'remittances',
    'profiles'
  ];
BEGIN
  FOREACH target IN ARRAY tagged_tables LOOP
    IF to_regclass(target) IS NULL THEN
      CONTINUE;
    END IF;

    EXECUTE format('ALTER TABLE %I ENABLE ROW LEVEL SECURITY', target);

    -- Table owners bypass RLS unless FORCE is set, and the application
    -- connects as the owner on most managed Postgres providers.
    EXECUTE format('ALTER TABLE %I FORCE ROW LEVEL SECURITY', target);

    EXECUTE format('DROP POLICY IF EXISTS %I ON %I',
                   target || '_test_run_scope', target);

    -- Visible when no run tag is set (ordinary traffic), or when the row's
    -- tag matches the connection's tag. A tagged connection therefore cannot
    -- read, update or delete rows belonging to another run — or to nobody.
    EXECUTE format($p$
      CREATE POLICY %I ON %I
        USING (
          renier_current_test_run_id() IS NULL
          OR test_run_id IS NOT DISTINCT FROM renier_current_test_run_id()
        )
        WITH CHECK (
          renier_current_test_run_id() IS NULL
          OR test_run_id IS NOT DISTINCT FROM renier_current_test_run_id()
        )
    $p$, target || '_test_run_scope', target);
  END LOOP;
END
$$;
