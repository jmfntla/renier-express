-- Resync reference_code_counters with the codes already issued.
--
-- Intra-day bookings used to number themselves with COUNT(*) + 1 over the
-- day's orders and never touched the counter, so a day that mixed intra-day
-- and regular bookings can hold codes above that day's next_value. The next
-- regular booking to reach such a number hit orders_reference_code_key and
-- rolled back -- including its counter bump -- so every later regular booking
-- that day failed on the same number. Both paths now share the counter; this
-- moves each day's counter past the highest suffix already in use.
--
-- The date comes from the code itself rather than created_at: the counter is
-- keyed by the token embedded in the code, and that token is what collides.
-- Codes outside the RE-YYYYMMDD-NNNN shape (seed and test fixtures) are
-- ignored. GREATEST keeps any counter that is already ahead.

INSERT INTO reference_code_counters (date_key, next_value)
SELECT
  substring(reference_code FROM 4 FOR 8),
  MAX(substring(reference_code FROM 13)::int)
FROM orders
WHERE reference_code ~ '^RE-[0-9]{8}-[0-9]{4,9}$'
GROUP BY 1
ON CONFLICT (date_key) DO UPDATE
  SET next_value = GREATEST(
    reference_code_counters.next_value,
    EXCLUDED.next_value
  );
