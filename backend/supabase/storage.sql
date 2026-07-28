-- =============================================================================
-- Supabase Storage buckets for Renier Express.
--
-- All four buckets are private. The NestJS UploadModule writes via the
-- service-role key (which bypasses RLS), and reads happen through short-lived
-- signed URLs minted by the same backend. No mobile-client direct access.
--
-- Apply order: schema.sql -> rls.sql -> storage.sql -> seeds.sql.
-- =============================================================================

INSERT INTO storage.buckets (id, name, public)
VALUES
  ('dcph-ids',    'dcph-ids',    false),
  ('item-photos', 'item-photos', false),
  ('pod-photos',  'pod-photos',  false),
  ('pickup-photos', 'pickup-photos', false),
  ('signatures',  'signatures',  false),
  ('avatars',     'avatars',     false)
ON CONFLICT (id) DO UPDATE SET public = EXCLUDED.public;

-- Storage RLS: deny all client-side access. The backend uses the service-role
-- key, which bypasses RLS entirely, so no allow-policies are needed for the
-- happy path. We still drop any default policies that may exist so there is
-- no accidental anon access.

DROP POLICY IF EXISTS "Public read"  ON storage.objects;
DROP POLICY IF EXISTS "Public write" ON storage.objects;
