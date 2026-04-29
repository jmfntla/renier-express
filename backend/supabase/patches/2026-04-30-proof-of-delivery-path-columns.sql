-- Align older shared Supabase projects with the current POD repository contract.
-- Some live projects have photo_url/signature_url as NOT NULL legacy columns.
-- The current app uses photo_path/signature_path. During migration we keep both
-- shapes populated so old constraints do not block POD submission.

ALTER TABLE proof_of_delivery
  ADD COLUMN IF NOT EXISTS photo_path TEXT,
  ADD COLUMN IF NOT EXISTS signature_path TEXT;

DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'proof_of_delivery'
      AND column_name = 'photo_url'
  ) THEN
    UPDATE proof_of_delivery
    SET photo_path = COALESCE(photo_path, photo_url)
    WHERE photo_path IS NULL;

    UPDATE proof_of_delivery
    SET photo_url = COALESCE(photo_url, photo_path)
    WHERE photo_url IS NULL;

    ALTER TABLE proof_of_delivery
      ALTER COLUMN photo_url DROP NOT NULL;
  END IF;

  IF EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'proof_of_delivery'
      AND column_name = 'signature_url'
  ) THEN
    UPDATE proof_of_delivery
    SET signature_path = COALESCE(signature_path, signature_url)
    WHERE signature_path IS NULL;

    UPDATE proof_of_delivery
    SET signature_url = COALESCE(signature_url, signature_path)
    WHERE signature_url IS NULL;

    ALTER TABLE proof_of_delivery
      ALTER COLUMN signature_url DROP NOT NULL;
  END IF;
END $$;

ALTER TABLE proof_of_delivery
  ALTER COLUMN photo_path SET NOT NULL,
  ALTER COLUMN signature_path SET NOT NULL;

NOTIFY pgrst, 'reload schema';
