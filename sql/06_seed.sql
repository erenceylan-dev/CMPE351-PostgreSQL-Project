-- CMPE 351 - Realistic Sample Data
-- S4 - Event Ticketing
-- Ladin Tickets
-- Milestone 2 - 8 December 2026

BEGIN;

SET search_path TO ticket, public;

DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM venue) THEN
        RAISE EXCEPTION 'Seed requires an empty schema';
    END IF;
END;
$$;

-- 1. Venues

INSERT INTO venue (name, city, address)
VALUES
('Ladin Istanbul Arts Center', 'Istanbul', 'Besiktas'),
('Ladin Ankara Culture Center', 'Ankara', 'Cankaya'),
('Ladin Izmir Concert Center', 'Izmir', 'Konak'),
('Ladin Bursa Event Center', 'Bursa', 'Nilufer'),
('Ladin Antalya Arts Center', 'Antalya', 'Muratpasa'),
('Ladin Eskisehir Culture Center', 'Eskisehir', 'Tepebasi');

-- 2. Halls: two per venue

INSERT INTO hall (venue_id, name)
SELECT venue_id, h.name
FROM venue
CROSS JOIN (
    VALUES ('Main Hall'), ('Studio Hall')
) AS h(name);

-- 3. Ticket categories

INSERT INTO ticket_category (category_code, name)
VALUES
('VIP', 'VIP'),
('CAT1', 'Premium'),
('CAT2', 'Standard'),
('CAT3', 'Economy');

-- 4. Sections: four per hall

INSERT INTO section (hall_id, category_id, name)
SELECT h.hall_id, c.category_id, c.name
FROM hall h
CROSS JOIN ticket_category c;

-- 5. Seats: 60 per section

INSERT INTO seat (section_id, row_label, seat_number)
SELECT
    s.section_id,
    CHR(64 + r),
    n
FROM section s
CROSS JOIN generate_series(1, 6) AS r
CROSS JOIN generate_series(1, 10) AS n;

-- 6. Organizers

INSERT INTO organizer (
    name, email, phone, commission_rate, contract_fee
)
SELECT
    'Ladin Organizer ' || g,
    'organizer' || g || '@example.com',
    '0555' || LPAD(g::TEXT, 7, '0'),
    8 + (g % 8),
    5000 + g * 750
FROM generate_series(1, 10) AS g;

-- 7. Events

INSERT INTO event (
    organizer_id, title, event_type, description
)
SELECT
    o.organizer_id,
    CASE g % 3
        WHEN 0 THEN 'Live Music Concert '
        WHEN 1 THEN 'Theatre Production '
        ELSE 'Cinema Screening '
    END || g,
    CASE g % 3
        WHEN 0 THEN 'CONCERT'::event_type
        WHEN 1 THEN 'THEATRE_PLAY'::event_type
        ELSE 'FILM_SCREENING'::event_type
    END,
    'Scheduled cultural event for 2026'
FROM generate_series(1, 40) AS g
JOIN (
    SELECT organizer_id,
           ROW_NUMBER() OVER (ORDER BY organizer_id) AS rn
    FROM organizer
) o ON o.rn = 1 + ((g - 1) % 10);

-- 8. Event specializations

INSERT INTO concert (event_id, artist, genre)
SELECT
    event_id,
    'Artist ' || event_id,
    CASE event_id % 3
        WHEN 0 THEN 'Rock'
        WHEN 1 THEN 'Jazz'
        ELSE 'Pop'
    END
FROM event
WHERE event_type = 'CONCERT';

INSERT INTO theatre_play (
    event_id, playwright, director, age_limit
)
SELECT
    event_id,
    'Playwright ' || event_id,
    'Director ' || event_id,
    12
FROM event
WHERE event_type = 'THEATRE_PLAY';

INSERT INTO film_screening (
    event_id, film_title, language, subtitled
)
SELECT
    event_id,
    title,
    CASE event_id % 2
        WHEN 0 THEN 'Turkish'
        ELSE 'English'
    END,
    event_id % 2 = 1
