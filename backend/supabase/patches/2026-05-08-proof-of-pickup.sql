BEGIN;

CREATE TABLE IF NOT EXISTS proof_of_pickup (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  test_run_id TEXT,
  order_id UUID NOT NULL UNIQUE REFERENCES orders(id) ON DELETE CASCADE,
  stop_id UUID NOT NULL REFERENCES stops(id),
  rider_id UUID NOT NULL REFERENCES rider_profiles(id),
  photo_path TEXT NOT NULL,
  remarks TEXT,
  captured_at TIMESTAMPTZ NOT NULL,
  latitude DOUBLE PRECISION,
  longitude DOUBLE PRECISION,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

ALTER TABLE proof_of_pickup
  ADD COLUMN IF NOT EXISTS photo_url TEXT;

UPDATE proof_of_pickup
SET photo_url = photo_path
WHERE photo_url IS NULL AND photo_path IS NOT NULL;

CREATE INDEX IF NOT EXISTS proof_of_pickup_test_run_id_idx
  ON proof_of_pickup(test_run_id);

ALTER TABLE proof_of_pickup ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS pop_sender_read ON proof_of_pickup;
CREATE POLICY pop_sender_read ON proof_of_pickup
  FOR SELECT USING (
    EXISTS (
      SELECT 1 FROM orders o
      WHERE o.id = proof_of_pickup.order_id
        AND o.sender_id = public.current_profile_id()
    )
  );

DROP POLICY IF EXISTS pop_rider_write ON proof_of_pickup;
CREATE POLICY pop_rider_write ON proof_of_pickup
  FOR INSERT WITH CHECK (rider_id = public.current_rider_profile_id());

DROP POLICY IF EXISTS pop_rider_read ON proof_of_pickup;
CREATE POLICY pop_rider_read ON proof_of_pickup
  FOR SELECT USING (rider_id = public.current_rider_profile_id());

DROP POLICY IF EXISTS pop_admin_all ON proof_of_pickup;
CREATE POLICY pop_admin_all ON proof_of_pickup
  FOR ALL USING (public.is_admin()) WITH CHECK (public.is_admin());

INSERT INTO storage.buckets (id, name, public)
VALUES ('pickup-photos', 'pickup-photos', false)
ON CONFLICT (id) DO UPDATE SET public = EXCLUDED.public;

COMMIT;
