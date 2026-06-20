INSERT INTO system_config (key, value) VALUES
  ('daily_cutoff_time', '"20:00"'),
  ('max_stops_per_batch', '25'),
  ('min_stops_per_batch', '2'),
  ('dbscan_eps_km', '3.0'),
  ('dbscan_min_samples', '2'),
  ('max_failed_attempts', '3'),
  ('intraday_max_delay_minutes', '30'),
  ('daily_capacity_limit', '150'),
  ('default_delivery_window_minutes', '60'),
  ('delivery_fee_php', '100'),
  ('rider_commission_php', '50'),
  ('ai_prophet_enabled', 'false'),
  ('ai_xgboost_enabled', 'false'),
  ('ai_data_collection_count', '0')
ON CONFLICT (key) DO NOTHING;
