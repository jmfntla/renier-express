-- =============================================================================
-- Row Level Security policies for Renier Express.
--
-- Assumptions:
--   * Authentication is handled by Supabase Auth. profiles.auth_id maps to
--     auth.users.id. The backend's service role key bypasses RLS; mobile
--     clients use the user's JWT and these policies are load-bearing.
--   * Helper functions below use SECURITY DEFINER to avoid the recursive
--     "policy on profiles that queries profiles" trap.
--   * system_config and ai_training_data are admin-only.
--
-- Apply order: schema.sql -> rls.sql -> seeds.sql.
-- =============================================================================

-- ---------- Helper functions (SECURITY DEFINER, bypass RLS internally) -------

CREATE OR REPLACE FUNCTION public.current_profile_id()
RETURNS UUID
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT id FROM profiles WHERE auth_id = auth.uid() LIMIT 1;
$$;

CREATE OR REPLACE FUNCTION public.current_role()
RETURNS user_role
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT role FROM profiles WHERE auth_id = auth.uid() LIMIT 1;
$$;

CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM profiles
    WHERE auth_id = auth.uid() AND role = 'admin' AND is_active = true
  );
$$;

CREATE OR REPLACE FUNCTION public.current_rider_profile_id()
RETURNS UUID
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT rp.id
  FROM rider_profiles rp
  JOIN profiles p ON p.id = rp.profile_id
  WHERE p.auth_id = auth.uid()
  LIMIT 1;
$$;

REVOKE ALL ON FUNCTION public.current_profile_id() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.current_role() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.is_admin() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.current_rider_profile_id() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.current_profile_id() TO authenticated;
GRANT EXECUTE ON FUNCTION public.current_role() TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_admin() TO authenticated;
GRANT EXECUTE ON FUNCTION public.current_rider_profile_id() TO authenticated;

-- ---------- Enable RLS ------------------------------------------------------

ALTER TABLE profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE addresses ENABLE ROW LEVEL SECURITY;
ALTER TABLE invite_links ENABLE ROW LEVEL SECURITY;
ALTER TABLE rider_profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE order_status_history ENABLE ROW LEVEL SECURITY;
ALTER TABLE stops ENABLE ROW LEVEL SECURITY;
ALTER TABLE batches ENABLE ROW LEVEL SECURITY;
ALTER TABLE proof_of_delivery ENABLE ROW LEVEL SECURITY;
ALTER TABLE proof_of_pickup ENABLE ROW LEVEL SECURITY;
ALTER TABLE ratings ENABLE ROW LEVEL SECURITY;
ALTER TABLE rider_locations ENABLE ROW LEVEL SECURITY;
ALTER TABLE notifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE device_tokens ENABLE ROW LEVEL SECURITY;
ALTER TABLE system_config ENABLE ROW LEVEL SECURITY;
ALTER TABLE ai_training_data ENABLE ROW LEVEL SECURITY;

-- ---------- profiles --------------------------------------------------------

CREATE POLICY profiles_self_read ON profiles
  FOR SELECT USING (auth_id = auth.uid());

CREATE POLICY profiles_admin_read ON profiles
  FOR SELECT USING (public.is_admin());

CREATE POLICY profiles_self_update ON profiles
  FOR UPDATE USING (auth_id = auth.uid())
  WITH CHECK (auth_id = auth.uid() AND role = (SELECT role FROM profiles WHERE auth_id = auth.uid()));

CREATE POLICY profiles_admin_write ON profiles
  FOR ALL USING (public.is_admin()) WITH CHECK (public.is_admin());

-- ---------- addresses -------------------------------------------------------

CREATE POLICY addresses_owner_all ON addresses
  FOR ALL USING (profile_id = public.current_profile_id())
  WITH CHECK (profile_id = public.current_profile_id());

CREATE POLICY addresses_admin_read ON addresses
  FOR SELECT USING (public.is_admin());

-- ---------- invite_links ----------------------------------------------------

CREATE POLICY invite_links_admin_all ON invite_links
  FOR ALL USING (public.is_admin()) WITH CHECK (public.is_admin());

