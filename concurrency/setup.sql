-- Dedicated concurrency laboratory setup.

BEGIN;

DO $$
BEGIN
    IF current_database() !~ '^ladin_tickets_concurrency_' THEN
        RAISE EXCEPTION 'Dedicated concurrency database required';
    END IF;
END;
$$;

CREATE SCHEMA concurrency_lab;

CREATE TABLE concurrency_lab.fixture AS
SELECT
    performance_id,
    (ARRAY_AGG(seat_id ORDER BY seat_id))[1] AS seat1,
    (ARRAY_AGG(seat_id ORDER BY seat_id))[2] AS seat2
FROM ticket.seat_status
WHERE status = 'AVAILABLE'
GROUP BY performance_id
HAVING COUNT(*) >= 2
ORDER BY performance_id
LIMIT 1;

DO $$
BEGIN
    IF (SELECT COUNT(*) FROM concurrency_lab.fixture) <> 1 THEN
        RAISE EXCEPTION 'FAIL: No suitable concurrency fixture';
    END IF;
END;
$$;

INSERT INTO ticket.promo_code (
    promo_code_id, code, discount_percent,
    valid_from, valid_until, max_redemptions
)
VALUES (
    -200, 'CONCURRENCY-LAST-USE', 10,
    '2026-01-01', '2027-01-01', 1
);

INSERT INTO ticket.booking (
    booking_id, customer_id, performance_id,
    channel, status, held_at, total_amount
)
SELECT
    ids.booking_id,
    (SELECT MIN(customer_id) FROM ticket.customer),
    f.performance_id,
    'ONLINE',
    'HELD',
    '2026-12-20 12:00:00',
    0
FROM concurrency_lab.fixture f
CROSS JOIN (VALUES (-201), (-202)) ids(booking_id);

SELECT * FROM concurrency_lab.fixture;

COMMIT;