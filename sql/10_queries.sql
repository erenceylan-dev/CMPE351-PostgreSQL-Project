-- ============================================
-- CMPE 351 - PostgreSQL Database Project
-- Scenario S4 - Event Ticketing
-- Ladin Tickets
-- Milestone 2 - Required SQL Queries
-- Queries 01-20
-- ============================================

\set ON_ERROR_STOP on

BEGIN TRANSACTION READ ONLY;

SET search_path TO ticket, public;

-- ============================================
-- Q01 - Event performances, ticket sales
-- and ticket revenue
-- ============================================

-- Expected rows on the updated seed: 40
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

-- Expected rows on the updated seed: 3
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

-- Expected rows on the updated seed: 20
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

-- Expected rows on the updated seed: 20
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

-- Expected rows on the updated seed: 12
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

-- Expected rows on the updated seed: 18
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

-- Expected rows on the updated seed: 2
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

-- Expected rows on the updated seed: 20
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

-- Expected rows on the updated seed: 0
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
-- Q09 - December performances with usher shortages
-- Compare sold-seat section counts with the
-- number of sections assigned an usher.
-- Return only performances with a shortage.
-- ============================================

-- Expected rows on the updated seed: 0
\echo 'Q09 - December Usher Shortages'

WITH sold_section_counts AS (
    SELECT
        ss.performance_id,
        COUNT(DISTINCT s.section_id) AS sold_sections
    FROM seat_status ss
    JOIN seat s
        ON s.seat_id = ss.seat_id
    WHERE ss.status = 'SOLD'
    GROUP BY ss.performance_id
),
usher_section_counts AS (
    SELECT
        performance_id,
        COUNT(DISTINCT section_id) AS assigned_sections
    FROM usher_assignment
    GROUP BY performance_id
)
SELECT
    p.performance_id,
    e.title AS event_title,
    p.start_time,
    v.name AS venue_name,
    v.city,
    h.name AS hall_name,
    COALESCE(sc.sold_sections, 0) AS sold_sections,
    COALESCE(uc.assigned_sections, 0) AS assigned_sections,
    COALESCE(sc.sold_sections, 0)
        - COALESCE(uc.assigned_sections, 0)
        AS section_shortage
FROM performance p
JOIN event e
    ON e.event_id = p.event_id
JOIN hall h
    ON h.hall_id = p.hall_id
JOIN venue v
    ON v.venue_id = h.venue_id
LEFT JOIN sold_section_counts sc
    ON sc.performance_id = p.performance_id
LEFT JOIN usher_section_counts uc
    ON uc.performance_id = p.performance_id
WHERE p.start_time >= TIMESTAMP '2026-12-01'
  AND p.start_time < TIMESTAMP '2027-01-01'
  AND COALESCE(sc.sold_sections, 0)
      > COALESCE(uc.assigned_sections, 0)
ORDER BY section_shortage DESC,
         p.start_time,
         p.performance_id;


-- ============================================
-- Q10 - Cheapest ticket price for each event
-- and category compared with its premiere
-- ============================================

-- Expected rows on the updated seed: 160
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





-- ============================================
-- Q11 - Staff, supervisors and venue headcount
-- List staff members with their supervisors,
-- assigned venues and total venue staff.
-- ============================================

-- Expected rows on the updated seed: 30
\echo 'Q11 - Staff and Supervisors'

WITH venue_headcount AS (
    SELECT
        venue_id,
        COUNT(*) AS staff_count
    FROM staff
    WHERE venue_id IS NOT NULL
    GROUP BY venue_id
)
SELECT
    s.staff_id,
    s.full_name AS staff_name,
    s.staff_role,
    sup.full_name AS supervisor_name,
    v.name AS venue_name,
    v.city,
    COALESCE(vh.staff_count, 0) AS venue_staff_count
FROM staff s
LEFT JOIN staff sup
    ON sup.staff_id = s.supervisor_id
LEFT JOIN venue v
    ON v.venue_id = s.venue_id
LEFT JOIN venue_headcount vh
    ON vh.venue_id = s.venue_id
ORDER BY v.city, s.staff_id;


-- ============================================
-- Q12 - Promotional codes with more than
-- 80 percent of redemption capacity used
-- ============================================