FROM event
WHERE event_type = 'FILM_SCREENING';

-- 9. Performances: ten per month

INSERT INTO performance (
    event_id, hall_id, start_time,
    end_time, seats_remaining
)
SELECT
    e.event_id,
    h.hall_id,
    TIMESTAMP '2026-01-01 18:00:00'
        + m * INTERVAL '1 month'
        + d * INTERVAL '2 days',
    TIMESTAMP '2026-01-01 20:30:00'
        + m * INTERVAL '1 month'
        + d * INTERVAL '2 days',
    240
FROM generate_series(0, 11) AS m
CROSS JOIN generate_series(0, 9) AS d
JOIN (
    SELECT event_id,
           ROW_NUMBER() OVER (ORDER BY event_id) AS rn
    FROM event
) e ON e.rn = 1 + ((m * 10 + d) % 40)
JOIN (
    SELECT hall_id,
           ROW_NUMBER() OVER (ORDER BY hall_id) AS rn
    FROM hall
) h ON h.rn = 1 + ((m * 10 + d) % 12);

-- 10. Performance-specific prices

INSERT INTO price_list (
    performance_id, category_id, price
)
SELECT
    p.performance_id,
    c.category_id,
    CASE c.category_code
        WHEN 'VIP' THEN 1000
        WHEN 'CAT1' THEN 700
        WHEN 'CAT2' THEN 450
        ELSE 250
    END + EXTRACT(MONTH FROM p.start_time) * 10
    - CASE
        WHEN EXTRACT(MONTH FROM p.start_time) BETWEEN 5 AND 8
         AND EXTRACT(DAY FROM p.start_time) IN (1, 5, 9, 13, 17)
        THEN 100
        ELSE 0
      END
FROM performance p
JOIN section s ON s.hall_id = p.hall_id
JOIN ticket_category c ON c.category_id = s.category_id;

-- 11. Customers

INSERT INTO customer (
    full_name, email, phone, city
)
SELECT
    (ARRAY[
        'Ahmet','Mehmet','Ayse','Zeynep',
        'Can','Deniz','Elif','Mert',
        'Burak','Selin'
    ])[1 + ((g - 1) % 10)]
    || ' ' ||
    (ARRAY[
        'Yilmaz','Kaya','Demir','Celik',
        'Arslan','Aydin','Koc','Sahin',
        'Kurt','Ozdemir'
    ])[1 + (((g - 1) / 10) % 10)],
    'customer' || g || '@example.com',
    '0532' || LPAD(g::TEXT, 7, '0'),
    (ARRAY[
        'Istanbul','Ankara','Izmir','Bursa',
        'Antalya','Eskisehir','Konya','Adana'
    ])[1 + ((g - 1) % 8)]
FROM generate_series(1, 300) AS g;

-- 12. Staff and supervisors

INSERT INTO staff (venue_id, full_name, staff_role)
SELECT
    venue_id,
    'Manager ' || venue_id,
    'MANAGER'
FROM venue;

INSERT INTO staff (
    venue_id, supervisor_id, full_name, staff_role
)
SELECT
    v.venue_id,
    manager.staff_id,
    r.staff_role || ' ' || v.venue_id || '-' || r.n,
    r.staff_role
FROM venue v
JOIN staff manager
    ON manager.venue_id = v.venue_id
    AND manager.staff_role = 'MANAGER'
CROSS JOIN (
    VALUES
        ('BOX_OFFICE_CLERK', 1),
        ('DOOR_STAFF', 1),
        ('USHER', 1),
        ('USHER', 2)
) AS r(staff_role, n);


-- 13. Promotional campaigns

INSERT INTO promo_code (
    code, discount_percent, valid_from,
    valid_until, max_redemptions
)
SELECT
    'LADIN2026-' || LPAD(g::TEXT, 2, '0'),
    5 + g,
    TIMESTAMP '2026-01-01 00:00:00',
    TIMESTAMP '2026-12-31 23:59:59',
    12
FROM generate_series(1, 10) AS g;

