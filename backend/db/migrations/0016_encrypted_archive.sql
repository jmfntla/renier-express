-- Encrypted booking archive: retention seals the personal text it removes
-- instead of discarding it, so an admin can still recover a booking's original
-- details for a dispute. Photos and signatures are not archived.
--
-- Each entry is AES-256-GCM ciphertext produced by the API
-- (src/common/crypto/archive-cipher.ts); the database never sees the key or
-- the plaintext. One entry per (subject_type, subject_id): a retried sweep
-- keeps the first original rather than overwriting it with blanked values.
-- Entries are kept indefinitely and survive account deletion.
--
-- Every unlock by an admin is recorded in archive_unlocks, including failed
-- decryptions, and is visible to other admins.
SET LOCAL lock_timeout = '10s';

CREATE TABLE IF NOT EXISTS encrypted_archives (
  id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  subject_type TEXT NOT NULL
                 CHECK (subject_type IN ('order', 'proof_of_delivery', 'proof_of_pickup')),
  subject_id   UUID NOT NULL,
  order_id     UUID NOT NULL REFERENCES orders(id),
  key_id       TEXT NOT NULL,
  nonce        BYTEA NOT NULL,
  ciphertext   BYTEA NOT NULL,
  auth_tag     BYTEA NOT NULL,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (subject_type, subject_id)
);
CREATE INDEX IF NOT EXISTS encrypted_archives_order_id_idx
  ON encrypted_archives (order_id);
COMMENT ON TABLE encrypted_archives IS
  'AES-256-GCM sealed originals of booking text removed by retention. AAD is subject_type:subject_id. Kept indefinitely.';
COMMENT ON COLUMN encrypted_archives.subject_id IS
  'orders.id for subject_type order; proof_of_delivery.id or proof_of_pickup.id for evidence entries.';
COMMENT ON COLUMN encrypted_archives.key_id IS
  'Id of the key that sealed this entry (ARCHIVE_ENCRYPTION_KEY_ID at the time).';

CREATE TABLE IF NOT EXISTS archive_unlocks (
  id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id   UUID NOT NULL REFERENCES orders(id),
  admin_id   UUID NOT NULL REFERENCES profiles(id),
  reason     TEXT NOT NULL,
  outcome    TEXT NOT NULL CHECK (outcome IN ('opened', 'failed')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS archive_unlocks_order_created_idx
  ON archive_unlocks (order_id, created_at DESC);
COMMENT ON TABLE archive_unlocks IS
  'Audit trail of admin unlocks of encrypted_archives entries, one row per attempt.';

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
    'system_config', 'reference_code_counters', 'deletion_requests',
    'encrypted_archives', 'archive_unlocks'
  ]::TEXT[]
$$;

-- An already-open restore point must journal the new tables too.
DO $$
BEGIN
  IF renier_sim_open_point_id() IS NOT NULL THEN
    PERFORM renier_sim_attach_triggers();
  END IF;
END
$$;
