-- Add COD / payment-on-delivery tracking fields to orders and POD records.

ALTER TABLE orders
  ADD COLUMN IF NOT EXISTS payment_on_delivery BOOLEAN NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS cod_amount NUMERIC(12,2),
  ADD COLUMN IF NOT EXISTS delivery_fee_amount NUMERIC(12,2),
  ADD COLUMN IF NOT EXISTS total_collection_amount NUMERIC(12,2);

ALTER TABLE proof_of_delivery
  ADD COLUMN IF NOT EXISTS amount_collected NUMERIC(12,2);

UPDATE orders
SET payment_on_delivery = false
WHERE payment_on_delivery IS NULL;

NOTIFY pgrst, 'reload schema';
