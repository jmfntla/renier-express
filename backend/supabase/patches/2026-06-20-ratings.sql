-- Member ratings & reviews for completed deliveries.
-- One rating per order; attributed to the rider profile that delivered it.
BEGIN;

CREATE TABLE IF NOT EXISTS ratings (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  test_run_id TEXT,
  order_id UUID NOT NULL UNIQUE REFERENCES orders(id) ON DELETE CASCADE,
  rider_id UUID NOT NULL REFERENCES rider_profiles(id),
  by_profile_id UUID NOT NULL REFERENCES profiles(id),
  stars SMALLINT NOT NULL CHECK (stars BETWEEN 1 AND 5),
  comment TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS ratings_rider_id_idx ON ratings(rider_id);
CREATE INDEX IF NOT EXISTS ratings_test_run_id_idx ON ratings(test_run_id);

ALTER TABLE ratings ENABLE ROW LEVEL SECURITY;

-- The member who placed the order can read and create its rating.
DROP POLICY IF EXISTS ratings_sender_read ON ratings;
CREATE POLICY ratings_sender_read ON ratings
  FOR SELECT USING (by_profile_id = public.current_profile_id());

DROP POLICY IF EXISTS ratings_sender_write ON ratings;
CREATE POLICY ratings_sender_write ON ratings
  FOR INSERT WITH CHECK (
    by_profile_id = public.current_profile_id()
    AND EXISTS (
      SELECT 1 FROM orders o
      WHERE o.id = ratings.order_id
        AND o.sender_id = public.current_profile_id()
    )
  );

-- The rated rider can read their own ratings.
DROP POLICY IF EXISTS ratings_rider_read ON ratings;
CREATE POLICY ratings_rider_read ON ratings
  FOR SELECT USING (rider_id = public.current_rider_profile_id());

-- Admins can read everything.
DROP POLICY IF EXISTS ratings_admin_all ON ratings;
CREATE POLICY ratings_admin_all ON ratings
  FOR ALL USING (public.is_admin()) WITH CHECK (public.is_admin());

COMMIT;

NOTIFY pgrst, 'reload schema';