-- 14. Temporary performance allocation

CREATE TEMP TABLE seed_performances ON COMMIT DROP AS
SELECT
    p.*,
    ROW_NUMBER() OVER (
        ORDER BY start_time, performance_id
    ) AS rn
FROM performance p;

-- 15. Temporary seat allocation

CREATE TEMP TABLE seed_seats ON COMMIT DROP AS
SELECT
    se.seat_id,
    s.hall_id,
    s.category_id,
    ROW_NUMBER() OVER (
        PARTITION BY s.hall_id
        ORDER BY s.section_id, se.row_label, se.seat_number
    ) AS seat_position
FROM seat se
JOIN section s ON s.section_id = se.section_id;

-- 16. Booking allocation
-- Three popular performances receive 216 tickets each.
-- Other performances receive 18 or 21 tickets each.

CREATE TEMP TABLE seed_bookings ON COMMIT DROP AS
WITH allocation AS (
    SELECT
        p.performance_id,
        p.hall_id,
        p.start_time,
        p.rn AS performance_number,
        g AS booking_position,
        ROW_NUMBER() OVER (
            ORDER BY p.rn, g
        ) AS rn
    FROM seed_performances p
    CROSS JOIN LATERAL generate_series(
        1,
        CASE
            WHEN p.rn <= 3 THEN 72
            WHEN p.rn <= 45 THEN 7
            ELSE 6
        END
    ) AS g
)
SELECT
    a.*,
    nextval(
        pg_get_serial_sequence('ticket.booking', 'booking_id')
    )::INTEGER AS booking_id,
    CASE
        WHEN rn <= 500 THEN 'CHECKED_IN'::booking_status
        WHEN rn BETWEEN 856 AND 870 THEN 'EXPIRED'::booking_status
        WHEN rn BETWEEN 916 AND 930 THEN 'CONFIRMED'::booking_status
        WHEN rn <= 870 THEN 'CONFIRMED'::booking_status
        WHEN rn <= 900 THEN 'CANCELLED'::booking_status
        WHEN rn <= 930 THEN 'EXPIRED'::booking_status
        ELSE 'HELD'::booking_status
    END AS booking_status,
    CASE
        WHEN rn > 930 THEN
            TIMESTAMP '2026-12-08 18:00:00'
        ELSE GREATEST(
            TIMESTAMP '2026-01-01 08:00:00',
            start_time - (1 + rn % 20) * INTERVAL '1 day'
        )
    END AS held_at
FROM allocation a;

-- 17. Insert bookings

INSERT INTO booking (
    booking_id, customer_id, performance_id,
    staff_id, channel, status,
    held_at, confirmed_at, total_amount
)
SELECT
    b.booking_id,
    c.customer_id,
    b.performance_id,
    CASE WHEN b.rn % 3 = 0 THEN st.staff_id END,
    CASE
        WHEN b.rn % 3 = 0 THEN 'BOX_OFFICE'::booking_channel
        ELSE 'ONLINE'::booking_channel
    END,
    b.booking_status,
    b.held_at,
    CASE
        WHEN b.booking_status IN (
            'CONFIRMED', 'CHECKED_IN', 'CANCELLED'
        )
        THEN b.held_at + INTERVAL '2 minutes'
    END,
    0
FROM seed_bookings b
JOIN (
    SELECT customer_id,
           ROW_NUMBER() OVER (ORDER BY customer_id) AS rn
    FROM customer
) c ON c.rn = 1 + ((b.rn - 1) % 280)
JOIN hall h ON h.hall_id = b.hall_id
JOIN staff st
    ON st.venue_id = h.venue_id
    AND st.staff_role = 'BOX_OFFICE_CLERK';

-- 18. Three tickets per booking

INSERT INTO booking_line (
    booking_id, line_no, seat_id, ticket_price
)
SELECT
    b.booking_id,
    g,
    s.seat_id,
    pl.price
FROM seed_bookings b
CROSS JOIN generate_series(1, 3) AS g
JOIN seed_seats s
    ON s.hall_id = b.hall_id
    AND s.seat_position =
        (b.booking_position - 1) * 3 + g
