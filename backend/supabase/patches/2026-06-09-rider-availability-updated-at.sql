ALTER TABLE rider_profiles ADD COLUMN IF NOT EXISTS availability_updated_at timestamptz;

NOTIFY pgrst, 'reload schema';