-- Expected rows on the updated seed: 10
\echo 'Q12 - High Utilization Promotional Codes'

SELECT
    pc.promo_code_id,
    pc.code,
    pc.discount_percent,
    pc.max_redemptions,
    COUNT(pr.booking_id) AS used_redemptions,
    pc.max_redemptions
        - COUNT(pr.booking_id) AS remaining_redemptions,
    ROUND(
        100.0 * COUNT(pr.booking_id)
        / NULLIF(pc.max_redemptions, 0),
        2
    ) AS utilization_percentage
FROM promo_code pc
LEFT JOIN promo_redemption pr
    ON pr.promo_code_id = pc.promo_code_id
GROUP BY
    pc.promo_code_id,
    pc.code,
    pc.discount_percent,
    pc.max_redemptions
HAVING COUNT(pr.booking_id)
    > pc.max_redemptions * 0.80
ORDER BY utilization_percentage DESC, pc.code;


-- ============================================
-- Q13 - Average booking lead time by event
-- type and performance quarter
-- ============================================

-- Expected rows on the updated seed: 12
\echo 'Q13 - Average Booking Lead Time'

SELECT
    e.event_type,
    EXTRACT(YEAR FROM p.start_time)::INTEGER
        AS performance_year,
    EXTRACT(QUARTER FROM p.start_time)::INTEGER
        AS performance_quarter,
    COUNT(b.booking_id) AS booking_count,
    ROUND(
        AVG(
            EXTRACT(
                EPOCH FROM (p.start_time - b.held_at)
            ) / 86400
        ),
        2
    ) AS average_lead_days
FROM booking b
JOIN performance p
    ON p.performance_id = b.performance_id
JOIN event e
    ON e.event_id = p.event_id
WHERE b.status IN ('CONFIRMED', 'CHECKED_IN')
  AND p.start_time >= TIMESTAMP '2026-01-01'
  AND p.start_time < TIMESTAMP '2027-01-01'
GROUP BY
    e.event_type,
    EXTRACT(YEAR FROM p.start_time),
    EXTRACT(QUARTER FROM p.start_time)
ORDER BY performance_quarter, e.event_type;


-- ============================================
-- Q14 - Ushers assigned to every section
-- of a given hall.
-- Relational division using double NOT EXISTS.
-- Hall ID 1 is the selected demonstration hall.
-- ============================================

-- Expected rows on the updated seed: 0
\echo 'Q14 - Complete Coverage of a Given Hall'

WITH selected_hall AS (
    SELECT hall_id
    FROM hall
    WHERE hall_id = 1
)
SELECT
    st.staff_id,
    st.full_name AS usher_name,
    h.hall_id,
    h.name AS hall_name,
    v.name AS venue_name,
    v.city
FROM staff st
CROSS JOIN selected_hall sh
JOIN hall h
    ON h.hall_id = sh.hall_id
JOIN venue v
    ON v.venue_id = h.venue_id
WHERE st.staff_role = 'USHER'
  AND EXISTS (
      SELECT 1
      FROM section sec
      WHERE sec.hall_id = h.hall_id
  )
  AND NOT EXISTS (
      SELECT 1
      FROM section sec
      WHERE sec.hall_id = h.hall_id
        AND NOT EXISTS (
            SELECT 1
            FROM usher_assignment ua
            JOIN performance p
                ON p.performance_id = ua.performance_id
            WHERE ua.staff_id = st.staff_id
              AND ua.section_id = sec.section_id
              AND p.hall_id = h.hall_id
        )
  )
ORDER BY st.staff_id;


-- ============================================
-- Q15A - Cities with customers but no venues
-- ============================================

-- Expected rows on the updated seed: 2
\echo 'Q15A - Customer Cities Without Venues'

SELECT city
FROM customer

EXCEPT

SELECT city
FROM venue

ORDER BY city;


-- ============================================
-- Q15B - Cities with both customers and venues
-- ============================================

-- Expected rows on the updated seed: 6
\echo 'Q15B - Cities With Customers and Venues'

SELECT city
FROM customer

INTERSECT

SELECT city
FROM venue

ORDER BY city;


-- ============================================
-- Q16 - Ticket revenue per venue and hall
-- Include venue subtotals and grand total
-- ============================================

-- Expected rows on the updated seed: 19
\echo 'Q16 - Venue and Hall Revenue Rollup'