JOIN price_list pl
    ON pl.performance_id = b.performance_id
    AND pl.category_id = s.category_id;

-- 19. Promotional redemptions

INSERT INTO promo_redemption (
    booking_id, promo_code_id,
    redeemed_at, discount_amount
)
SELECT
    b.booking_id,
    pc.promo_code_id,
    b.held_at,
    ROUND(
        SUM(bl.ticket_price)
        * pc.discount_percent / 100,
        2
    )
FROM seed_bookings b
JOIN booking_line bl ON bl.booking_id = b.booking_id
JOIN promo_code pc ON pc.code =
    'LADIN2026-' ||
    LPAD((1 + ((b.rn - 1) % 10))::TEXT, 2, '0')
WHERE b.rn <= 100
GROUP BY
    b.booking_id,
    b.held_at,
    pc.promo_code_id,
    pc.discount_percent;

-- 20. Calculate booking totals
-- Subtotal - discount + 10 TRY per ticket + 20% VAT

WITH totals AS (
    SELECT
        bl.booking_id,
        SUM(bl.ticket_price) AS subtotal,
        COUNT(*) AS ticket_count
    FROM booking_line bl
    GROUP BY bl.booking_id
)
UPDATE booking b
SET total_amount = ROUND(
    (
        t.subtotal
        - COALESCE(pr.discount_amount, 0)
        + t.ticket_count * 10
    ) * 1.20,
    2
)
FROM totals t
LEFT JOIN promo_redemption pr
    ON pr.booking_id = t.booking_id
WHERE b.booking_id = t.booking_id;

-- 21. Payments

INSERT INTO payment (
    booking_id, amount, payment_method, paid_at
)
SELECT
    booking_id,
    total_amount,
    CASE
        WHEN channel = 'ONLINE' THEN 'CARD'
        WHEN booking_id % 2 = 0 THEN 'CASH'
        ELSE 'CARD'
    END,
    confirmed_at
FROM booking
WHERE status IN (
    'CONFIRMED', 'CHECKED_IN', 'CANCELLED'
);

-- 22. Refund cancelled bookings

INSERT INTO refund (
    booking_id, amount, refunded_at, reason
)
SELECT
    booking_id,
    total_amount,
    confirmed_at + INTERVAL '2 minutes',
    'Customer cancellation'
FROM booking
WHERE status = 'CANCELLED';

-- 23. Ticket check-ins

INSERT INTO check_in (
    booking_id, line_no, staff_id,
    gate, checked_in_at
)
SELECT
    b.booking_id,
    bl.line_no,
    st.staff_id,
    CASE WHEN bl.line_no % 2 = 0
         THEN 'Gate B' ELSE 'Gate A' END,
    p.start_time +
        CASE
            WHEN b.booking_id % 5 = 0
            THEN INTERVAL '10 minutes'
            ELSE INTERVAL '-20 minutes'
        END
FROM booking b
JOIN booking_line bl ON bl.booking_id = b.booking_id
JOIN performance p ON p.performance_id = b.performance_id
JOIN hall h ON h.hall_id = p.hall_id
JOIN staff st
    ON st.venue_id = h.venue_id
    AND st.staff_role = 'DOOR_STAFF'
WHERE b.status = 'CHECKED_IN';

-- 24. Usher assignments

WITH ushers AS (
    SELECT
        staff_id,
        venue_id,
        ROW_NUMBER() OVER (
            PARTITION BY venue_id
            ORDER BY staff_id
        ) AS rn
    FROM staff
    WHERE staff_role = 'USHER'
),
hall_sections AS (
    SELECT
        section_id,
        hall_id,
        ROW_NUMBER() OVER (
            PARTITION BY hall_id
            ORDER BY section_id
        ) AS rn
    FROM section
)
INSERT INTO usher_assignment (
    staff_id, performance_id, section_id
)
SELECT
    u.staff_id,
    p.performance_id,
    hs.section_id
