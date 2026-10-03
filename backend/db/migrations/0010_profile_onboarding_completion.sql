-- Account-level completion of the member onboarding carousel.
--
-- Until now only a device-local flag remembered that a member had seen App
-- Features, so a new device or reinstall replayed the whole carousel. Keep
-- the first completion on the profile so every device can read the same fact.
-- Existing rows stay null: a device flag is not evidence available to this
-- migration, and accounts that have never seen the carousel must still see it.

ALTER TABLE profiles
  ADD COLUMN IF NOT EXISTS onboarding_completed_at TIMESTAMPTZ;

COMMENT ON COLUMN profiles.onboarding_completed_at IS
  'The first time the account completed member onboarding, including Skip. Deliberately not backfilled: null means the account has not reported seeing it. Device-local completions are synced by the authenticated app.';
