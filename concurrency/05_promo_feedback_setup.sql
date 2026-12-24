\set ON_ERROR_STOP on

BEGIN;

DO $$
BEGIN
    IF current_database() !~ '^ladin_tickets_promo_feedback_' THEN
        RAISE EXCEPTION 'Dedicated feedback database required';
    END IF;
END;
$$;

CREATE SCHEMA promo_feedback_lab;

CREATE TABLE promo_feedback_lab.fixture AS
WITH candidates AS (
    SELECT DISTINCT ON (s.performance_id)
        s.performance_id,
        s.seat_id
    FROM ticket.seat_status s
    WHERE s.status = 'AVAILABLE'
      AND s.booking_id IS NULL
      AND NOT EXISTS (
          SELECT 1
          FROM ticket.seat_status_history h
          WHERE h.performance_id = s.performance_id
            AND h.seat_id = s.seat_id
            AND h.changed_at > CURRENT_TIMESTAMP
      )
    ORDER BY s.performance_id, s.seat_id
)
SELECT
    ROW_NUMBER() OVER (ORDER BY c.performance_id)::integer AS slot,
    c.performance_id,
    c.seat_id,
    (
        SELECT COUNT(*)
        FROM ticket.seat_status_history h
        WHERE h.performance_id = c.performance_id
          AND h.seat_id = c.seat_id
    ) AS initial_history_count
FROM candidates c
ORDER BY c.performance_id
LIMIT 2;

DO $$
BEGIN
    IF (SELECT COUNT(*) FROM promo_feedback_lab.fixture) <> 2 THEN
        RAISE EXCEPTION 'FAIL: Two independent performances required';
    END IF;
END;
$$;

INSERT INTO ticket.promo_code (
    promo_code_id, code, discount_percent,
    valid_from, valid_until, max_redemptions
)
VALUES (
    -900,
    'FEEDBACK-LAST-REDEMPTION',
    10,
    CURRENT_TIMESTAMP - INTERVAL '1 day',
    CURRENT_TIMESTAMP + INTERVAL '1 day',
    1
);

DO $$
BEGIN
    IF ticket.promo_uses_left(-900) <> 1 THEN
        RAISE EXCEPTION 'FAIL: Incorrect initial quota';
    END IF;

    IF EXISTS (
        SELECT 1 FROM ticket.booking
        WHERE booking_id IN (-901, -902)
    ) THEN
        RAISE EXCEPTION 'FAIL: Test bookings already exist';
    END IF;

    RAISE NOTICE 'PASS: Initial quota is one; no test bookings exist';
END;
$$;

SELECT * FROM promo_feedback_lab.fixture;

SELECT
    COUNT(*) AS initial_redemptions,
    ticket.promo_uses_left(-900) AS remaining_uses
FROM ticket.promo_redemption
WHERE promo_code_id = -900;


-- Lecturer feedback: reproducible initial state.
CREATE TABLE promo_feedback_lab.baseline AS
SELECT
    (SELECT COUNT(*)
     FROM ticket.promo_redemption
     WHERE promo_code_id = -900) AS initial_usage,

    ticket.promo_uses_left(-900) AS initial_remaining,

    (SELECT max_redemptions
     FROM ticket.promo_code
     WHERE promo_code_id = -900) AS maximum_uses,

    (SELECT COUNT(*)
     FROM ticket.booking
     WHERE booking_id IN (-901, -902)) AS initial_bookings;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM promo_feedback_lab.baseline
        WHERE initial_usage = 0
          AND initial_remaining = 1
          AND maximum_uses = 1
          AND initial_bookings = 0
    ) THEN
        RAISE EXCEPTION 'FAIL: Incorrect baseline';
    END IF;

    RAISE NOTICE 'PASS: Reproducible initial state verified';
END;
$$;

SELECT * FROM promo_feedback_lab.baseline;

COMMIT;