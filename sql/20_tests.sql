-- CMPE 351 - Final Business Rule and Atomicity Tests

\set ON_ERROR_STOP on

BEGIN;

SET LOCAL search_path TO ticket, public;

-- Find available seats whose history is not future-dated.

CREATE TEMP VIEW test_available_seats AS
SELECT
    ss.performance_id,
    ss.seat_id,
    sec.category_id
FROM seat_status ss
JOIN seat s ON s.seat_id = ss.seat_id
JOIN section sec ON sec.section_id = s.section_id
WHERE ss.status = 'AVAILABLE'
  AND NOT EXISTS (
      SELECT 1
      FROM seat_status_history h
      WHERE h.performance_id = ss.performance_id
        AND h.seat_id = ss.seat_id
        AND h.changed_at > clock_timestamp()
  );

-- Test-only failure injection for move_booking.
-- This trigger is removed by the final ROLLBACK.

CREATE FUNCTION ticket.test_move_failure()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.booking_id = -1901
       AND NEW.old_status = 'AVAILABLE'
       AND NEW.new_status = 'SOLD'
       AND NEW.seat_id::TEXT =
           current_setting('ticket.test_move_seat', TRUE) THEN
        RAISE EXCEPTION 'Injected move failure'
            USING ERRCODE = 'P1901';
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_test_move_failure
BEFORE INSERT ON ticket.seat_status_history
FOR EACH ROW
EXECUTE FUNCTION ticket.test_move_failure();

DO $$
DECLARE
    v_booking INTEGER := -1901;
    v_cancel_booking INTEGER := -1902;
    v_customer INTEGER;
    v_old_perf INTEGER;
    v_new_perf INTEGER;
    v_category INTEGER;
    v_old_seats INTEGER[];
    v_new_seats INTEGER[];
    v_old_remaining INTEGER;
    v_new_remaining INTEGER;
    v_history_count BIGINT;
    v_total NUMERIC;
    v_prices NUMERIC[];
    v_staff INTEGER;
    v_organizer INTEGER;
    v_audit_count BIGINT;
    v_payment NUMERIC;
