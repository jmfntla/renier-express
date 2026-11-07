-- Record explicit acceptance of versioned legal terms. No backfill: existing
-- accounts must review the current version on their next app session.
ALTER TABLE profiles
  ADD COLUMN IF NOT EXISTS terms_version_accepted TEXT NULL,
  ADD COLUMN IF NOT EXISTS terms_accepted_at TIMESTAMPTZ NULL;

COMMENT ON COLUMN profiles.terms_version_accepted IS
  'Legal terms version explicitly accepted by this account.';
COMMENT ON COLUMN profiles.terms_accepted_at IS
  'Time of explicit acceptance of the recorded terms version.';
