-- =====================================================================
-- Renier Express - RLS + Realtime publication patch
-- Created: 2026-05-01
--
-- Purpose: enable per-user row-level security on tables that drive UI
-- updates, and add those tables to the supabase_realtime publication so
-- mobile clients receive change events filtered by their auth.uid().
--
-- Backend service-role writes BYPASS RLS automatically. This patch will
-- not break any backend repository operation.
--
-- To roll back, run the rollback block at the bottom of this file.
-- =====================================================================

BEGIN;

-- ---------------------------------------------------------------------
-- Helper functions: derive current user's profile/role from auth.uid()
-- ---------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.current_profile_id()
RETURNS UUID
LANGUAGE SQL
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT id FROM profiles WHERE auth_id = auth.uid() LIMIT 1
$$;

CREATE OR REPLACE FUNCTION public.current_user_role()
RETURNS user_role
LANGUAGE SQL
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT role FROM profiles WHERE auth_id = auth.uid() LIMIT 1
$$;

CREATE OR REPLACE FUNCTION public.current_rider_profile_id()
RETURNS UUID
LANGUAGE SQL
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT rp.id
  FROM rider_profiles rp
  JOIN profiles p ON p.id = rp.profile_id
  WHERE p.auth_id = auth.uid()
  LIMIT 1
$$;

GRANT EXECUTE ON FUNCTION public.current_profile_id() TO authenticated, anon;
GRANT EXECUTE ON FUNCTION public.current_user_role() TO authenticated, anon;
GRANT EXECUTE ON FUNCTION public.current_rider_profile_id() TO authenticated, anon;

-- ---------------------------------------------------------------------
-- profiles
-- Members and riders see only their own profile. Admins see all.
-- (Backend uses service-role to read other profiles for sender names etc.)
-- ---------------------------------------------------------------------

ALTER TABLE profiles ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS profiles_select ON profiles;
CREATE POLICY profiles_select ON profiles
  FOR SELECT
  USING (
    auth_id = auth.uid()
    OR public.current_user_role() = 'admin'
  );

-- ---------------------------------------------------------------------
-- orders
-- Member: sees their own (sender or recipient).
-- Rider: sees orders that have a delivery stop in a batch assigned to them.
-- Admin: sees all.
-- ---------------------------------------------------------------------

ALTER TABLE orders ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS orders_select ON orders;
CREATE POLICY orders_select ON orders
  FOR SELECT
  USING (
    public.current_user_role() = 'admin'
    OR sender_id = public.current_profile_id()
    OR recipient_id = public.current_profile_id()
    OR EXISTS (
      SELECT 1 FROM stops s
      JOIN batches b ON b.id = s.batch_id
      WHERE s.order_id = orders.id
        AND b.assigned_rider_id = public.current_rider_profile_id()
    )
  );

-- ---------------------------------------------------------------------
-- order_status_history
-- Same scoping as orders, joined on order_id.
-- ---------------------------------------------------------------------

ALTER TABLE order_status_history ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS order_status_history_select ON order_status_history;
CREATE POLICY order_status_history_select ON order_status_history
  FOR SELECT
  USING (
    public.current_user_role() = 'admin'
    OR EXISTS (
      SELECT 1 FROM orders o
      WHERE o.id = order_status_history.order_id
        AND (
          o.sender_id = public.current_profile_id()
          OR o.recipient_id = public.current_profile_id()
          OR EXISTS (
            SELECT 1 FROM stops s
            JOIN batches b ON b.id = s.batch_id
            WHERE s.order_id = o.id
              AND b.assigned_rider_id = public.current_rider_profile_id()
          )
        )
    )
  );

-- ---------------------------------------------------------------------
-- stops
-- Same scoping as orders, joined on order_id.
-- ---------------------------------------------------------------------

ALTER TABLE stops ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS stops_select ON stops;
CREATE POLICY stops_select ON stops
  FOR SELECT
  USING (
    public.current_user_role() = 'admin'
    OR EXISTS (
      SELECT 1 FROM orders o
      WHERE o.id = stops.order_id
        AND (
          o.sender_id = public.current_profile_id()
          OR o.recipient_id = public.current_profile_id()
        )
    )
    OR EXISTS (
      SELECT 1 FROM batches b
      WHERE b.id = stops.batch_id
        AND b.assigned_rider_id = public.current_rider_profile_id()
    )
  );

-- ---------------------------------------------------------------------
-- batches
-- Admin: all. Rider: own assignments. Members do not subscribe to batches.
-- ---------------------------------------------------------------------

ALTER TABLE batches ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS batches_select ON batches;
CREATE POLICY batches_select ON batches
  FOR SELECT
  USING (
    public.current_user_role() = 'admin'
    OR assigned_rider_id = public.current_rider_profile_id()
  );

-- ---------------------------------------------------------------------
-- notifications
-- Recipient sees their own. Admins see all (for moderation/debugging).
-- ---------------------------------------------------------------------

ALTER TABLE notifications ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS notifications_select ON notifications;
CREATE POLICY notifications_select ON notifications
  FOR SELECT
  USING (
    public.current_user_role() = 'admin'
    OR recipient_id = public.current_profile_id()
  );

-- ---------------------------------------------------------------------
-- proof_of_delivery
-- Same scoping as orders. Members see their own; rider sees their own.
-- ---------------------------------------------------------------------

ALTER TABLE proof_of_delivery ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS proof_of_delivery_select ON proof_of_delivery;
CREATE POLICY proof_of_delivery_select ON proof_of_delivery
  FOR SELECT
  USING (
    public.current_user_role() = 'admin'
    OR rider_id = public.current_rider_profile_id()
    OR EXISTS (
      SELECT 1 FROM orders o
      WHERE o.id = proof_of_delivery.order_id
        AND (
          o.sender_id = public.current_profile_id()
          OR o.recipient_id = public.current_profile_id()
        )
    )
  );

