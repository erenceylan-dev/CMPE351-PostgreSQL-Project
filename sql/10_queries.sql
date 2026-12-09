-- ============================================
-- CMPE 351 - PostgreSQL Database Project
-- Scenario S4 - Event Ticketing
-- Ladin Tickets
-- Milestone 2 - Required SQL Queries
-- Queries 01-10
-- ============================================

\set ON_ERROR_STOP on

BEGIN TRANSACTION READ ONLY;

SET search_path TO ticket, public;

-- ============================================
-- Q01 - Event performances, ticket sales
-- and ticket revenue
-- ============================================

\echo 'Q01 - Event Sales Summary'

SELECT
    e.event_id,
    e.title,
    e.event_type,
    COUNT(DISTINCT p.performance_id) AS performance_count,
    COUNT(bl.line_no) AS tickets_sold,
    COALESCE(SUM(bl.ticket_price), 0) AS ticket_revenue
FROM event e
LEFT JOIN performance p
    ON p.event_id = e.event_id
LEFT JOIN booking b
    ON b.performance_id = p.performance_id
    AND b.status IN ('CONFIRMED', 'CHECKED_IN')
LEFT JOIN booking_line bl
    ON bl.booking_id = b.booking_id
GROUP BY e.event_id, e.title, e.event_type
ORDER BY ticket_revenue DESC, e.event_id;


-- ============================================
-- Q02 - Performances with less than 10 percent
-- remaining capacity
-- ============================================

\echo 'Q02 - Almost Sold-Out Performances'

SELECT
    p.performance_id,
    e.title AS event_title,
    p.start_time,
    v.name AS venue_name,
    v.city,
    h.name AS hall_name,
    o.name AS organizer_name,
    COUNT(s.seat_id) AS hall_capacity,
    p.seats_remaining,
    ROUND(
        100.0 * p.seats_remaining /
        NULLIF(COUNT(s.seat_id), 0),
        2
    ) AS remaining_percentage
FROM performance p
JOIN event e
    ON e.event_id = p.event_id
JOIN organizer o
    ON o.organizer_id = e.organizer_id
JOIN hall h
    ON h.hall_id = p.hall_id
JOIN venue v
    ON v.venue_id = h.venue_id
JOIN section sec
    ON sec.hall_id = h.hall_id
JOIN seat s
    ON s.section_id = sec.section_id
GROUP BY
    p.performance_id,
    e.title,
    p.start_time,
    v.name,
    v.city,
    h.name,
    o.name,
    p.seats_remaining
HAVING
    p.seats_remaining < COUNT(s.seat_id) * 0.10
ORDER BY remaining_percentage, p.performance_id;


-- ============================================
-- Q03 - Customers without confirmed bookings
-- Approach A: LEFT JOIN and IS NULL
-- ============================================

\echo 'Q03A - Customers Without Confirmed Bookings - LEFT JOIN'

SELECT
    c.customer_id,
    c.full_name,
    c.email,
    c.city
FROM customer c
LEFT JOIN booking b
    ON b.customer_id = c.customer_id
    AND (
        b.confirmed_at IS NOT NULL
        OR b.status IN ('CONFIRMED', 'CHECKED_IN')
    )
WHERE b.booking_id IS NULL
ORDER BY c.customer_id;


-- Approach B: NOT EXISTS

\echo 'Q03B - Customers Without Confirmed Bookings - NOT EXISTS'

SELECT
    c.customer_id,
    c.full_name,
    c.email,
    c.city
FROM customer c
WHERE NOT EXISTS (
    SELECT 1
    FROM booking b
    WHERE b.customer_id = c.customer_id
      AND (
          b.confirmed_at IS NOT NULL
          OR b.status IN ('CONFIRMED', 'CHECKED_IN')
      )
)
ORDER BY c.customer_id;


-- ============================================
-- Q04 - Monthly sales statistics for 2026
-- Payments and refunds are aggregated separately
-- to prevent duplicate financial totals.
-- ============================================

\echo 'Q04 - Monthly Sales Statistics'

