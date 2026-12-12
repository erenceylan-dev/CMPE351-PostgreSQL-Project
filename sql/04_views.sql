-- CMPE 351 - S4 Event Ticketing - required M2 views
\set ON_ERROR_STOP on
BEGIN;
SET search_path TO ticket, public;

-- One row per performance. Capacity comes from the hall inventory,
-- not from booking rows. The flag uses SOLD, not held or blocked seats.
CREATE OR REPLACE VIEW ticket.v_seat_availability AS
WITH hall_capacity AS (
    SELECT sec.hall_id, COUNT(s.seat_id) AS capacity
    FROM section sec JOIN seat s ON s.section_id = sec.section_id
    GROUP BY sec.hall_id
), counts AS (
    SELECT performance_id,
        COUNT(*) FILTER (WHERE status = 'HELD') AS held,
        COUNT(*) FILTER (WHERE status = 'SOLD') AS sold,
        COUNT(*) FILTER (WHERE status = 'BLOCKED') AS blocked,
        COUNT(*) FILTER (WHERE status = 'AVAILABLE') AS available
    FROM seat_status GROUP BY performance_id
)
SELECT p.performance_id, p.event_id, e.title AS event_title,
    p.hall_id, p.start_time,
    COALESCE(hc.capacity,0) AS capacity,
    COALESCE(c.held,0) AS held, COALESCE(c.sold,0) AS sold,
    COALESCE(c.blocked,0) AS blocked, COALESCE(c.available,0) AS available,
    COALESCE(hc.capacity,0) > 0 AND
      10 * COALESCE(c.sold,0) >= 9 * COALESCE(hc.capacity,0) AS almost_sold_out
FROM performance p JOIN event e ON e.event_id = p.event_id
LEFT JOIN hall_capacity hc ON hc.hall_id = p.hall_id
LEFT JOIN counts c ON c.performance_id = p.performance_id;

-- A single base relation and a correlated filter keep this view updatable.
-- Timestamp columns are local Turkey time. The catalog does not exclude
-- expired-by-clock HELD rows until their stored status changes.
CREATE OR REPLACE VIEW ticket.v_open_bookings AS
SELECT b.booking_id, b.customer_id, b.performance_id, b.staff_id,
    b.channel, b.status, b.held_at, b.confirmed_at, b.total_amount
FROM booking b
WHERE b.status IN ('HELD', 'CONFIRMED')
  AND EXISTS (
    SELECT 1 FROM performance p
    WHERE p.performance_id = b.performance_id
      AND p.start_time > (CURRENT_TIMESTAMP AT TIME ZONE 'Europe/Istanbul')
  )
WITH CASCADED CHECK OPTION;

-- Calendar months in 2026, plus any other months represented in the data.
-- Same accounting convention as Q04: payment date minus refund date;
-- confirmed-booking counts and values use confirmation date.
CREATE OR REPLACE VIEW ticket.v_monthly_sales AS
WITH mb AS (
    SELECT date_trunc('month',confirmed_at)::date AS month_start,
      COUNT(*) AS confirmed_bookings, SUM(total_amount) AS booking_value,
      ROUND(AVG(total_amount),2) AS average_booking_value
    FROM booking
    WHERE status IN ('CONFIRMED','CHECKED_IN') AND confirmed_at IS NOT NULL
    GROUP BY 1
), mp AS (
    SELECT date_trunc('month',paid_at)::date AS month_start,
      SUM(amount) AS total_payments FROM payment GROUP BY 1
), mr AS (
    SELECT date_trunc('month',refunded_at)::date AS month_start,
      SUM(amount) AS total_refunds FROM refund GROUP BY 1
), months AS (
    SELECT generate_series(TIMESTAMP '2026-01-01',TIMESTAMP '2026-12-01',INTERVAL '1 month')::date AS month_start
    UNION SELECT month_start FROM mb
    UNION SELECT month_start FROM mp
    UNION SELECT month_start FROM mr
)
SELECT m.month_start, to_char(m.month_start,'YYYY-MM') AS sales_month,
    COALESCE(mb.confirmed_bookings,0) AS confirmed_bookings,
    COALESCE(mb.booking_value,0) AS confirmed_booking_value,
    COALESCE(mp.total_payments,0) AS total_payments,
    COALESCE(mr.total_refunds,0) AS total_refunds,
    COALESCE(mp.total_payments,0)-COALESCE(mr.total_refunds,0) AS net_sales,
    COALESCE(mb.average_booking_value,0) AS average_booking_value
FROM months m LEFT JOIN mb USING (month_start)
LEFT JOIN mp USING (month_start) LEFT JOIN mr USING (month_start);

-- Separate aggregates prevent payment x refund fan-out. Outstanding is
-- the accounting difference from net receipts; not a collection demand
-- for a cancelled or expired booking.
CREATE OR REPLACE VIEW ticket.v_booking_balance AS
WITH pp AS (SELECT booking_id, SUM(amount) AS paid FROM payment GROUP BY booking_id),
     rr AS (SELECT booking_id, SUM(amount) AS refunded FROM refund GROUP BY booking_id)
SELECT b.booking_id, b.status, b.total_amount,
    COALESCE(pp.paid,0) AS paid, COALESCE(rr.refunded,0) AS refunded,
    b.total_amount-COALESCE(pp.paid,0)+COALESCE(rr.refunded,0) AS outstanding
FROM booking b LEFT JOIN pp USING (booking_id) LEFT JOIN rr USING (booking_id);

-- BR12: explicit safe projection. Role grants are a Final milestone task.
CREATE OR REPLACE VIEW ticket.v_organizer_directory AS
SELECT organizer_id, name, email, phone FROM organizer;
COMMIT;
\echo 'SUCCESS: Five S4 views created.'