-- A pending registrant has no profile yet, so consumption of an invite link
-- runs through the backend service role. No anon/authenticated SELECT policy
-- is needed; service role bypasses RLS.

-- ---------- rider_profiles --------------------------------------------------

CREATE POLICY rider_profiles_self_read ON rider_profiles
  FOR SELECT USING (profile_id = public.current_profile_id());

CREATE POLICY rider_profiles_admin_all ON rider_profiles
  FOR ALL USING (public.is_admin()) WITH CHECK (public.is_admin());

CREATE POLICY rider_profiles_self_update ON rider_profiles
  FOR UPDATE USING (profile_id = public.current_profile_id())
  WITH CHECK (profile_id = public.current_profile_id());

-- ---------- orders ----------------------------------------------------------

CREATE POLICY orders_sender_read ON orders
  FOR SELECT USING (sender_id = public.current_profile_id());

CREATE POLICY orders_sender_insert ON orders
  FOR INSERT WITH CHECK (sender_id = public.current_profile_id());

CREATE POLICY orders_sender_cancel ON orders
  FOR UPDATE USING (
    sender_id = public.current_profile_id()
    AND current_status IN ('order_placed', 'confirmed')
  ) WITH CHECK (sender_id = public.current_profile_id());

CREATE POLICY orders_admin_all ON orders
  FOR ALL USING (public.is_admin()) WITH CHECK (public.is_admin());

CREATE POLICY orders_assigned_rider_read ON orders
  FOR SELECT USING (
    EXISTS (
      SELECT 1 FROM stops s
      JOIN batches b ON b.id = s.batch_id
      WHERE s.order_id = orders.id
        AND b.assigned_rider_id = public.current_rider_profile_id()
    )
  );

-- ---------- order_status_history --------------------------------------------

CREATE POLICY order_status_history_sender_read ON order_status_history
  FOR SELECT USING (
    EXISTS (
      SELECT 1 FROM orders o
      WHERE o.id = order_status_history.order_id
        AND o.sender_id = public.current_profile_id()
    )
  );

CREATE POLICY order_status_history_admin_all ON order_status_history
  FOR ALL USING (public.is_admin()) WITH CHECK (public.is_admin());

CREATE POLICY order_status_history_rider_insert ON order_status_history
  FOR INSERT WITH CHECK (
    EXISTS (
      SELECT 1 FROM stops s
      JOIN batches b ON b.id = s.batch_id
      WHERE s.order_id = order_status_history.order_id
        AND b.assigned_rider_id = public.current_rider_profile_id()
    )
  );

-- ---------- stops -----------------------------------------------------------

CREATE POLICY stops_sender_read ON stops
  FOR SELECT USING (
    EXISTS (
      SELECT 1 FROM orders o
      WHERE o.id = stops.order_id AND o.sender_id = public.current_profile_id()
    )
  );

CREATE POLICY stops_rider_read ON stops
  FOR SELECT USING (
    EXISTS (
      SELECT 1 FROM batches b
      WHERE b.id = stops.batch_id AND b.assigned_rider_id = public.current_rider_profile_id()
    )
  );

CREATE POLICY stops_rider_update ON stops
  FOR UPDATE USING (
    EXISTS (
      SELECT 1 FROM batches b
      WHERE b.id = stops.batch_id AND b.assigned_rider_id = public.current_rider_profile_id()
    )
  ) WITH CHECK (
    EXISTS (
      SELECT 1 FROM batches b
      WHERE b.id = stops.batch_id AND b.assigned_rider_id = public.current_rider_profile_id()
    )
  );

CREATE POLICY stops_admin_all ON stops
  FOR ALL USING (public.is_admin()) WITH CHECK (public.is_admin());

-- ---------- batches ---------------------------------------------------------

CREATE POLICY batches_rider_read ON batches
  FOR SELECT USING (assigned_rider_id = public.current_rider_profile_id());

CREATE POLICY batches_admin_all ON batches
  FOR ALL USING (public.is_admin()) WITH CHECK (public.is_admin());

-- ---------- proof_of_delivery -----------------------------------------------

CREATE POLICY pod_sender_read ON proof_of_delivery
  FOR SELECT USING (
    EXISTS (
      SELECT 1 FROM orders o
      WHERE o.id = proof_of_delivery.order_id AND o.sender_id = public.current_profile_id()
    )
  );

