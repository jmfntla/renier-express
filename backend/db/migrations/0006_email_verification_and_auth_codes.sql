-- Email verification, self-service password reset, and the pending-email
-- handshake behind change-email.
--
-- Until now `profiles.email` was never confirmed against the actual inbox:
-- registration ran an `@IsEmail()` syntax check and nothing else, and
-- `POST /me/change-email` wrote the new address straight through, so a typo
-- silently orphaned the account. Password reset did not exist as a
-- self-service flow at all -- `forgot-password` only raised an in-app alert
-- for the admins, who reset the password by hand.
--
-- All three now run on one short-lived numeric code mailed to the address
-- being proven. One table with a `purpose` discriminator covers them rather
-- than three near-identical tables.

ALTER TABLE profiles
  ADD COLUMN IF NOT EXISTS email_verified_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS pending_email TEXT;

COMMENT ON COLUMN profiles.email_verified_at IS
  'Set when the account proved control of profiles.email by entering a mailed code. Deliberately NOT backfilled: rows created before this migration were never verified, and claiming otherwise would be a lie the Google account-linking rules later depend on.';

COMMENT ON COLUMN profiles.pending_email IS
  'A change-email request awaiting confirmation. Only promoted into profiles.email once the code mailed to it comes back, so a mistyped address costs the user nothing.';

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_type WHERE typname = 'auth_code_purpose') THEN
    CREATE TYPE auth_code_purpose AS ENUM (
      'password_reset',
      'email_verify',
      'email_change'
    );
  END IF;
END
$$;

CREATE TABLE IF NOT EXISTS auth_codes (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  profile_id UUID NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  purpose auth_code_purpose NOT NULL,
  -- bcrypt of the 6 digits. The plaintext exists only in the email: a leaked
  -- database backup must not hand over live reset codes.
  code_hash TEXT NOT NULL,
  -- Where the code was actually sent. Differs from profiles.email for
  -- email_change, which proves the NEW address.
  target_email TEXT NOT NULL,
  expires_at TIMESTAMPTZ NOT NULL,
  attempts INT NOT NULL DEFAULT 0,
  consumed_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- The hot path is "newest live code for this profile and purpose", which is
-- what both verification and the resend cooldown ask for.
CREATE INDEX IF NOT EXISTS auth_codes_profile_purpose_idx
  ON auth_codes (profile_id, purpose, created_at DESC);
