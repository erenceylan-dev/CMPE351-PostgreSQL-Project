\set ON_ERROR_STOP on

SELECT
    (SELECT COUNT(*) FROM ticket.promo_redemption
     WHERE promo_code_id = -900) AS final_redemptions,

    ticket.promo_uses_left(-900) AS remaining_uses,

    (SELECT COUNT(*) FROM ticket.booking
     WHERE booking_id = -901) AS accepted_bookings,

    (SELECT COUNT(*) FROM ticket.booking
     WHERE booking_id = -902) AS rejected_bookings,

    (SELECT COUNT(*) FROM ticket.booking_line
     WHERE booking_id = -902) AS rejected_lines,

    (SELECT COUNT(*) FROM ticket.seat_status
     WHERE booking_id = -902) AS rejected_seats,

    (SELECT COUNT(*) FROM ticket.seat_status_history
     WHERE booking_id = -902) AS rejected_history;

DO $$
BEGIN
    IF (SELECT COUNT(*) FROM ticket.promo_redemption
        WHERE promo_code_id = -900) <> 1 THEN
        RAISE EXCEPTION 'FAIL: Promotion usage did not increase exactly once';
    END IF;

    IF ticket.promo_uses_left(-900) <> 0 THEN
        RAISE EXCEPTION 'FAIL: Incorrect remaining quota';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM ticket.booking b
        JOIN ticket.promo_redemption r USING (booking_id)
        WHERE b.booking_id = -901
          AND r.promo_code_id = -900
    ) THEN
        RAISE EXCEPTION 'FAIL: Accepted booking missing';
    END IF;

    IF (SELECT COUNT(*) FROM ticket.booking_line
        WHERE booking_id = -901) <> 1 THEN
        RAISE EXCEPTION 'FAIL: Accepted booking line missing';
    END IF;

    IF EXISTS (
        SELECT 1 FROM ticket.booking WHERE booking_id = -902
    ) OR EXISTS (
        SELECT 1 FROM ticket.booking_line WHERE booking_id = -902
    ) OR EXISTS (
        SELECT 1 FROM ticket.promo_redemption WHERE booking_id = -902
    ) OR EXISTS (
        SELECT 1 FROM ticket.seat_status WHERE booking_id = -902
    ) OR EXISTS (
        SELECT 1 FROM ticket.seat_status_history WHERE booking_id = -902
    ) THEN
        RAISE EXCEPTION 'FAIL: Rejected transaction left partial records';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM promo_feedback_lab.fixture f
        JOIN ticket.seat_status s
          USING (performance_id, seat_id)
        WHERE f.slot = 2
          AND s.status = 'AVAILABLE'
          AND s.booking_id IS NULL
          AND f.initial_history_count = (
              SELECT COUNT(*)
              FROM ticket.seat_status_history h
              WHERE h.performance_id = f.performance_id
                AND h.seat_id = f.seat_id
          )
    ) THEN
        RAISE EXCEPTION 'FAIL: Rejected seat state or history changed';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM promo_feedback_lab.fixture f
        JOIN ticket.performance p USING (performance_id)
        WHERE p.seats_remaining <> (
            SELECT COUNT(*)
            FROM ticket.seat_status s
            WHERE s.performance_id = p.performance_id
              AND s.status = 'AVAILABLE'
        )
    ) THEN
        RAISE EXCEPTION 'FAIL: Seat counters inconsistent';
    END IF;

    RAISE NOTICE 'PASS: Promotion usage increased exactly once';
    RAISE NOTICE 'PASS: Remaining promotion quota is zero';
    RAISE NOTICE 'PASS: Accepted booking persisted';
    RAISE NOTICE 'PASS: Rejected booking left no partial records';
    RAISE NOTICE 'PASS: Rejected seat and history unchanged';
    RAISE NOTICE 'PASS: Available seat counters consistent';
END;
$$;

\echo SUCCESS: Lecturer feedback race and atomic rollback verified.

-- Lecturer feedback: compare successful bookings and usage increase.
CREATE TEMP VIEW promo_joint_result AS
SELECT
    bl.initial_usage,

    (SELECT COUNT(*)
     FROM ticket.promo_redemption
     WHERE promo_code_id = -900) AS final_usage,

    (SELECT COUNT(*)
     FROM ticket.promo_redemption
     WHERE promo_code_id = -900)
        - bl.initial_usage AS usage_increase,

    (SELECT COUNT(DISTINCT b.booking_id)
     FROM ticket.booking b
     JOIN ticket.promo_redemption r USING (booking_id)
     WHERE b.booking_id IN (-901, -902)
       AND r.promo_code_id = -900) AS successful_bookings,

    bl.initial_remaining,

    ticket.promo_uses_left(-900) AS final_remaining,

    (SELECT COUNT(*)
     FROM ticket.booking
     WHERE booking_id = -902) AS rejected_bookings

FROM promo_feedback_lab.baseline bl;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM promo_joint_result
        WHERE initial_usage = 0
          AND final_usage = 1
          AND usage_increase = 1
          AND successful_bookings = usage_increase
          AND initial_remaining = 1
          AND final_remaining = 0
          AND rejected_bookings = 0
    ) THEN
        RAISE EXCEPTION
            'FAIL: Successful bookings and usage increase differ';
    END IF;

    RAISE NOTICE
        'PASS: Successful bookings and promotion usage increased together by one';
END;
$$;

SELECT * FROM promo_joint_result;

\echo SUCCESS: Joint booking and promotion counter verification passed.
