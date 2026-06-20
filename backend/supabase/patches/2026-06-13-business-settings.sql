-- Seed configurable business-rule keys (single source of truth for pricing — A8 / X4).
-- Delivery fee and rider commission move out of hardcoded constants and into system_config.
INSERT INTO system_config (key, value) VALUES
  ('delivery_fee_php', '100'),
  ('rider_commission_php', '50')
ON CONFLICT (key) DO NOTHING;
