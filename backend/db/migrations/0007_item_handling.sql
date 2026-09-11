-- Declared item handling: dimensions, weight, and the handling flags a rider
-- has to know before the parcel is in the bag.
--
-- Until now the only thing a booking said about its contents was
-- `item_description`, one free-text line. A member with a glass display case
-- and a member with a bundle of documents filed the same shape of booking, so
-- "handle this one carefully" was a sentence someone had to read and remember
-- rather than a field anything could act on. Sizing a batch, warning a rider,
-- and flagging a parcel in the app all need the facts as columns.
--
-- Every column is nullable or defaults to false: existing rows declared
-- nothing, and backfilling a guess (a default size, "not fragile") would put
-- claims in the database that no member ever made.

ALTER TABLE orders
  ADD COLUMN IF NOT EXISTS item_length_cm NUMERIC(7,2),
  ADD COLUMN IF NOT EXISTS item_width_cm NUMERIC(7,2),
  ADD COLUMN IF NOT EXISTS item_height_cm NUMERIC(7,2),
  ADD COLUMN IF NOT EXISTS item_weight_kg NUMERIC(7,2),
  ADD COLUMN IF NOT EXISTS is_fragile BOOLEAN NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS is_perishable BOOLEAN NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS keep_upright BOOLEAN NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS handling_notes TEXT;

-- A dimension is a measurement, so zero and negative values are not "unknown",
-- they are wrong. The upper bounds match what a motorcycle courier can carry:
-- anything past them is a typo (300 for 30.0) rather than a parcel.
ALTER TABLE orders
  DROP CONSTRAINT IF EXISTS orders_item_dimensions_positive;
ALTER TABLE orders
  ADD CONSTRAINT orders_item_dimensions_positive CHECK (
    (item_length_cm IS NULL OR (item_length_cm > 0 AND item_length_cm <= 300))
    AND (item_width_cm IS NULL OR (item_width_cm > 0 AND item_width_cm <= 300))
    AND (item_height_cm IS NULL OR (item_height_cm > 0 AND item_height_cm <= 300))
    AND (item_weight_kg IS NULL OR (item_weight_kg > 0 AND item_weight_kg <= 100))
  );

COMMENT ON COLUMN orders.item_length_cm IS
  'Longest side of the parcel in centimetres, as declared by the sender. NULL means undeclared, never zero.';
COMMENT ON COLUMN orders.item_weight_kg IS
  'Declared parcel weight in kilograms. NULL means undeclared.';
COMMENT ON COLUMN orders.is_fragile IS
  'The sender declared the contents breakable. Surfaced to the rider on the stop card and on the pickup proof step.';
COMMENT ON COLUMN orders.is_perishable IS
  'Food, flowers, medicine -- time and temperature sensitive contents.';
COMMENT ON COLUMN orders.keep_upright IS
  'The parcel must not be laid on its side (liquids, cakes, plants).';
COMMENT ON COLUMN orders.handling_notes IS
  'Free-text handling instruction that does not fit the flags, e.g. "the handle is taped, lift from underneath".';