FROM seed_performances p
JOIN hall h ON h.hall_id = p.hall_id
JOIN ushers u ON u.venue_id = h.venue_id
JOIN hall_sections hs
    ON hs.hall_id = p.hall_id
    AND hs.rn = 1 + ((p.rn + u.rn - 2) % 4);

-- 25. Initialize seat status for every performance

INSERT INTO seat_status (
    performance_id, seat_id, status
)
SELECT
    p.performance_id,
    s.seat_id,
    'AVAILABLE'
FROM performance p
JOIN seed_seats s ON s.hall_id = p.hall_id;

-- 26. Initial seat status history

INSERT INTO seat_status_history (
    performance_id, seat_id, booking_id,
    old_status, new_status, changed_at
)
SELECT
    performance_id,
    seat_id,
    NULL,
    NULL,
    'AVAILABLE',
    TIMESTAMP '2026-01-01 00:00:00'
FROM seat_status;

-- 27. Record initial seat holds

INSERT INTO seat_status_history (
    performance_id, seat_id, booking_id,
    old_status, new_status, changed_at
)
SELECT
    b.performance_id,
    bl.seat_id,
    b.booking_id,
    'AVAILABLE',
    'HELD',
    b.held_at
FROM booking b
JOIN booking_line bl ON bl.booking_id = b.booking_id;

-- 28. Record seat sales

INSERT INTO seat_status_history (
    performance_id, seat_id, booking_id,
    old_status, new_status, changed_at
)
SELECT
    b.performance_id,
    bl.seat_id,
    b.booking_id,
    'HELD',
    'SOLD',
    b.confirmed_at
FROM booking b
JOIN booking_line bl ON bl.booking_id = b.booking_id
WHERE b.status IN (
    'CONFIRMED', 'CHECKED_IN', 'CANCELLED'
);

-- 29. Release expired and cancelled seats

INSERT INTO seat_status_history (
    performance_id, seat_id, booking_id,
    old_status, new_status, changed_at
)
SELECT
    b.performance_id,
    bl.seat_id,
    b.booking_id,
    CASE
        WHEN b.status = 'CANCELLED'
        THEN 'SOLD'::seat_state
        ELSE 'HELD'::seat_state
    END,
    'AVAILABLE',
    CASE
        WHEN b.status = 'CANCELLED'
        THEN b.confirmed_at + INTERVAL '2 minutes'
        ELSE b.held_at + INTERVAL '10 minutes'
    END
FROM booking b
JOIN booking_line bl ON bl.booking_id = b.booking_id
WHERE b.status IN ('CANCELLED', 'EXPIRED');

-- 30. Set current seat status

UPDATE seat_status ss
SET
    status = CASE
        WHEN b.status = 'HELD'
        THEN 'HELD'::seat_state
        ELSE 'SOLD'::seat_state
    END,
    booking_id = b.booking_id
FROM booking b
JOIN booking_line bl ON bl.booking_id = b.booking_id
WHERE ss.performance_id = b.performance_id
  AND ss.seat_id = bl.seat_id
  AND b.status IN (
      'HELD', 'CONFIRMED', 'CHECKED_IN'
  );

-- 31. Include blocked seats

UPDATE seat_status ss
SET status = 'BLOCKED'
FROM seed_seats s
WHERE ss.seat_id = s.seat_id
  AND s.seat_position = 240
  AND ss.status = 'AVAILABLE';

INSERT INTO seat_status_history (
    performance_id, seat_id, booking_id,
    old_status, new_status, changed_at
)
SELECT
    performance_id,
    seat_id,
    NULL,
    'AVAILABLE',
    'BLOCKED',
    TIMESTAMP '2026-01-01 01:00:00'
FROM seat_status
WHERE status = 'BLOCKED';

-- 32. Synchronize available seat counters

UPDATE performance p
SET seats_remaining = (
    SELECT COUNT(*)
    FROM seat_status ss
    WHERE ss.performance_id = p.performance_id
      AND ss.status = 'AVAILABLE'
);

COMMIT;