BEGIN
    -- Select two performances of the same event with
    -- at least two available seats in the same category.

    WITH candidates AS (
        SELECT
            performance_id,
            category_id,
            array_agg(seat_id ORDER BY seat_id) AS seats
        FROM test_available_seats
        GROUP BY performance_id, category_id
        HAVING COUNT(*) >= 2
    )
    SELECT
        a.performance_id,
        z.performance_id,
        a.category_id,
        a.seats[1:2],
        z.seats[1:2]
    INTO
        v_old_perf,
        v_new_perf,
        v_category,
        v_old_seats,
        v_new_seats
    FROM candidates a
    JOIN performance p1
        ON p1.performance_id = a.performance_id
    JOIN performance p2
        ON p2.event_id = p1.event_id
       AND p2.performance_id > p1.performance_id
    JOIN candidates z
        ON z.performance_id = p2.performance_id
       AND z.category_id = a.category_id
    JOIN hall h ON h.hall_id = p2.hall_id
    WHERE EXISTS (
        SELECT 1 FROM staff st
        WHERE st.venue_id = h.venue_id
          AND st.staff_role = 'DOOR_STAFF'
    )
    ORDER BY a.performance_id, z.performance_id, a.category_id
    LIMIT 1;

    SELECT MIN(customer_id) INTO v_customer FROM customer;

    IF v_old_perf IS NULL OR v_customer IS NULL THEN
        RAISE EXCEPTION 'FAIL: Test fixture unavailable';
    END IF;

    SELECT seats_remaining INTO v_old_remaining
    FROM performance WHERE performance_id = v_old_perf;

    SELECT seats_remaining INTO v_new_remaining
    FROM performance WHERE performance_id = v_new_perf;

    INSERT INTO booking (
        booking_id, customer_id, performance_id,
        channel, status, held_at
    )
    VALUES (
        v_booking, v_customer, v_old_perf,
        'ONLINE', 'HELD', clock_timestamp()
    );

    -- BR2: Empty booking cannot be confirmed.

    BEGIN
        CALL ticket.confirm_booking(v_booking);
        RAISE EXCEPTION 'FAIL: Empty booking confirmed';
    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM <> 'Cannot confirm an empty booking' THEN
            RAISE;
        END IF;
        RAISE NOTICE 'PASS BR2: Empty booking rejected';
    END;


    -- Atomicity test 1: Fail AFTER the first seat is held.

    SELECT COUNT(*) INTO v_history_count
    FROM seat_status_history
    WHERE booking_id = v_booking;

    BEGIN
        CALL ticket.hold_seats(
            v_booking,
            ARRAY[v_old_seats[1], -2147483648]
        );

        RAISE EXCEPTION 'FAIL: Invalid hold succeeded';

    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM NOT LIKE 'Seat -2147483648 is not available%' THEN
            RAISE;
        END IF;

        RAISE NOTICE 'PASS: Partial hold failure detected';
    END;

    IF EXISTS (
        SELECT 1 FROM booking_line
        WHERE booking_id = v_booking
    ) OR EXISTS (
        SELECT 1 FROM seat_status
        WHERE booking_id = v_booking
    ) OR (
        SELECT COUNT(*) FROM seat_status_history
        WHERE booking_id = v_booking
    ) <> v_history_count OR (
        SELECT seats_remaining FROM performance
        WHERE performance_id = v_old_perf
    ) <> v_old_remaining OR (
        SELECT total_amount FROM booking
        WHERE booking_id = v_booking
    ) <> 0 THEN
        RAISE EXCEPTION 'FAIL: Hold operation was not atomic';
    END IF;

    RAISE NOTICE 'PASS: hold_seats atomicity';


    -- Successful hold and automatic price calculation.

    CALL ticket.hold_seats(v_booking, v_old_seats);

    IF (
        SELECT COUNT(*) FROM seat_status
        WHERE booking_id = v_booking
          AND status = 'HELD'
    ) <> 2 OR (
        SELECT seats_remaining FROM performance
        WHERE performance_id = v_old_perf
    ) <> v_old_remaining - 2 THEN
        RAISE EXCEPTION 'FAIL: Incorrect hold or seat counter';
    END IF;

    SELECT total_amount INTO v_total
    FROM booking WHERE booking_id = v_booking;

    IF v_total <= 0
       OR v_total IS DISTINCT FROM ticket.booking_total(v_booking) THEN
        RAISE EXCEPTION 'FAIL: Incorrect booking total';
    END IF;

    SELECT array_agg(ticket_price ORDER BY line_no)
    INTO v_prices
    FROM booking_line
    WHERE booking_id = v_booking;

    RAISE NOTICE 'PASS BR1/BR6: Hold and available-seat counter';
    RAISE NOTICE 'PASS BR9: Automatic booking total';


    -- BR1: Same performance-seat key cannot be duplicated.

    BEGIN
        INSERT INTO seat_status (
            performance_id, seat_id, booking_id, status
        )
        VALUES (
            v_old_perf, v_old_seats[1], v_booking, 'HELD'
        );

        RAISE EXCEPTION 'FAIL: Duplicate seat status accepted';

    EXCEPTION WHEN unique_violation THEN
        RAISE NOTICE 'PASS BR1: Duplicate composite seat key rejected';
    END;


    -- BR2: Confirmation turns every held seat into SOLD.

    CALL ticket.confirm_booking(v_booking);

    IF (
        SELECT status FROM booking
        WHERE booking_id = v_booking
    ) <> 'CONFIRMED' OR (
        SELECT COUNT(*) FROM seat_status
        WHERE booking_id = v_booking AND status = 'SOLD'
    ) <> 2 THEN
        RAISE EXCEPTION 'FAIL: Confirmation did not sell all seats';
    END IF;

    RAISE NOTICE 'PASS BR2: Valid booking confirmed';


    -- BR3: Reverse status transition is invalid.

    BEGIN
        UPDATE booking
        SET status = 'HELD'
        WHERE booking_id = v_booking;

        RAISE EXCEPTION 'FAIL: Reverse transition accepted';

    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM NOT LIKE 'Invalid booking transition:%' THEN
            RAISE;
        END IF;

        RAISE NOTICE 'PASS BR3: Invalid booking transition rejected';
    END;


    -- Atomicity test 2: Force failure after original seats
    -- are released and booking references have been updated.

    SELECT COUNT(*) INTO v_history_count
    FROM seat_status_history
    WHERE booking_id = v_booking;

    PERFORM set_config(
        'ticket.test_move_seat',
        GREATEST(v_new_seats[1], v_new_seats[2])::TEXT,
        TRUE
    );

    BEGIN
        CALL ticket.move_booking(
            v_booking, v_new_perf, v_new_seats
        );

        RAISE EXCEPTION 'FAIL: Injected move unexpectedly succeeded';

    EXCEPTION WHEN SQLSTATE 'P1901' THEN
        RAISE NOTICE 'PASS: Injected partial move failure detected';
    END;

    IF (
        SELECT performance_id FROM booking
        WHERE booking_id = v_booking
    ) <> v_old_perf OR (
        SELECT array_agg(seat_id ORDER BY line_no)
        FROM booking_line WHERE booking_id = v_booking
    ) IS DISTINCT FROM v_old_seats OR (
        SELECT array_agg(ticket_price ORDER BY line_no)
        FROM booking_line WHERE booking_id = v_booking
    ) IS DISTINCT FROM v_prices OR (
        SELECT COUNT(*) FROM seat_status
        WHERE performance_id = v_old_perf
          AND booking_id = v_booking AND status = 'SOLD'
    ) <> 2 OR (
        SELECT COUNT(*) FROM seat_status
        WHERE performance_id = v_new_perf
          AND seat_id = ANY(v_new_seats)
          AND status = 'AVAILABLE'
    ) <> 2 OR (
        SELECT seats_remaining FROM performance
        WHERE performance_id = v_old_perf
    ) <> v_old_remaining - 2 OR (
        SELECT seats_remaining FROM performance
        WHERE performance_id = v_new_perf
    ) <> v_new_remaining OR (
        SELECT COUNT(*) FROM seat_status_history
        WHERE booking_id = v_booking
    ) <> v_history_count THEN
        RAISE EXCEPTION 'FAIL: Move operation was not atomic';
    END IF;

    RAISE NOTICE 'PASS BR7: move_booking atomicity';

    PERFORM set_config('ticket.test_move_seat', '', TRUE);


    -- Successful move.

    CALL ticket.move_booking(
        v_booking, v_new_perf, v_new_seats
    );

    IF (
        SELECT performance_id FROM booking
        WHERE booking_id = v_booking
    ) <> v_new_perf OR (
        SELECT COUNT(*) FROM seat_status
        WHERE performance_id = v_old_perf
          AND seat_id = ANY(v_old_seats)
          AND status = 'AVAILABLE'
    ) <> 2 OR (
        SELECT COUNT(*) FROM seat_status
        WHERE performance_id = v_new_perf
          AND booking_id = v_booking
          AND status = 'SOLD'
    ) <> 2 OR (
        SELECT seats_remaining FROM performance
        WHERE performance_id = v_old_perf
    ) <> v_old_remaining OR (
        SELECT seats_remaining FROM performance
        WHERE performance_id = v_new_perf
    ) <> v_new_remaining - 2 THEN
        RAISE EXCEPTION 'FAIL: Incorrect successful move';
    END IF;

    IF (
        SELECT array_agg(ticket_price ORDER BY line_no)
        FROM booking_line WHERE booking_id = v_booking
    ) IS DISTINCT FROM v_prices OR (
        SELECT total_amount FROM booking
        WHERE booking_id = v_booking
    ) IS DISTINCT FROM v_total THEN
        RAISE EXCEPTION 'FAIL: Move changed original prices';
    END IF;

    RAISE NOTICE 'PASS BR7: Successful move';
    RAISE NOTICE 'PASS BR4: Original prices preserved';


    -- BR4 and BR11: Price-list update and audit.

    SELECT COUNT(*) INTO v_audit_count FROM audit_log;

    UPDATE price_list
    SET price = price + 25
    WHERE performance_id = v_new_perf
      AND category_id = v_category;

    IF (
        SELECT total_amount FROM booking
        WHERE booking_id = v_booking
    ) IS DISTINCT FROM v_total THEN
        RAISE EXCEPTION 'FAIL: Historical booking was repriced';
    END IF;

    IF (SELECT COUNT(*) FROM audit_log) <> v_audit_count + 1
       OR NOT EXISTS (
           SELECT 1 FROM audit_log
           WHERE table_name = 'price_list'
             AND record_key = v_new_perf || ':' || v_category
             AND old_values ->> 'price' <>
                 new_values ->> 'price'
       ) THEN
        RAISE EXCEPTION 'FAIL: Price audit missing';
    END IF;

    RAISE NOTICE 'PASS BR4: List price update preserves booking total';
    RAISE NOTICE 'PASS BR11: Price change audit';


    -- Organizer contract audit.

    SELECT MIN(organizer_id)
    INTO v_organizer
    FROM organizer;

    SELECT COUNT(*) INTO v_audit_count FROM audit_log;

    UPDATE organizer
    SET contract_fee = contract_fee + 1
    WHERE organizer_id = v_organizer;

    IF (SELECT COUNT(*) FROM audit_log) <> v_audit_count + 1
       OR NOT EXISTS (
           SELECT 1 FROM audit_log
           WHERE table_name = 'organizer'
             AND record_key = v_organizer::TEXT
             AND old_values ->> 'contract_fee' <>
                 new_values ->> 'contract_fee'
       ) THEN
        RAISE EXCEPTION 'FAIL: Contract audit missing';
    END IF;

    RAISE NOTICE 'PASS BR11: Organizer contract audit';


    -- BR3: Check-in and duplicate check-in rejection.

    SELECT MIN(st.staff_id)
    INTO v_staff
    FROM staff st
    JOIN hall h ON h.venue_id = st.venue_id
    JOIN performance p ON p.hall_id = h.hall_id
    WHERE p.performance_id = v_new_perf
      AND st.staff_role = 'DOOR_STAFF';

    PERFORM set_config('ticket.staff_id', v_staff::TEXT, TRUE);

    CALL ticket.check_in_ticket(v_booking, 1, 'TEST-GATE');

    IF (
        SELECT status FROM booking
        WHERE booking_id = v_booking
    ) <> 'CHECKED_IN' THEN
        RAISE EXCEPTION 'FAIL: First check-in did not update status';
    END IF;

    RAISE NOTICE 'PASS BR3: First check-in updates booking status';

    BEGIN
        CALL ticket.check_in_ticket(v_booking, 1, 'TEST-GATE');
        RAISE EXCEPTION 'FAIL: Duplicate check-in accepted';
    EXCEPTION WHEN unique_violation THEN
        RAISE NOTICE 'PASS BR3: Duplicate check-in rejected';
    END;


    -- Second booking for cancellation and financial tests.

    INSERT INTO booking (
        booking_id, customer_id, performance_id,
        channel, status, held_at
    )
    VALUES (
        v_cancel_booking, v_customer, v_old_perf,
        'ONLINE', 'HELD', clock_timestamp()
    );

    CALL ticket.hold_seats(
        v_cancel_booking, ARRAY[v_old_seats[1]]
    );

    CALL ticket.confirm_booking(v_cancel_booking);

    SELECT total_amount INTO v_total
    FROM booking WHERE booking_id = v_cancel_booking;

    v_payment := ROUND(v_total / 2, 2);

    INSERT INTO payment (booking_id, amount, payment_method)
    VALUES (v_cancel_booking, v_payment, 'CARD');

    BEGIN
        INSERT INTO payment (booking_id, amount, payment_method)
        VALUES (v_cancel_booking, v_total, 'CARD');

        RAISE EXCEPTION 'FAIL: Excessive payment accepted';

    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM <> 'Payment exceeds booking total' THEN
            RAISE;
        END IF;

        RAISE NOTICE 'PASS BR9: Overpayment rejected';
    END;

    UPDATE booking
    SET status = 'CANCELLED'
    WHERE booking_id = v_cancel_booking;

    IF EXISTS (
        SELECT 1
        FROM seat_status
        WHERE booking_id = v_cancel_booking
    ) THEN
        RAISE EXCEPTION 'FAIL: Cancellation did not release seats';
    END IF;

    RAISE NOTICE 'PASS BR3: Cancellation releases seats';

    INSERT INTO refund (booking_id, amount, reason)
    VALUES (
        v_cancel_booking,
        ROUND(v_payment / 2, 2),
        'Test partial refund'
    );

    BEGIN
        INSERT INTO refund (booking_id, amount, reason)
        VALUES (v_cancel_booking, v_payment, 'Test excessive refund');

        RAISE EXCEPTION 'FAIL: Excessive refund accepted';

    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM <> 'Refund exceeds paid amount' THEN
            RAISE;
        END IF;

        RAISE NOTICE 'PASS BR8: Excessive refund rejected';
    END;


    -- BR10: Referenced performance cannot be deleted.

    BEGIN
        DELETE FROM performance
        WHERE performance_id = v_new_perf;

        RAISE EXCEPTION 'FAIL: Referenced performance deleted';

    EXCEPTION WHEN foreign_key_violation THEN
        RAISE NOTICE 'PASS BR10: Referenced performance protected';
    END;


    -- BR6: Verify all available-seat counters.

    IF EXISTS (
        SELECT 1
        FROM performance p
        WHERE p.seats_remaining <> (
            SELECT COUNT(*)
            FROM seat_status ss
            WHERE ss.performance_id = p.performance_id
              AND ss.status = 'AVAILABLE'
        )
    ) THEN
        RAISE EXCEPTION 'FAIL: Seat counters inconsistent';
    END IF;

    RAISE NOTICE 'PASS BR6: All available-seat counters consistent';

    IF EXISTS (
        SELECT 1
        FROM seat_status ss
        LEFT JOIN LATERAL (
            SELECT h.new_status
            FROM seat_status_history h
            WHERE h.performance_id = ss.performance_id
              AND h.seat_id = ss.seat_id
            ORDER BY h.changed_at DESC, h.history_id DESC
            LIMIT 1
        ) last_h ON TRUE
        WHERE ss.status IS DISTINCT FROM last_h.new_status
    ) THEN
        RAISE EXCEPTION 'FAIL: Current status differs from history';
    END IF;

    RAISE NOTICE 'PASS BR6: Latest history and current status agree';
