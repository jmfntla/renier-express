-- Declared parcel weight: preserve whole-gram precision in kilograms.
--
-- The booking forms accept whole grams as well as kilograms. One gram is
-- 0.001 kg, so storing those entries needs three kg decimals rather than two.
-- Widening the scale preserves every existing value without rounding it.
--
-- The type change rewrites orders and briefly takes an exclusive lock.
-- Only the numeric type changes. The range constraint introduced in
-- 0007_item_handling.sql (> 0 AND <= 100) is unaffected.
SET LOCAL lock_timeout = '10s';

ALTER TABLE orders ALTER COLUMN item_weight_kg TYPE NUMERIC(7,3);

COMMENT ON COLUMN orders.item_weight_kg IS
  'Declared parcel weight in kilograms with whole-gram precision. NULL means undeclared.';
