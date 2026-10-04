-- Simulation restore points: an undo log for everything the database does
-- while a simulation window is open.
--
-- Tag teardown (0004 + src/modules/simulation/teardown.ts) answers one
-- question: "delete the rows the seeder wrote." It cannot answer the other
-- one: "put the database back the way it was." A tester who confirms a real
-- batch, suspends a real member or captures proof against a pre-existing order
-- has changed rows that carry no tag and never will, and no scoped delete can
-- recover their previous contents because nothing recorded them.
--
-- So record them. While a restore point is open, an AFTER ... FOR EACH ROW
-- trigger on every operational table writes the before-image of each changed
-- row into `simulation_journal`. Rolling back walks that journal backwards and
-- applies the inverse of each entry. Releasing it throws the journal away and
-- keeps the changes.
--
-- Three properties this buys that a snapshot-and-restore does not:
--
--   * It captures writes the harness does not make. A rider's handset, the
--     admin app, Swagger and a psql session all go through the same triggers.
--   * It touches only rows that actually changed, so it does not revert work
--     someone else did before the window opened.
--   * It needs no external tooling in the image (no pg_dump/pg_restore) and no
--     downtime.
--
-- The triggers are attached when a restore point opens and dropped when it
-- closes, so an environment with no open restore point carries no overhead at
-- all. That is deliberate: this is staging machinery and it should cost
-- nothing when it is not in use.

-- ------------------------------------------------------------ bookkeeping --

CREATE TABLE IF NOT EXISTS simulation_restore_points (
  id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  label           TEXT NOT NULL,
  status          TEXT NOT NULL DEFAULT 'open'
                    CHECK (status IN ('open', 'rolled_back', 'released')),
  opened_by       TEXT,
  opened_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
  closed_by       TEXT,
  closed_at       TIMESTAMPTZ,
  -- The clock offset at the moment the window opened, so the panel can report
  -- what time the restored world believes it is.
  clock_offset_ms BIGINT NOT NULL DEFAULT 0,
  reverted_rows   BIGINT,
  note            TEXT
);

-- At most one window open at a time. Two overlapping journals would each hold
-- a partial before-image of the same row and neither could be applied alone.
CREATE UNIQUE INDEX IF NOT EXISTS simulation_restore_points_single_open_idx
  ON simulation_restore_points (status)
  WHERE status = 'open';

CREATE TABLE IF NOT EXISTS simulation_journal (
  seq              BIGSERIAL PRIMARY KEY,
  restore_point_id UUID NOT NULL
                     REFERENCES simulation_restore_points(id) ON DELETE CASCADE,
  table_name       TEXT NOT NULL,
  op               CHAR(1) NOT NULL CHECK (op IN ('I', 'U', 'D')),
  -- The primary key of the row as it stands *after* the statement, so the undo
  -- can find it again. For a delete that is the key of the row that is gone.
  pk               JSONB NOT NULL,
  -- NULL for an insert: the inverse of an insert is a delete, which needs no
  -- before-image. Storing one would double the journal for the common case.
  before_row       JSONB,
  at               TIMESTAMPTZ NOT NULL DEFAULT clock_timestamp()
);

CREATE INDEX IF NOT EXISTS simulation_journal_point_seq_idx
  ON simulation_journal (restore_point_id, seq DESC);

COMMENT ON TABLE simulation_journal IS
  'Before-images of rows changed while a simulation restore point is open. Append-only; drained by renier_sim_rollback_restore_point().';

-- --------------------------------------------------------------- catalogue --

-- Tables whose rows a rollback is expected to restore.
--
-- Everything operational is here. `schema_migrations` is deliberately absent:
-- reverting the bookkeeping row for a migration without reverting its DDL
-- would make the runner re-apply a migration that has already run. The
-- simulation tables themselves are absent for the obvious reason.
CREATE OR REPLACE FUNCTION renier_sim_tracked_tables()
RETURNS TEXT[]
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT ARRAY[
    'profiles', 'addresses', 'rider_profiles', 'invite_links', 'auth_codes',
    'orders', 'stops', 'batches', 'order_status_history',
    'proof_of_delivery', 'proof_of_pickup', 'ratings', 'remittances',
    'notifications', 'notification_preferences', 'device_tokens',
    'rider_locations', 'ai_training_data',
    'system_config', 'reference_code_counters'
  ]::TEXT[]
$$;

CREATE OR REPLACE FUNCTION renier_sim_open_point_id()
RETURNS UUID
LANGUAGE sql
STABLE
AS $$
  SELECT id FROM simulation_restore_points WHERE status = 'open' LIMIT 1
$$;

COMMENT ON FUNCTION renier_sim_open_point_id() IS
  'The open restore point, or NULL. Backed by simulation_restore_points_single_open_idx, so this is a one-row index probe.';

-- ----------------------------------------------------------------- journal --

-- The trigger arguments are the row's primary-key column names, resolved once
-- when the trigger is attached rather than looked up again for every row.
CREATE OR REPLACE FUNCTION renier_sim_journal()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
  point_id UUID;
  row_json JSONB;
  pk_value JSONB;