WITH hall_revenue AS (
    SELECT
        p.hall_id,
        COUNT(bl.line_no) AS tickets_sold,
        SUM(bl.ticket_price) AS ticket_revenue
    FROM performance p
    JOIN booking b
        ON b.performance_id = p.performance_id
    JOIN booking_line bl
        ON bl.booking_id = b.booking_id
    WHERE b.status IN ('CONFIRMED', 'CHECKED_IN')
    GROUP BY p.hall_id
)
SELECT
    CASE
        WHEN GROUPING(v.venue_id) = 1
        THEN 'ALL VENUES'
        ELSE v.name
    END AS venue_name,
    CASE
        WHEN GROUPING(h.hall_id) = 1
        THEN 'ALL HALLS'
        ELSE h.name
    END AS hall_name,
    COALESCE(SUM(hr.tickets_sold), 0) AS tickets_sold,
    COALESCE(SUM(hr.ticket_revenue), 0)
        AS ticket_revenue,
    CASE
        WHEN GROUPING(v.venue_id) = 1
        THEN 'GRAND TOTAL'
        WHEN GROUPING(h.hall_id) = 1
        THEN 'VENUE SUBTOTAL'
        ELSE 'HALL DETAIL'
    END AS aggregation_level
FROM venue v
JOIN hall h
    ON h.venue_id = v.venue_id
LEFT JOIN hall_revenue hr
    ON hr.hall_id = h.hall_id
GROUP BY ROLLUP(
    (v.venue_id, v.name),
    (h.hall_id, h.name)
)
ORDER BY
    GROUPING(v.venue_id),
    v.venue_id,
    GROUPING(h.hall_id),
    h.hall_id;


-- ============================================
-- Q17 - Percentage of tickets sold during
-- the final seven days before performances
-- Grouped by performance month
-- ============================================

-- Expected rows on the updated seed: 12
\echo 'Q17 - Last-Minute Ticket Sales'

WITH months AS (
    SELECT generate_series(
        TIMESTAMP '2026-01-01',
        TIMESTAMP '2026-12-01',
        INTERVAL '1 month'
    ) AS month_start
),
monthly_sales AS (
    SELECT
        DATE_TRUNC('month', p.start_time) AS month_start,
        COUNT(bl.line_no) AS total_tickets,
        COUNT(bl.line_no) FILTER (
            WHERE b.confirmed_at >=
                p.start_time - INTERVAL '7 days'
              AND b.confirmed_at < p.start_time
        ) AS last_minute_tickets
    FROM performance p
    JOIN booking b
        ON b.performance_id = p.performance_id
    JOIN booking_line bl
        ON bl.booking_id = b.booking_id
    WHERE b.status IN ('CONFIRMED', 'CHECKED_IN')
      AND p.start_time >= TIMESTAMP '2026-01-01'
      AND p.start_time < TIMESTAMP '2027-01-01'
    GROUP BY DATE_TRUNC('month', p.start_time)
)
SELECT
    TO_CHAR(m.month_start, 'YYYY-MM') AS performance_month,
    COALESCE(ms.total_tickets, 0) AS total_tickets,
    COALESCE(ms.last_minute_tickets, 0)
        AS last_minute_tickets,
    ROUND(
        100.0 * COALESCE(ms.last_minute_tickets, 0)
        / NULLIF(ms.total_tickets, 0),
        2
    ) AS last_minute_percentage
FROM months m
LEFT JOIN monthly_sales ms
    ON ms.month_start = m.month_start
ORDER BY m.month_start;


-- ============================================
-- Q18 - ABC classification of events
-- Based on cumulative ticket revenue in 2026
-- A: First 80 percent
-- B: Next 15 percent
-- C: Remaining 5 percent
-- ============================================

-- Expected rows on the updated seed: 40
\echo 'Q18 - ABC Event Revenue Classification'