END;
$$;


-- Additional business rule boundary tests.

DO $$
DECLARE
    v_booking INTEGER := -1903;
    v_promo INTEGER := -1903;
    v_performance INTEGER := -1904;
    v_perf INTEGER;
    v_seat INTEGER;
    v_category INTEGER;
    v_customer INTEGER;
    v_error_constraint TEXT;
BEGIN

    SELECT performance_id, seat_id, category_id
    INTO v_perf, v_seat, v_category
    FROM test_available_seats
    ORDER BY performance_id, seat_id
    LIMIT 1;

    SELECT MIN(customer_id)
    INTO v_customer
    FROM customer;

    IF v_seat IS NULL THEN
        RAISE EXCEPTION 'FAIL: Additional fixture unavailable';
    END IF;

    INSERT INTO booking (
        booking_id, customer_id, performance_id,
        channel, status, held_at
    )
    VALUES (
        v_booking, v_customer, v_perf,
        'ONLINE', 'HELD', clock_timestamp()
    );

    CALL ticket.hold_seats(v_booking, ARRAY[v_seat]);

    -- BR2: Hold exceeds ten minutes.

    UPDATE booking
    SET held_at = clock_timestamp() - INTERVAL '11 minutes'
    WHERE booking_id = v_booking;

    BEGIN
        CALL ticket.confirm_booking(v_booking);

        RAISE EXCEPTION 'FAIL: Expired hold confirmed';

    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM <> 'Booking hold is invalid or expired' THEN
            RAISE;
        END IF;

        RAISE NOTICE 'PASS BR2: Expired hold rejected';
    END;

    -- BR3: Expiration releases held seats.

    UPDATE booking
    SET status = 'EXPIRED'
    WHERE booking_id = v_booking;

    IF NOT EXISTS (
        SELECT 1 FROM seat_status
        WHERE performance_id = v_perf
          AND seat_id = v_seat
          AND status = 'AVAILABLE'
          AND booking_id IS NULL
    ) THEN
        RAISE EXCEPTION 'FAIL: Expiration did not release seat';
    END IF;

    RAISE NOTICE 'PASS BR3: Expiration releases held seat';

    -- BR4: Stored historical price cannot be modified.

    BEGIN
        UPDATE booking_line
        SET ticket_price = ticket_price + 1
        WHERE booking_id = v_booking;

        RAISE EXCEPTION 'FAIL: Historical price modified';

    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM <>
           'Stored ticket price and line identity are immutable' THEN
            RAISE;
        END IF;

        RAISE NOTICE 'PASS BR4: Historical price update rejected';
    END;

    -- BR5: Redemption outside validity period.

    INSERT INTO promo_code (
        promo_code_id, code, discount_percent,
        valid_from, valid_until, max_redemptions
    )
    VALUES (
        v_promo, 'TEST_BR5_VALIDITY', 10,
        clock_timestamp() + INTERVAL '1 day',
        clock_timestamp() + INTERVAL '2 days',
        1
    );

    BEGIN
        INSERT INTO promo_redemption (
            booking_id, promo_code_id,
            redeemed_at, discount_amount
        )
        VALUES (
            v_booking, v_promo, clock_timestamp(), 10
        );

        RAISE EXCEPTION 'FAIL: Invalid promotion date accepted';

    EXCEPTION WHEN check_violation THEN
        GET STACKED DIAGNOSTICS
            v_error_constraint = CONSTRAINT_NAME;

        IF v_error_constraint IS DISTINCT FROM
            'promo_redemption_validity' THEN
            RAISE;
        END IF;

        RAISE NOTICE 'PASS BR5: Invalid promotion date rejected';
    END;

    IF ticket.promo_uses_left(v_promo) <> 1 THEN
        RAISE EXCEPTION 'FAIL: Rejected redemption consumed quota';
    END IF;

    RAISE NOTICE 'PASS BR5: Rejected redemption preserves quota';

    -- BR6: Incorrect seat history transition.

    BEGIN
        INSERT INTO seat_status_history (
            performance_id, seat_id, old_status, new_status
        )
        VALUES (
            v_perf, v_seat, 'SOLD', 'AVAILABLE'
        );

        RAISE EXCEPTION 'FAIL: Incorrect history accepted';

    EXCEPTION WHEN raise_exception THEN
        IF SQLERRM <> 'Seat history old status mismatch' THEN
            RAISE;
        END IF;

        RAISE NOTICE 'PASS BR6: Incorrect history rejected';
    END;

    -- BR10: Deleting an unused performance cascades to
    -- price lists, current seat status and seat history.

    INSERT INTO performance (
        performance_id, event_id, hall_id,
        start_time, end_time, seats_remaining
    )
    SELECT
        v_performance, event_id, hall_id,
        TIMESTAMP '2099-12-19 18:00:00',
        TIMESTAMP '2099-12-19 20:00:00',
        0
    FROM performance
    WHERE performance_id = v_perf;

    INSERT INTO price_list (
        performance_id, category_id, price
    )
    VALUES (
        v_performance, v_category, 100
    );

    INSERT INTO seat_status_history (
        performance_id, seat_id, old_status, new_status
    )
    VALUES (
        v_performance, v_seat, NULL, 'AVAILABLE'
    );

    DELETE FROM performance
    WHERE performance_id = v_performance;

    IF EXISTS (
        SELECT 1 FROM price_list
        WHERE performance_id = v_performance
    ) OR EXISTS (
        SELECT 1 FROM seat_status
        WHERE performance_id = v_performance
    ) OR EXISTS (
        SELECT 1 FROM seat_status_history
        WHERE performance_id = v_performance
    ) THEN
        RAISE EXCEPTION 'FAIL: Performance cascade incomplete';
    END IF;

    RAISE NOTICE 'PASS BR10: Unused performance cascade';
END;
$$;

ROLLBACK;

\echo 'SUCCESS: Procedure, atomicity and business rule tests passed.'