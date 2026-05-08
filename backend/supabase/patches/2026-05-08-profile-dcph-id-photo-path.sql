-- Add the DCPH ID photo path column used by member registration.
-- Some live/shared projects were created before this field was added.
-- Reload the PostgREST schema cache so inserts can use the new column
-- immediately without waiting for the cache to refresh on its own.

ALTER TABLE profiles
  ADD COLUMN IF NOT EXISTS dcph_id_photo_path TEXT;

DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'profiles'
      AND column_name = 'dcph_id_photo_url'
  ) THEN
    UPDATE profiles
    SET dcph_id_photo_path = COALESCE(dcph_id_photo_path, dcph_id_photo_url)
    WHERE dcph_id_photo_path IS NULL
      AND dcph_id_photo_url IS NOT NULL;
  END IF;
END $$;

NOTIFY pgrst, 'reload schema';