WITH months AS (
    SELECT generate_series(
        TIMESTAMP '2026-01-01',
        TIMESTAMP '2026-12-01',
        INTERVAL '1 month'
    ) AS month_start
),
monthly_bookings AS (
    SELECT
        DATE_TRUNC('month', confirmed_at) AS month_start,
        COUNT(*) AS confirmed_bookings,
        SUM(total_amount) AS booking_value,
        ROUND(AVG(total_amount), 2) AS average_booking_value
    FROM booking
    WHERE status IN ('CONFIRMED', 'CHECKED_IN')
      AND confirmed_at >= TIMESTAMP '2026-01-01'
      AND confirmed_at < TIMESTAMP '2027-01-01'
    GROUP BY DATE_TRUNC('month', confirmed_at)
),
monthly_payments AS (
    SELECT
        DATE_TRUNC('month', paid_at) AS month_start,
        SUM(amount) AS total_payments
    FROM payment
    WHERE paid_at >= TIMESTAMP '2026-01-01'
      AND paid_at < TIMESTAMP '2027-01-01'
    GROUP BY DATE_TRUNC('month', paid_at)
),
monthly_refunds AS (
    SELECT
        DATE_TRUNC('month', refunded_at) AS month_start,
        SUM(amount) AS total_refunds
    FROM refund
    WHERE refunded_at >= TIMESTAMP '2026-01-01'
      AND refunded_at < TIMESTAMP '2027-01-01'
    GROUP BY DATE_TRUNC('month', refunded_at)
)
SELECT
    TO_CHAR(m.month_start, 'YYYY-MM') AS sales_month,
    COALESCE(mb.confirmed_bookings, 0) AS confirmed_bookings,
    COALESCE(mb.booking_value, 0) AS confirmed_booking_value,
    COALESCE(mp.total_payments, 0) AS total_payments,
    COALESCE(mr.total_refunds, 0) AS total_refunds,
    COALESCE(mp.total_payments, 0)
        - COALESCE(mr.total_refunds, 0) AS net_sales,
    COALESCE(mb.average_booking_value, 0) AS average_booking_value
FROM months m
LEFT JOIN monthly_bookings mb
    ON mb.month_start = m.month_start
LEFT JOIN monthly_payments mp
    ON mp.month_start = m.month_start
LEFT JOIN monthly_refunds mr
    ON mr.month_start = m.month_start
ORDER BY m.month_start;


-- ============================================
-- Q05 - Top three events by tickets sold
-- in each city
-- ============================================

\echo 'Q05 - Top Three Events Per City'

WITH city_event_sales AS (
    SELECT
        v.city,
        e.event_id,
        e.title,
        COUNT(bl.line_no) AS tickets_sold
    FROM event e
    JOIN performance p
        ON p.event_id = e.event_id
    JOIN hall h
        ON h.hall_id = p.hall_id
    JOIN venue v
        ON v.venue_id = h.venue_id
    JOIN booking b
        ON b.performance_id = p.performance_id
    JOIN booking_line bl
        ON bl.booking_id = b.booking_id
    WHERE b.status IN ('CONFIRMED', 'CHECKED_IN')
    GROUP BY v.city, e.event_id, e.title
),
ranked_events AS (
    SELECT
        *,
        ROW_NUMBER() OVER (
            PARTITION BY city
            ORDER BY tickets_sold DESC, event_id
        ) AS city_rank
    FROM city_event_sales
)
SELECT
    city,
    city_rank,
    event_id,
    title,
    tickets_sold
FROM ranked_events
WHERE city_rank <= 3
ORDER BY city, city_rank;


-- ============================================
-- Q06 - Box-office clerks with above-average
-- total sales
-- ============================================

\echo 'Q06 - Above-Average Box Office Clerks'

WITH clerks AS (
    SELECT staff_id, full_name
    FROM staff
    WHERE UPPER(
        REGEXP_REPLACE(staff_role, '[ -]+', '_', 'g')
    ) IN (
        'BOX_OFFICE_CLERK',
        'BOX_OFFICE',
        'CLERK'
    )
),
clerk_sales AS (
    SELECT
        c.staff_id,
        c.full_name,
        COUNT(b.booking_id) AS booking_count,
        COALESCE(SUM(b.total_amount), 0) AS total_sales
    FROM clerks c
    LEFT JOIN booking b
        ON b.staff_id = c.staff_id
        AND b.channel = 'BOX_OFFICE'
        AND b.status IN ('CONFIRMED', 'CHECKED_IN')
    GROUP BY c.staff_id, c.full_name
)
SELECT
    staff_id,
    full_name,
    booking_count,
    total_sales,
    ROUND(
        (SELECT AVG(total_sales) FROM clerk_sales),
        2
    ) AS average_clerk_sales
FROM clerk_sales
GROUP BY staff_id, full_name, booking_count, total_sales
HAVING total_sales > (
    SELECT AVG(total_sales)
    FROM clerk_sales
)
ORDER BY total_sales DESC, staff_id;


-- ============================================
-- Q07 - Events without ticket sales during
-- the final 90 days of the sales dataset
-- ============================================

\echo 'Q07 - Events Without Recent Ticket Sales'

WITH reference_date AS (
    SELECT MAX(confirmed_at) AS last_sale_date
    FROM booking
    WHERE status IN ('CONFIRMED', 'CHECKED_IN')
)
SELECT
    e.event_id,
    e.title,
    e.event_type,
    rd.last_sale_date - INTERVAL '90 days' AS period_start,
    rd.last_sale_date AS period_end
FROM event e
CROSS JOIN reference_date rd
WHERE NOT EXISTS (
    SELECT 1
    FROM performance p
    JOIN booking b
        ON b.performance_id = p.performance_id
    JOIN booking_line bl
        ON bl.booking_id = b.booking_id
    WHERE p.event_id = e.event_id
      AND b.status IN ('CONFIRMED', 'CHECKED_IN')
      AND b.confirmed_at >=
          rd.last_sale_date - INTERVAL '90 days'
      AND b.confirmed_at <= rd.last_sale_date
)
ORDER BY e.event_id;