BEGIN
  point_id := renier_sim_open_point_id();
  IF point_id IS NULL THEN
    -- The window closed but the trigger has not been dropped yet (a rollback
    -- drops it at the end of its own transaction). Record nothing.
    RETURN NULL;
  END IF;

  IF TG_OP = 'DELETE' THEN
    row_json := to_jsonb(OLD);
  ELSE
    row_json := to_jsonb(NEW);
  END IF;

  SELECT COALESCE(jsonb_object_agg(entry.key, entry.value), '{}'::JSONB)
    INTO pk_value
    FROM jsonb_each(row_json) AS entry
   WHERE entry.key = ANY (TG_ARGV);

  INSERT INTO simulation_journal
    (restore_point_id, table_name, op, pk, before_row)
  VALUES (
    point_id,
    TG_TABLE_NAME,
    CASE TG_OP WHEN 'INSERT' THEN 'I' WHEN 'UPDATE' THEN 'U' ELSE 'D' END,
    pk_value,
    CASE WHEN TG_OP = 'INSERT' THEN NULL ELSE to_jsonb(OLD) END
  );

  RETURN NULL;
END
$$;

-- ------------------------------------------------------- attach and detach --

CREATE OR REPLACE FUNCTION renier_sim_detach_triggers()
RETURNS INTEGER
LANGUAGE plpgsql
AS $$
DECLARE
  target  TEXT;
  dropped INTEGER := 0;
BEGIN
  FOREACH target IN ARRAY renier_sim_tracked_tables() LOOP
    IF to_regclass(target) IS NULL THEN
      CONTINUE;
    END IF;
    IF EXISTS (
      SELECT 1 FROM pg_trigger
       WHERE tgrelid = to_regclass(target)
         AND tgname = 'zz_renier_sim_journal'
    ) THEN
      EXECUTE format('DROP TRIGGER zz_renier_sim_journal ON %I', target);
      dropped := dropped + 1;
    END IF;
  END LOOP;
  RETURN dropped;
END
$$;

CREATE OR REPLACE FUNCTION renier_sim_attach_triggers()
RETURNS INTEGER
LANGUAGE plpgsql
AS $$
DECLARE
  target     TEXT;
  pk_columns TEXT[];
  pk_args    TEXT;
  attached   INTEGER := 0;
BEGIN
  -- Silent, and idempotent: DROP TRIGGER IF EXISTS would emit a NOTICE per
  -- table on the common path where nothing is attached yet.
  PERFORM renier_sim_detach_triggers();

  FOREACH target IN ARRAY renier_sim_tracked_tables() LOOP
    IF to_regclass(target) IS NULL THEN
      CONTINUE;
    END IF;

    SELECT array_agg(att.attname)
      INTO pk_columns
      FROM pg_index idx
      JOIN pg_attribute att
        ON att.attrelid = idx.indrelid
       AND att.attnum = ANY (idx.indkey)
     WHERE idx.indrelid = to_regclass(target)
       AND idx.indisprimary;

    -- A table with no primary key cannot be reverted row by row, so it is
    -- better to track nothing for it than to journal entries no undo can
    -- apply. Every tracked table has one today; this is the guard for the
    -- day one is added without.
    IF pk_columns IS NULL THEN
      CONTINUE;
    END IF;

    SELECT string_agg(quote_literal(column_name), ', ')
      INTO pk_args
      FROM unnest(pk_columns) AS column_name;

    -- `zz_` so it fires after any other row trigger on the table: Postgres
    -- fires row triggers in name order, and the before-image should be the one
    -- another trigger has already finished adjusting.
    EXECUTE format(
      'CREATE TRIGGER zz_renier_sim_journal
         AFTER INSERT OR UPDATE OR DELETE ON %I
         FOR EACH ROW EXECUTE FUNCTION renier_sim_journal(%s)',
      target, pk_args);
    attached := attached + 1;
  END LOOP;
  RETURN attached;
END
$$;

-- --------------------------------------------------------------- lifecycle --

CREATE OR REPLACE FUNCTION renier_sim_open_restore_point(
  p_label           TEXT,
  p_actor           TEXT,
  p_clock_offset_ms BIGINT DEFAULT 0
)
RETURNS UUID
LANGUAGE plpgsql
AS $$
DECLARE
  new_id UUID;
BEGIN
  IF p_label IS NULL OR length(btrim(p_label)) = 0 THEN
    RAISE EXCEPTION 'A restore point needs a label.' USING ERRCODE = '22023';
  END IF;

  IF EXISTS (SELECT 1 FROM simulation_restore_points WHERE status = 'open') THEN
    RAISE EXCEPTION
      'A restore point is already open. Roll it back or release it first.'
      USING ERRCODE = '55006';
  END IF;

  INSERT INTO simulation_restore_points (label, opened_by, clock_offset_ms)
  VALUES (btrim(p_label), p_actor, COALESCE(p_clock_offset_ms, 0))
  RETURNING id INTO new_id;

  PERFORM renier_sim_attach_triggers();
  RETURN new_id;
END
$$;