-- ---------------------------------------------------------------------
-- rider_locations
-- Admin: all. Rider: own. Member: rider locations for orders out_for_delivery
-- assigned to a rider whose batch contains one of their stops.
-- ---------------------------------------------------------------------

ALTER TABLE rider_locations ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS rider_locations_select ON rider_locations;
CREATE POLICY rider_locations_select ON rider_locations
  FOR SELECT
  USING (
    public.current_user_role() = 'admin'
    OR rider_id = public.current_rider_profile_id()
    OR EXISTS (
      SELECT 1 FROM orders o
      JOIN stops s ON s.order_id = o.id
      JOIN batches b ON b.id = s.batch_id
      WHERE b.assigned_rider_id = rider_locations.rider_id
        AND o.current_status = 'out_for_delivery'
        AND (
          o.sender_id = public.current_profile_id()
          OR o.recipient_id = public.current_profile_id()
        )
    )
  );

-- ---------------------------------------------------------------------
-- Realtime publication
-- Add tables we want clients to receive change events for.
-- (Skip profiles - UI doesn't need to react to profile changes in realtime.)
-- ---------------------------------------------------------------------

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
    -- Add each table only if not already in the publication.
    PERFORM 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND tablename = 'orders';
    IF NOT FOUND THEN ALTER PUBLICATION supabase_realtime ADD TABLE orders; END IF;

    PERFORM 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND tablename = 'order_status_history';
    IF NOT FOUND THEN ALTER PUBLICATION supabase_realtime ADD TABLE order_status_history; END IF;

    PERFORM 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND tablename = 'stops';
    IF NOT FOUND THEN ALTER PUBLICATION supabase_realtime ADD TABLE stops; END IF;

    PERFORM 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND tablename = 'batches';
    IF NOT FOUND THEN ALTER PUBLICATION supabase_realtime ADD TABLE batches; END IF;

    PERFORM 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND tablename = 'notifications';
    IF NOT FOUND THEN ALTER PUBLICATION supabase_realtime ADD TABLE notifications; END IF;

    PERFORM 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND tablename = 'proof_of_delivery';
    IF NOT FOUND THEN ALTER PUBLICATION supabase_realtime ADD TABLE proof_of_delivery; END IF;

    PERFORM 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND tablename = 'rider_locations';
    IF NOT FOUND THEN ALTER PUBLICATION supabase_realtime ADD TABLE rider_locations; END IF;
  END IF;
END $$;

COMMIT;

-- =====================================================================
-- VERIFICATION BLOCK
-- Run these AFTER the COMMIT above, in the Supabase SQL editor, while
-- impersonating a real authenticated session. Replace the JWT in the
-- Supabase SQL editor's "Run as" selector to test each role.
-- =====================================================================

-- Sanity 1: helper functions return non-null when auth.uid() is set.
-- Expected: profile_id and role for the logged-in user.
-- SELECT public.current_profile_id() AS profile_id, public.current_user_role() AS role;

-- Sanity 2: as a member, you should see only your own orders.
-- SELECT id, reference_code, sender_id FROM orders;

-- Sanity 3: as an admin, you should see ALL orders.
-- SELECT count(*) FROM orders;

-- Sanity 4: realtime publication includes the seven tables.
-- SELECT tablename FROM pg_publication_tables WHERE pubname = 'supabase_realtime' ORDER BY tablename;
-- Expected rows: batches, notifications, order_status_history, orders, proof_of_delivery, rider_locations, stops

-- =====================================================================
-- ROLLBACK (do not run unless you need to revert)
-- =====================================================================
-- BEGIN;
--   ALTER PUBLICATION supabase_realtime DROP TABLE rider_locations;
--   ALTER PUBLICATION supabase_realtime DROP TABLE proof_of_delivery;
--   ALTER PUBLICATION supabase_realtime DROP TABLE notifications;
--   ALTER PUBLICATION supabase_realtime DROP TABLE batches;
--   ALTER PUBLICATION supabase_realtime DROP TABLE stops;
--   ALTER PUBLICATION supabase_realtime DROP TABLE order_status_history;
--   ALTER PUBLICATION supabase_realtime DROP TABLE orders;
--   DROP POLICY IF EXISTS rider_locations_select ON rider_locations;
--   DROP POLICY IF EXISTS proof_of_delivery_select ON proof_of_delivery;
--   DROP POLICY IF EXISTS notifications_select ON notifications;
--   DROP POLICY IF EXISTS batches_select ON batches;
--   DROP POLICY IF EXISTS stops_select ON stops;
--   DROP POLICY IF EXISTS order_status_history_select ON order_status_history;
--   DROP POLICY IF EXISTS orders_select ON orders;
--   DROP POLICY IF EXISTS profiles_select ON profiles;
--   ALTER TABLE rider_locations DISABLE ROW LEVEL SECURITY;
--   ALTER TABLE proof_of_delivery DISABLE ROW LEVEL SECURITY;
--   ALTER TABLE notifications DISABLE ROW LEVEL SECURITY;
--   ALTER TABLE batches DISABLE ROW LEVEL SECURITY;
--   ALTER TABLE stops DISABLE ROW LEVEL SECURITY;
--   ALTER TABLE order_status_history DISABLE ROW LEVEL SECURITY;
--   ALTER TABLE orders DISABLE ROW LEVEL SECURITY;
--   ALTER TABLE profiles DISABLE ROW LEVEL SECURITY;
--   DROP FUNCTION IF EXISTS public.current_rider_profile_id();
--   DROP FUNCTION IF EXISTS public.current_user_role();
--   DROP FUNCTION IF EXISTS public.current_profile_id();
-- COMMIT;
