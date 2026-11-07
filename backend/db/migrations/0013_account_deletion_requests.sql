-- Account deletion requests are reviewed by another administrator.
-- Keep the profile as an anonymized ledger reference after approval, while
-- removing personal details and sign-in credentials. Pending requests are unique.
ALTER TABLE profiles ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMPTZ;
COMMENT ON COLUMN profiles.deleted_at IS 'Business timestamp of account anonymization. Deleted accounts cannot be reactivated or approved.';

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'deletion_request_status') THEN
    CREATE TYPE deletion_request_status AS ENUM ('pending', 'approved', 'rejected', 'cancelled');
  END IF;
END
$$;

CREATE TABLE IF NOT EXISTS deletion_requests (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  profile_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  reason TEXT,
  status deletion_request_status NOT NULL DEFAULT 'pending',
  requested_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  decided_at TIMESTAMPTZ,
  decided_by UUID REFERENCES profiles(id) ON DELETE SET NULL,
  decision_note TEXT,
  test_run_id TEXT
);
CREATE UNIQUE INDEX IF NOT EXISTS deletion_requests_one_pending_idx
  ON deletion_requests(profile_id) WHERE status = 'pending';
CREATE INDEX IF NOT EXISTS deletion_requests_test_run_id_idx ON deletion_requests(test_run_id);
COMMENT ON TABLE deletion_requests IS 'Administrator-reviewed requests to anonymize an account while retaining booking records.';
COMMENT ON COLUMN deletion_requests.decision_note IS 'Reason for rejecting the request; NULL for approval or cancellation.';
COMMENT ON COLUMN deletion_requests.test_run_id IS 'Simulation run tag, inherited from the requester.';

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
    'system_config', 'reference_code_counters', 'deletion_requests'
  ]::TEXT[]
$$;

-- An already-open restore point must journal the new table too.
DO $$
BEGIN
  IF renier_sim_open_point_id() IS NOT NULL THEN
    PERFORM renier_sim_attach_triggers();
  END IF;
END
$$;