-- ============================================
-- Q08 - Booking total consistency verification
-- Formula:
-- (Ticket subtotal - discount + service fees)
-- * 1.20 VAT multiplier
-- Service fee: 10 TRY per ticket
-- ============================================

\echo 'Q08 - Incorrect Booking Totals'

WITH line_totals AS (
    SELECT
        booking_id,
        COUNT(*) AS ticket_count,
        SUM(ticket_price) AS ticket_subtotal
    FROM booking_line
    GROUP BY booking_id
),
calculated_totals AS (
    SELECT
        b.booking_id,
        b.total_amount AS stored_total,
        COALESCE(lt.ticket_count, 0) AS ticket_count,
        COALESCE(lt.ticket_subtotal, 0) AS ticket_subtotal,
        COALESCE(pr.discount_amount, 0) AS discount_amount,
        COALESCE(lt.ticket_count, 0) * 10 AS service_fee,
        ROUND(
            (
                COALESCE(lt.ticket_subtotal, 0)
                - COALESCE(pr.discount_amount, 0)
                + COALESCE(lt.ticket_count, 0) * 10
            ) * 1.20,
            2
        ) AS calculated_total
    FROM booking b
    LEFT JOIN line_totals lt
        ON lt.booking_id = b.booking_id
    LEFT JOIN promo_redemption pr
        ON pr.booking_id = b.booking_id
)
SELECT
    *,
    stored_total - calculated_total AS difference
FROM calculated_totals
WHERE stored_total <> calculated_total
ORDER BY booking_id;


-- ============================================
-- Q09 - December 2026 sold-seat sections
-- and usher coverage shortages
-- ============================================

\echo 'Q09 - December Usher Coverage'

WITH sold_sections AS (
    SELECT
        ss.performance_id,
        s.section_id,
        COUNT(*) AS sold_seats
    FROM seat_status ss
    JOIN seat s
        ON s.seat_id = ss.seat_id
    WHERE ss.status = 'SOLD'
    GROUP BY ss.performance_id, s.section_id
),
assigned_sections AS (
    SELECT
        performance_id,
        section_id,
        COUNT(*) AS assigned_ushers
    FROM usher_assignment
    GROUP BY performance_id, section_id
)
SELECT
    p.performance_id,
    e.title AS event_title,
    p.start_time,
    v.city,
    h.name AS hall_name,
    sec.name AS section_name,
    ss.sold_seats,
    COALESCE(ua.assigned_ushers, 0) AS assigned_ushers,
    CASE
        WHEN ua.assigned_ushers IS NULL
            THEN 'SHORTAGE'
        ELSE 'COVERED'
    END AS coverage_status
FROM sold_sections ss
JOIN performance p
    ON p.performance_id = ss.performance_id
JOIN event e
    ON e.event_id = p.event_id
JOIN hall h
    ON h.hall_id = p.hall_id
JOIN venue v
    ON v.venue_id = h.venue_id
JOIN section sec
    ON sec.section_id = ss.section_id
LEFT JOIN assigned_sections ua
    ON ua.performance_id = ss.performance_id
    AND ua.section_id = ss.section_id
WHERE p.start_time >= TIMESTAMP '2026-12-01'
  AND p.start_time < TIMESTAMP '2027-01-01'
ORDER BY
    p.start_time,
    p.performance_id,
    sec.section_id;


-- ============================================
-- Q10 - Cheapest ticket price for each event
-- and category compared with its premiere
-- ============================================

\echo 'Q10 - Minimum Prices vs Premiere Prices'

WITH ranked_performances AS (
    SELECT
        performance_id,
        event_id,
        start_time,
        ROW_NUMBER() OVER (
            PARTITION BY event_id
            ORDER BY start_time, performance_id
        ) AS performance_rank
    FROM performance
),
minimum_prices AS (
    SELECT
        p.event_id,
        pl.category_id,
        MIN(pl.price) AS minimum_price
    FROM performance p
    JOIN price_list pl
        ON pl.performance_id = p.performance_id
    GROUP BY p.event_id, pl.category_id
),
premiere_prices AS (
    SELECT
        rp.event_id,
        rp.start_time AS premiere_date,
        pl.category_id,
        pl.price AS premiere_price
    FROM ranked_performances rp
    JOIN price_list pl
        ON pl.performance_id = rp.performance_id
    WHERE rp.performance_rank = 1
)
SELECT
    e.event_id,
    e.title,
    tc.category_code,
    pp.premiere_date,
    pp.premiere_price,
    mp.minimum_price,
    pp.premiere_price - mp.minimum_price AS price_difference
FROM minimum_prices mp
JOIN event e
    ON e.event_id = mp.event_id
JOIN ticket_category tc
    ON tc.category_id = mp.category_id
LEFT JOIN premiere_prices pp
    ON pp.event_id = mp.event_id
    AND pp.category_id = mp.category_id
ORDER BY e.event_id, tc.category_code;


COMMIT;

\echo 'SUCCESS: SQL Queries 01-10 executed.'