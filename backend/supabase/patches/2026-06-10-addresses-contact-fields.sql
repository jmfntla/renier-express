-- Add contact info and address type to saved addresses.
-- personName / contactNumber are used to pre-fill the booking form sender/recipient fields.
-- addressType separates "pickup locations" (sender) from "recipients" in the mobile address book.
ALTER TABLE addresses ADD COLUMN IF NOT EXISTS person_name text;
ALTER TABLE addresses ADD COLUMN IF NOT EXISTS contact_number text;
ALTER TABLE addresses ADD COLUMN IF NOT EXISTS address_type text
  CHECK (address_type IN ('sender', 'recipient'));
