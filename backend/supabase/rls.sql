ALTER TABLE profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE addresses ENABLE ROW LEVEL SECURITY;
ALTER TABLE invite_links ENABLE ROW LEVEL SECURITY;
ALTER TABLE rider_profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE order_status_history ENABLE ROW LEVEL SECURITY;
ALTER TABLE stops ENABLE ROW LEVEL SECURITY;
ALTER TABLE batches ENABLE ROW LEVEL SECURITY;
ALTER TABLE proof_of_delivery ENABLE ROW LEVEL SECURITY;
ALTER TABLE rider_locations ENABLE ROW LEVEL SECURITY;
ALTER TABLE notifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE device_tokens ENABLE ROW LEVEL SECURITY;
ALTER TABLE system_config ENABLE ROW LEVEL SECURITY;
ALTER TABLE ai_training_data ENABLE ROW LEVEL SECURITY;

CREATE POLICY profiles_self_read ON profiles
  FOR SELECT USING (auth.uid() = auth_id);

CREATE POLICY profiles_admin_read ON profiles
  FOR SELECT USING (
    EXISTS (SELECT 1 FROM profiles p WHERE p.auth_id = auth.uid() AND p.role = 'admin')
  );

CREATE POLICY orders_sender_read ON orders
  FOR SELECT USING (
    sender_id = (SELECT id FROM profiles p WHERE p.auth_id = auth.uid())
  );

CREATE POLICY orders_admin_all ON orders
  FOR ALL USING (
    EXISTS (SELECT 1 FROM profiles p WHERE p.auth_id = auth.uid() AND p.role = 'admin')
  );

CREATE POLICY notifications_self ON notifications
  FOR SELECT USING (
    recipient_id = (SELECT id FROM profiles p WHERE p.auth_id = auth.uid())
  );
