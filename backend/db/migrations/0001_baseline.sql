-- Renier Express — Postgres baseline (consolidates supabase/schema.sql plus the
-- portable columns from supabase/patches/*, minus all Supabase-isms (RLS,
-- storage, realtime, auth.users FKs). Adds `profiles.password_hash` for
-- self-hosted auth. Run once by scripts/migrate.ts.

CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE TYPE user_role AS ENUM ('admin', 'member', 'rider');
CREATE TYPE registration_status AS ENUM ('pending', 'approved', 'rejected');
CREATE TYPE order_status AS ENUM (
  'order_placed',
  'confirmed',
  'batched',
  'assigned',
  'out_for_pickup',
  'picked_up',
  'in_transit',
  'arrived_at_hub',
  'out_for_delivery',
  'delivered',
  'failed_attempt',
  'rescheduled',
  'returned_to_sender',
  'cancelled'
);
CREATE TYPE stop_type AS ENUM ('pickup', 'delivery');
CREATE TYPE time_window AS ENUM ('morning', 'afternoon', 'evening');
CREATE TYPE hub_id AS ENUM ('bulacan', 'makati');
CREATE TYPE insertion_type AS ENUM ('standard', 'priority');
CREATE TYPE payment_status AS ENUM ('paid', 'unpaid');

CREATE TABLE profiles (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  auth_id UUID UNIQUE,
  test_run_id TEXT,
  role user_role NOT NULL DEFAULT 'member',
  full_name TEXT NOT NULL,
  contact_number TEXT NOT NULL,
  email TEXT NOT NULL,
  -- Self-hosted auth (postgres mode): bcrypt hash. Null for supabase-era rows.
  password_hash TEXT,
  registration_status registration_status NOT NULL DEFAULT 'pending',
  dcph_id_photo_path TEXT,
  avatar_path TEXT,
  rejection_reason TEXT,
  invite_link_id UUID,
  is_active BOOLEAN NOT NULL DEFAULT true,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX profiles_email_lower_idx ON profiles (lower(email));

CREATE TABLE addresses (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  profile_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  label TEXT NOT NULL,
  formatted_address TEXT NOT NULL,
  latitude DOUBLE PRECISION NOT NULL,
  longitude DOUBLE PRECISION NOT NULL,
  place_id TEXT,
  notes TEXT,
  is_default BOOLEAN NOT NULL DEFAULT false,
  person_name TEXT,
  contact_number TEXT,
  address_type TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX addresses_profile_id_idx ON addresses(profile_id);

CREATE TABLE invite_links (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  created_by UUID REFERENCES profiles(id),
  token TEXT NOT NULL UNIQUE,
  expires_at TIMESTAMPTZ NOT NULL,
  used_by UUID REFERENCES profiles(id),
  used_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE rider_profiles (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  profile_id UUID NOT NULL UNIQUE REFERENCES profiles(id) ON DELETE CASCADE,
  coverage_zone JSONB NOT NULL DEFAULT '{}'::jsonb,
  is_available BOOLEAN NOT NULL DEFAULT true,
  availability_updated_at TIMESTAMPTZ,
  vehicle_plate TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE orders (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  test_run_id TEXT,
  reference_code TEXT NOT NULL UNIQUE,
  sender_id UUID NOT NULL REFERENCES profiles(id),
  recipient_id UUID REFERENCES profiles(id),
  recipient_name TEXT NOT NULL,
  recipient_contact TEXT NOT NULL,
  pickup_address TEXT NOT NULL,
  pickup_latitude DOUBLE PRECISION NOT NULL,
  pickup_longitude DOUBLE PRECISION NOT NULL,
  dropoff_address TEXT NOT NULL,
  dropoff_latitude DOUBLE PRECISION NOT NULL,
  dropoff_longitude DOUBLE PRECISION NOT NULL,
  preferred_pickup_date DATE NOT NULL,
  preferred_delivery_date DATE NOT NULL,
  time_window_preference time_window,
  item_description TEXT NOT NULL,
  item_photo_path TEXT,
  payment_on_delivery BOOLEAN NOT NULL DEFAULT false,
  cod_amount NUMERIC(12,2),
  delivery_fee_amount NUMERIC(12,2),
  total_collection_amount NUMERIC(12,2),
  assigned_hub hub_id,
  current_status order_status NOT NULL DEFAULT 'order_placed',
  failed_attempt_count INT NOT NULL DEFAULT 0,
  payment_status payment_status,
  intraday_expires_at TIMESTAMPTZ,
  estimated_delivery_minutes DOUBLE PRECISION,
  eta_source TEXT,
  eta_computed_at TIMESTAMPTZ,
  is_intraday_insertion BOOLEAN NOT NULL DEFAULT false,
  insertion_type insertion_type,
  insertion_accepted_by_rider BOOLEAN,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  cancelled_at TIMESTAMPTZ,
  cancelled_by UUID REFERENCES profiles(id),
  cancellation_reason TEXT
);

CREATE TABLE order_status_history (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  test_run_id TEXT,
  order_id UUID NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
  from_status order_status,
  to_status order_status NOT NULL,
  changed_by UUID REFERENCES profiles(id),
  remarks TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE batches (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  test_run_id TEXT,
  batch_date DATE NOT NULL,
  assigned_hub hub_id NOT NULL,
  assigned_rider_id UUID REFERENCES rider_profiles(id),
  cluster_label INT,
  is_manually_created BOOLEAN NOT NULL DEFAULT false,
  is_confirmed BOOLEAN NOT NULL DEFAULT false,
  is_route_optimized BOOLEAN NOT NULL DEFAULT false,
  stop_count INT NOT NULL DEFAULT 0,
  total_distance_km DOUBLE PRECISION,
  estimated_duration_hours DOUBLE PRECISION,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE stops (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  test_run_id TEXT,
  order_id UUID NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
  type stop_type NOT NULL,
  scheduled_date DATE NOT NULL,
  address TEXT NOT NULL,
  latitude DOUBLE PRECISION NOT NULL,
  longitude DOUBLE PRECISION NOT NULL,
  contact_name TEXT NOT NULL,
  contact_number TEXT NOT NULL,
  batch_id UUID REFERENCES batches(id),
  route_sequence_index INT,
  assigned_hub hub_id,
  is_completed BOOLEAN NOT NULL DEFAULT false,
  completed_at TIMESTAMPTZ,
  rider_remarks TEXT,
  time_window_preference time_window,
  is_priority BOOLEAN NOT NULL DEFAULT false,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE proof_of_delivery (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  test_run_id TEXT,
  order_id UUID NOT NULL UNIQUE REFERENCES orders(id),
  stop_id UUID NOT NULL REFERENCES stops(id),
  rider_id UUID NOT NULL REFERENCES rider_profiles(id),
  photo_path TEXT NOT NULL,
  signature_path TEXT NOT NULL,
  remarks TEXT,
  payment_status payment_status NOT NULL,
  amount_collected NUMERIC(12,2),
  captured_at TIMESTAMPTZ NOT NULL,
  latitude DOUBLE PRECISION,
  longitude DOUBLE PRECISION,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE proof_of_pickup (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  test_run_id TEXT,
  order_id UUID NOT NULL UNIQUE REFERENCES orders(id),
  stop_id UUID NOT NULL REFERENCES stops(id),
  rider_id UUID NOT NULL REFERENCES rider_profiles(id),
  photo_path TEXT NOT NULL,
  remarks TEXT,
  captured_at TIMESTAMPTZ NOT NULL,
  latitude DOUBLE PRECISION,
  longitude DOUBLE PRECISION,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE ratings (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  test_run_id TEXT,
  order_id UUID NOT NULL UNIQUE REFERENCES orders(id) ON DELETE CASCADE,
  rider_id UUID NOT NULL REFERENCES rider_profiles(id),
  by_profile_id UUID NOT NULL REFERENCES profiles(id),
  stars SMALLINT NOT NULL CHECK (stars BETWEEN 1 AND 5),
  comment TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE rider_locations (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  test_run_id TEXT,
  rider_id UUID NOT NULL REFERENCES rider_profiles(id),
  latitude DOUBLE PRECISION NOT NULL,
  longitude DOUBLE PRECISION NOT NULL,
  accuracy DOUBLE PRECISION,
  heading DOUBLE PRECISION,
  speed DOUBLE PRECISION,
  recorded_at TIMESTAMPTZ NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE notifications (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  test_run_id TEXT,
  recipient_id UUID NOT NULL REFERENCES profiles(id),
  title TEXT NOT NULL,
  body TEXT NOT NULL,
  data JSONB,
  is_read BOOLEAN NOT NULL DEFAULT false,
  is_persistent_alert BOOLEAN NOT NULL DEFAULT false,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE device_tokens (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  test_run_id TEXT,
  profile_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  token TEXT NOT NULL,
  platform TEXT NOT NULL,
  is_active BOOLEAN NOT NULL DEFAULT true,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (profile_id, token)
);

CREATE TABLE system_config (
  key TEXT PRIMARY KEY,
  value JSONB NOT NULL,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_by UUID REFERENCES profiles(id)
);

CREATE TABLE ai_training_data (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  test_run_id TEXT,
  -- Free-text label, not an FK: seeded/analytical rows are not tied to a real
  -- order. Real POD-written rows still store their order UUID here as text.
  order_id TEXT,
  distance_km DOUBLE PRECISION,
  day_of_week INT,
  hour_of_day INT,
  area_cluster INT,
  batch_size INT,
  stop_sequence_position INT,
  actual_delivery_duration_minutes DOUBLE PRECISION,
  booking_date DATE,
  booking_count_for_date INT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX orders_sender_id_idx ON orders(sender_id);
CREATE INDEX orders_test_run_id_idx ON orders(test_run_id);
CREATE INDEX orders_status_idx ON orders(current_status);
CREATE INDEX orders_delivery_date_idx ON orders(preferred_delivery_date);
CREATE INDEX order_status_history_order_id_idx ON order_status_history(order_id);
CREATE INDEX order_status_history_test_run_id_idx ON order_status_history(test_run_id);
CREATE INDEX stops_scheduled_date_idx ON stops(scheduled_date);
CREATE INDEX stops_batch_id_idx ON stops(batch_id);
CREATE INDEX stops_order_id_idx ON stops(order_id);
CREATE INDEX stops_test_run_id_idx ON stops(test_run_id);
CREATE INDEX batches_batch_date_idx ON batches(batch_date);
CREATE INDEX batches_assigned_rider_id_idx ON batches(assigned_rider_id);
CREATE INDEX batches_test_run_id_idx ON batches(test_run_id);
CREATE INDEX notifications_recipient_id_idx ON notifications(recipient_id, created_at DESC);
CREATE INDEX notifications_test_run_id_idx ON notifications(test_run_id);
CREATE INDEX profiles_test_run_id_idx ON profiles(test_run_id);
CREATE INDEX proof_of_delivery_test_run_id_idx ON proof_of_delivery(test_run_id);
CREATE INDEX proof_of_pickup_test_run_id_idx ON proof_of_pickup(test_run_id);
CREATE INDEX ratings_rider_id_idx ON ratings(rider_id);
CREATE INDEX ratings_test_run_id_idx ON ratings(test_run_id);
CREATE INDEX rider_locations_rider_recorded_idx ON rider_locations(rider_id, recorded_at DESC);
CREATE INDEX rider_locations_test_run_id_idx ON rider_locations(test_run_id);
CREATE INDEX device_tokens_profile_id_idx ON device_tokens(profile_id);
CREATE INDEX device_tokens_test_run_id_idx ON device_tokens(test_run_id);
CREATE INDEX ai_training_data_test_run_id_idx ON ai_training_data(test_run_id);