WITH event_revenue AS (
    SELECT
        e.event_id,
        e.title,
        COALESCE(SUM(bl.ticket_price), 0)
            AS ticket_revenue
    FROM event e
    LEFT JOIN performance p
        ON p.event_id = e.event_id
    LEFT JOIN booking b
        ON b.performance_id = p.performance_id
        AND b.status IN ('CONFIRMED', 'CHECKED_IN')
        AND b.confirmed_at >= TIMESTAMP '2026-01-01'
        AND b.confirmed_at < TIMESTAMP '2027-01-01'
    LEFT JOIN booking_line bl
        ON bl.booking_id = b.booking_id
    GROUP BY e.event_id, e.title
),
cumulative_revenue AS (
    SELECT
        *,
        SUM(ticket_revenue) OVER ()
            AS total_revenue,
        SUM(ticket_revenue) OVER (
            ORDER BY ticket_revenue DESC, event_id
            ROWS BETWEEN UNBOUNDED PRECEDING
                AND CURRENT ROW
        ) AS running_revenue
    FROM event_revenue
)
SELECT
    event_id,
    title,
    ticket_revenue,
    ROUND(
        100.0 * ticket_revenue
        / NULLIF(total_revenue, 0),
        2
    ) AS revenue_percentage,
    ROUND(
        100.0 * running_revenue
        / NULLIF(total_revenue, 0),
        2
    ) AS cumulative_percentage,
    CASE
        WHEN total_revenue = 0 THEN 'C'
        WHEN (running_revenue - ticket_revenue)
            < total_revenue * 0.80 THEN 'A'
        WHEN (running_revenue - ticket_revenue)
            < total_revenue * 0.95 THEN 'B'
        ELSE 'C'
    END AS abc_class
FROM cumulative_revenue
ORDER BY ticket_revenue DESC, event_id;


-- ============================================
-- Q19 - Historical running seat availability
-- Use the earliest scheduled performance
-- Initial availability is zero before history
-- ============================================

-- Expected rows on the updated seed: 673
\echo 'Q19 - Running Seat Availability History'

WITH selected_performance AS (
    SELECT performance_id
    FROM performance
    ORDER BY start_time, performance_id
    LIMIT 1
),
status_changes AS (
    SELECT
        ssh.history_id,
        ssh.performance_id,
        ssh.seat_id,
        ssh.changed_at,
        ssh.old_status,
        ssh.new_status,
        (
            CASE WHEN ssh.new_status = 'AVAILABLE'
                 THEN 1 ELSE 0 END
            -
            CASE WHEN ssh.old_status = 'AVAILABLE'
                 THEN 1 ELSE 0 END
        ) AS availability_change
    FROM seat_status_history ssh
    JOIN selected_performance sp
        ON sp.performance_id = ssh.performance_id
)
SELECT
    history_id,
    performance_id,
    seat_id,
    changed_at,
    old_status,
    new_status,
    availability_change,
    SUM(availability_change) OVER (
        ORDER BY changed_at, history_id
        ROWS BETWEEN UNBOUNDED PRECEDING
            AND CURRENT ROW
    ) AS running_available_seats
FROM status_changes
ORDER BY changed_at, history_id;


-- ============================================
-- Q20 - Late ticket check-ins
-- Calculate late minutes and each customer's
-- total number of late ticket check-ins
-- ============================================

-- Expected rows on the updated seed: 300
\echo 'Q20 - Late Check-In Analysis'

WITH late_check_ins AS (
    SELECT
        c.customer_id,
        c.full_name,
        b.booking_id,
        ci.line_no,
        e.title AS event_title,
        p.performance_id,
        p.start_time,
        ci.checked_in_at,
        ROUND(
            EXTRACT(
                EPOCH FROM
                    (ci.checked_in_at - p.start_time)
            ) / 60,
            2
        ) AS late_minutes
    FROM check_in ci
    JOIN booking b
        ON b.booking_id = ci.booking_id
    JOIN customer c
        ON c.customer_id = b.customer_id
    JOIN performance p
        ON p.performance_id = b.performance_id
    JOIN event e
        ON e.event_id = p.event_id
    WHERE ci.checked_in_at > p.start_time
)
SELECT
    *,
    COUNT(*) OVER (
        PARTITION BY customer_id
    ) AS customer_total_late_check_ins,
    SUM(late_minutes) OVER (
        PARTITION BY customer_id
    ) AS customer_total_late_minutes
FROM late_check_ins
ORDER BY
    customer_total_late_check_ins DESC,
    customer_id,
    checked_in_at,
    booking_id,
    line_no;


COMMIT;

\echo 'SUCCESS: SQL Queries 01-20 executed.'