-- Applies the inverse of every journal entry, newest first, and closes the
-- window. Returns {"reverted": n, "counts": {"orders": n, ...}}.
--
-- Deliberately contains no DDL. Dropping the journal triggers here would be
-- tidier to read and is what this did first, but `DROP TRIGGER` takes an
-- ACCESS EXCLUSIVE lock on each tracked table for the rest of the
-- transaction — so a rider handset mid-GPS-insert, or the clock''s own
-- write-through landing a moment late, deadlocks the rollback and loses the
-- whole replay. Closing the window is enough to stop journalling: the trigger
-- reads the open point per row and records nothing once there is none.
-- `renier_sim_detach_triggers()` runs separately afterwards, where failing is
-- cheap.
CREATE OR REPLACE FUNCTION renier_sim_rollback_restore_point(
  p_id    UUID,
  p_actor TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
AS $$
DECLARE
  entry        RECORD;
  pk_filter    TEXT;
  reverted     BIGINT  := 0;
  counts       JSONB   := '{}'::JSONB;
  fk_suspended BOOLEAN := TRUE;
BEGIN
  PERFORM 1
     FROM simulation_restore_points
    WHERE id = p_id AND status = 'open'
      FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Restore point % is not open.', p_id
      USING ERRCODE = '55006';
  END IF;

  -- Closed before a single row is touched, so the undo is not journalled into
  -- the log it is draining. A concurrent transaction still holding the older
  -- snapshot may append a few more entries; they are left behind as history
  -- rather than applied, which is the right answer for a change made after
  -- the operator asked to roll back.
  UPDATE simulation_restore_points
     SET status    = 'rolled_back',
         closed_by = p_actor,
         closed_at = now()
   WHERE id = p_id;

  -- Replica mode additionally suppresses foreign-key triggers for the rest of
  -- the transaction. The undo re-creates rows in the exact reverse of the
  -- order they were removed, so it passes only through states the forward path
  -- also passed through — but a per-statement FK check cannot know that and
  -- would reject them. SET LOCAL, so it lapses when this transaction ends
  -- either way.
  --
  -- It needs superuser. Without it the rollback still runs and still reverts
  -- everything a plain reverse replay can; only a journal that interleaves
  -- parent and child rows in an order a single statement cannot satisfy will
  -- fail, and then it fails loudly rather than half-applying.
  BEGIN
    SET LOCAL session_replication_role = 'replica';
  EXCEPTION WHEN insufficient_privilege THEN
    fk_suspended := FALSE;
  END;

  FOR entry IN
    SELECT * FROM simulation_journal
     WHERE restore_point_id = p_id
     ORDER BY seq DESC
  LOOP
    SELECT string_agg(format('%I = %L', key.key, key.value #>> '{}'), ' AND ')
      INTO pk_filter
      FROM jsonb_each(entry.pk) AS key;

    IF pk_filter IS NULL THEN
      CONTINUE;
    END IF;

    -- An update is undone as delete-then-insert rather than a column-by-column
    -- UPDATE ... SET: it restores every column without building a column list
    -- at runtime, and with the window already closed there is no difference in
    -- what gets recorded.
    IF entry.op IN ('I', 'U') THEN
      EXECUTE format('DELETE FROM %I WHERE %s', entry.table_name, pk_filter);
    END IF;

    IF entry.op IN ('U', 'D') THEN
      EXECUTE format(
        'INSERT INTO %I SELECT * FROM jsonb_populate_record(NULL::%I, $1)',
        entry.table_name, entry.table_name)
        USING entry.before_row;
    END IF;

    reverted := reverted + 1;
    counts := jsonb_set(
      counts,
      ARRAY[entry.table_name],
      to_jsonb(COALESCE((counts ->> entry.table_name)::BIGINT, 0) + 1));
  END LOOP;

  DELETE FROM simulation_journal WHERE restore_point_id = p_id;

  UPDATE simulation_restore_points
     SET reverted_rows = reverted
   WHERE id = p_id;

  RETURN jsonb_build_object(
    'reverted', reverted,
    'counts', counts,
    'foreignKeysSuspended', fk_suspended);
END
$$;

-- Closes the window and keeps everything that happened inside it.
CREATE OR REPLACE FUNCTION renier_sim_release_restore_point(
  p_id    UUID,
  p_actor TEXT DEFAULT NULL
)
RETURNS BIGINT
LANGUAGE plpgsql
AS $$
DECLARE
  discarded BIGINT;
BEGIN
  PERFORM 1
     FROM simulation_restore_points
    WHERE id = p_id AND status = 'open'
      FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Restore point % is not open.', p_id
      USING ERRCODE = '55006';
  END IF;

  -- No DDL here either; same deadlock reasoning as the rollback above.
  -- `renier_sim_detach_triggers()` runs separately once this commits.
  UPDATE simulation_restore_points
     SET status    = 'released',
         closed_by = p_actor,
         closed_at = now()
   WHERE id = p_id;

  WITH removed AS (
    DELETE FROM simulation_journal WHERE restore_point_id = p_id RETURNING 1
  )
  SELECT count(*) INTO discarded FROM removed;

  RETURN discarded;
END
$$;
