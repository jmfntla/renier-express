-- Profile photo / avatar support.
-- Stores the object path of the uploaded avatar in the private `avatars` bucket;
-- the backend mints short-lived signed URLs for display.
BEGIN;

ALTER TABLE profiles ADD COLUMN IF NOT EXISTS avatar_path text;

INSERT INTO storage.buckets (id, name, public)
VALUES ('avatars', 'avatars', false)
ON CONFLICT (id) DO UPDATE SET public = EXCLUDED.public;

COMMIT;