CREATE POLICY pod_rider_write ON proof_of_delivery
  FOR INSERT WITH CHECK (rider_id = public.current_rider_profile_id());

CREATE POLICY pod_rider_read ON proof_of_delivery
  FOR SELECT USING (rider_id = public.current_rider_profile_id());

CREATE POLICY pod_admin_all ON proof_of_delivery
  FOR ALL USING (public.is_admin()) WITH CHECK (public.is_admin());

-- ---------- proof_of_pickup -------------------------------------------------

CREATE POLICY pop_sender_read ON proof_of_pickup
  FOR SELECT USING (
    EXISTS (
      SELECT 1 FROM orders o
      WHERE o.id = proof_of_pickup.order_id AND o.sender_id = public.current_profile_id()
    )
  );

CREATE POLICY pop_rider_write ON proof_of_pickup
  FOR INSERT WITH CHECK (rider_id = public.current_rider_profile_id());

CREATE POLICY pop_rider_read ON proof_of_pickup
  FOR SELECT USING (rider_id = public.current_rider_profile_id());

CREATE POLICY pop_admin_all ON proof_of_pickup
  FOR ALL USING (public.is_admin()) WITH CHECK (public.is_admin());

-- ---------- ratings ---------------------------------------------------------

CREATE POLICY ratings_sender_read ON ratings
  FOR SELECT USING (by_profile_id = public.current_profile_id());

CREATE POLICY ratings_sender_write ON ratings
  FOR INSERT WITH CHECK (
    by_profile_id = public.current_profile_id()
    AND EXISTS (
      SELECT 1 FROM orders o
      WHERE o.id = ratings.order_id
        AND o.sender_id = public.current_profile_id()
    )
  );

CREATE POLICY ratings_rider_read ON ratings
  FOR SELECT USING (rider_id = public.current_rider_profile_id());

CREATE POLICY ratings_admin_all ON ratings
  FOR ALL USING (public.is_admin()) WITH CHECK (public.is_admin());

-- ---------- rider_locations -------------------------------------------------

CREATE POLICY rider_locations_self_insert ON rider_locations
  FOR INSERT WITH CHECK (rider_id = public.current_rider_profile_id());

CREATE POLICY rider_locations_self_read ON rider_locations
  FOR SELECT USING (rider_id = public.current_rider_profile_id());

-- A member tracking their out-for-delivery order can read the assigned rider's
-- location stream. Realtime clients need this policy.
CREATE POLICY rider_locations_tracking_member_read ON rider_locations
  FOR SELECT USING (
    EXISTS (
      SELECT 1
      FROM orders o
      JOIN stops s ON s.order_id = o.id
      JOIN batches b ON b.id = s.batch_id
      WHERE b.assigned_rider_id = rider_locations.rider_id
        AND o.sender_id = public.current_profile_id()
        AND o.current_status = 'out_for_delivery'
    )
  );

CREATE POLICY rider_locations_admin_read ON rider_locations
  FOR SELECT USING (public.is_admin());

-- ---------- notifications ---------------------------------------------------

CREATE POLICY notifications_self_read ON notifications
  FOR SELECT USING (recipient_id = public.current_profile_id());

CREATE POLICY notifications_self_update ON notifications
  FOR UPDATE USING (recipient_id = public.current_profile_id())
  WITH CHECK (recipient_id = public.current_profile_id());

-- Inserts are performed by the backend service role, which bypasses RLS.

-- ---------- device_tokens ---------------------------------------------------

CREATE POLICY device_tokens_self_all ON device_tokens
  FOR ALL USING (profile_id = public.current_profile_id())
  WITH CHECK (profile_id = public.current_profile_id());

-- ---------- system_config ---------------------------------------------------

CREATE POLICY system_config_admin_all ON system_config
  FOR ALL USING (public.is_admin()) WITH CHECK (public.is_admin());

-- ---------- ai_training_data ------------------------------------------------

CREATE POLICY ai_training_data_admin_all ON ai_training_data
  FOR ALL USING (public.is_admin()) WITH CHECK (public.is_admin());
