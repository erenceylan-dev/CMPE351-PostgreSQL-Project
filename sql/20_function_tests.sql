-- CMPE 351 - Final Function Regression Tests
-- December 17, 2026

\set ON_ERROR_STOP on

BEGIN;

SET LOCAL search_path TO ticket, public;

-- TEST 1: Validate seat_map for every seeded performance.

CREATE TEMP TABLE function_seat_actual ON COMMIT DROP AS
SELECT
    p.performance_id,
    m.*
FROM performance p
CROSS JOIN LATERAL ticket.seat_map(p.performance_id) m;

CREATE TEMP TABLE function_seat_expected ON COMMIT DROP AS
SELECT
    p.performance_id,
    s.row_label || s.seat_number::TEXT AS seat_label,
    sec.name::TEXT AS section,
    tc.category_code::TEXT AS category,
    pl.price,
    ss.status
FROM performance p
JOIN section sec
    ON sec.hall_id = p.hall_id
JOIN seat s
    ON s.section_id = sec.section_id
JOIN ticket_category tc
    ON tc.category_id = sec.category_id
JOIN price_list pl
    ON pl.performance_id = p.performance_id
   AND pl.category_id = tc.category_id
JOIN seat_status ss
    ON ss.performance_id = p.performance_id
   AND ss.seat_id = s.seat_id;

DO $$
BEGIN
    IF EXISTS (
        SELECT * FROM function_seat_expected
        EXCEPT ALL
        SELECT * FROM function_seat_actual
    ) OR EXISTS (
        SELECT * FROM function_seat_actual
        EXCEPT ALL
        SELECT * FROM function_seat_expected
    ) THEN
        RAISE EXCEPTION 'FAIL: Incorrect seat map results';
    END IF;

    RAISE NOTICE
        'PASS: All seat maps match expected results (% records)',
        (SELECT COUNT(*) FROM function_seat_actual);

    IF EXISTS (
        SELECT 1
        FROM performance p
        WHERE (
            SELECT COUNT(*)
            FROM function_seat_actual a
            WHERE a.performance_id = p.performance_id
        ) <> (
            SELECT COUNT(*)
            FROM seat s
            JOIN section sec
                ON sec.section_id = s.section_id
            WHERE sec.hall_id = p.hall_id
        )
    ) THEN
        RAISE EXCEPTION 'FAIL: Seat map does not match hall capacity';
    END IF;

    RAISE NOTICE 'PASS: Every seat map matches hall capacity';
END;
$$;


-- TEST 2: Validate every stored booking total.

DO $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM booking b
        WHERE ticket.booking_total(b.booking_id)
              IS DISTINCT FROM b.total_amount
    ) THEN
        RAISE EXCEPTION 'FAIL: Incorrect booking totals';
    END IF;

    RAISE NOTICE
        'PASS: All % booking totals match stored totals',
        (SELECT COUNT(*) FROM booking);
END;
$$;


-- TEST 3: Validate remaining promotion quota.

DO $$
BEGIN
    IF EXISTS (
        SELECT pc.promo_code_id
        FROM promo_code pc
        LEFT JOIN promo_redemption pr
            ON pr.promo_code_id = pc.promo_code_id
        GROUP BY pc.promo_code_id, pc.max_redemptions
        HAVING ticket.promo_uses_left(pc.promo_code_id)
            <> GREATEST(
                pc.max_redemptions - COUNT(pr.booking_id),
                0
            )
    ) THEN
        RAISE EXCEPTION 'FAIL: Incorrect promotion quota';
    END IF;

    RAISE NOTICE
        'PASS: Remaining usage verified for all % promo codes',
        (SELECT COUNT(*) FROM promo_code);
END;
$$;


-- TESTS 4-8: Controlled booking and promotion fixtures.

DO $$
DECLARE
    v_booking_id INTEGER := -1701;
    v_promo_id INTEGER := -1701;
    v_performance_id INTEGER;
    v_customer_id INTEGER;
    v_held_at TIMESTAMP;
    v_seats INTEGER[];
BEGIN
    SELECT p.performance_id, p.start_time - INTERVAL '1 day'
    INTO v_performance_id, v_held_at
    FROM performance p
    WHERE (
        SELECT COUNT(*)
        FROM seat_status ss
        WHERE ss.performance_id = p.performance_id
          AND ss.status = 'AVAILABLE'
    ) >= 2
    ORDER BY p.performance_id
    LIMIT 1;

    SELECT MIN(customer_id)
    INTO v_customer_id
    FROM customer;

    SELECT ARRAY(
        SELECT ss.seat_id
        FROM seat_status ss
        WHERE ss.performance_id = v_performance_id
          AND ss.status = 'AVAILABLE'
        ORDER BY ss.seat_id
        LIMIT 2
    )
    INTO v_seats;

    IF v_performance_id IS NULL
       OR v_customer_id IS NULL
       OR cardinality(v_seats) <> 2
    THEN
        RAISE EXCEPTION 'FAIL: Unable to prepare test fixture';
    END IF;

    INSERT INTO booking (
        booking_id,
        customer_id,
        performance_id,
        channel,
        status,
        held_at
    )
    VALUES (
        v_booking_id,
        v_customer_id,
        v_performance_id,
        'ONLINE',
        'HELD',
        v_held_at
    );

    IF ticket.booking_total(v_booking_id)
       IS DISTINCT FROM 0.00 THEN
        RAISE EXCEPTION 'FAIL: Empty booking total';
    END IF;

    RAISE NOTICE 'PASS: Empty booking total is 0.00';

    INSERT INTO booking_line (
        booking_id, line_no, seat_id, ticket_price
    )
    VALUES
        (v_booking_id, 1, v_seats[1], 100.00),
        (v_booking_id, 2, v_seats[2], 200.00);

    IF ticket.booking_total(v_booking_id)
       IS DISTINCT FROM 384.00 THEN
        RAISE EXCEPTION 'FAIL: Service fee or VAT calculation';
    END IF;

    RAISE NOTICE
        'PASS: Booking without promotion total is 384.00 TRY';

    INSERT INTO promo_code (
        promo_code_id,
        code,
        discount_percent,
        valid_from,
        valid_until,
        max_redemptions
    )
    VALUES (
        v_promo_id,
        'TEST_FN_20261217',
        10,
        v_held_at - INTERVAL '1 day',
        v_held_at + INTERVAL '1 day',
        1
    );

    IF ticket.promo_uses_left(v_promo_id)
       IS DISTINCT FROM 1 THEN
        RAISE EXCEPTION 'FAIL: Unused promotion quota';
    END IF;

    RAISE NOTICE 'PASS: Unused promo has one redemption remaining';

    INSERT INTO promo_redemption (
        booking_id,
        promo_code_id,
        redeemed_at,
        discount_amount
    )
    VALUES (
        v_booking_id,
        v_promo_id,
        v_held_at,
        30.00
    );

    IF ticket.booking_total(v_booking_id)
       IS DISTINCT FROM 348.00 THEN
        RAISE EXCEPTION 'FAIL: Discount calculation';
    END IF;

    RAISE NOTICE
        'PASS: Discounted booking total is 348.00 TRY';

    IF ticket.promo_uses_left(v_promo_id)
       IS DISTINCT FROM 0 THEN
        RAISE EXCEPTION 'FAIL: Exhausted promotion quota';
    END IF;

    RAISE NOTICE 'PASS: Exhausted promo has zero uses remaining';

    -- Lecturer feedback: December 19, 2026.

    DECLARE
        v_second_booking_id INTEGER := -1702;
        v_second_seat_id INTEGER;
        v_error_state TEXT;
        v_error_constraint TEXT;
    BEGIN

        SELECT seat_id
        INTO v_second_seat_id
        FROM seat_status
        WHERE performance_id = v_performance_id
          AND status = 'AVAILABLE'
          AND seat_id <> ALL(v_seats)
        ORDER BY seat_id
        LIMIT 1;

        IF v_second_seat_id IS NULL THEN
            RAISE EXCEPTION 'FAIL: Missing test seat';
        END IF;

        RAISE NOTICE
            'Remaining promo uses before second transaction: %',
            ticket.promo_uses_left(v_promo_id);

        BEGIN

            INSERT INTO booking (
                booking_id, customer_id, performance_id,
                channel, status, held_at
            )
            VALUES (
                v_second_booking_id, v_customer_id,
                v_performance_id, 'ONLINE', 'HELD', v_held_at
            );

            INSERT INTO booking_line (
                booking_id, line_no, seat_id, ticket_price
            )
            VALUES (
                v_second_booking_id, 1,
                v_second_seat_id, 100.00
            );

            INSERT INTO promo_redemption (
                booking_id, promo_code_id,
                redeemed_at, discount_amount
            )
            VALUES (
                v_second_booking_id, v_promo_id,
                v_held_at, 10.00
            );

            RAISE EXCEPTION
                'FAIL: Exhausted promotion accepted';

        EXCEPTION
            WHEN check_violation THEN

                GET STACKED DIAGNOSTICS
                    v_error_state = RETURNED_SQLSTATE,
                    v_error_constraint = CONSTRAINT_NAME;

                IF v_error_constraint IS DISTINCT FROM
                   'promo_redemption_limit' THEN
                    RAISE;
                END IF;

                RAISE NOTICE
                    'PASS: Second promotion redemption rejected';

                RAISE NOTICE
                    'SQLSTATE: %, constraint: %',
                    v_error_state, v_error_constraint;
        END;

        IF EXISTS (
            SELECT 1 FROM booking
            WHERE booking_id = v_second_booking_id
        ) OR EXISTS (
            SELECT 1 FROM booking_line
            WHERE booking_id = v_second_booking_id
        ) OR EXISTS (
            SELECT 1 FROM promo_redemption
            WHERE booking_id = v_second_booking_id
        ) THEN
            RAISE EXCEPTION
                'FAIL: Failed transaction left partial records';
        END IF;

        IF NOT EXISTS (
            SELECT 1 FROM promo_redemption
            WHERE booking_id = v_booking_id
              AND promo_code_id = v_promo_id
              AND discount_amount = 30.00
        ) THEN
            RAISE EXCEPTION
                'FAIL: Original redemption was lost';
        END IF;

        IF (
            SELECT COUNT(*) FROM promo_redemption
            WHERE promo_code_id = v_promo_id
        ) <> 1 THEN
            RAISE EXCEPTION 'FAIL: Incorrect redemption count';
        END IF;

        IF ticket.promo_uses_left(v_promo_id)
           IS DISTINCT FROM 0 THEN
            RAISE EXCEPTION 'FAIL: Remaining quota changed';
        END IF;

        RAISE NOTICE
            'PASS: Failed transaction left no partial records';

        RAISE NOTICE
            'PASS: Original successful redemption preserved';

        RAISE NOTICE
            'PASS: Second transaction rejected; remaining promo uses = %',
            ticket.promo_uses_left(v_promo_id);

    END;


    -- BR4: current price list does not affect booked prices.

    UPDATE price_list
    SET price = price + 50
    WHERE performance_id = v_performance_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'FAIL: No price list updated';
    END IF;

    IF ticket.booking_total(v_booking_id)
       IS DISTINCT FROM 348.00 THEN
        RAISE EXCEPTION 'FAIL: Historical booking price changed';
    END IF;

    RAISE NOTICE
        'PASS: Price list changes do not affect booked ticket prices';

    IF EXISTS (
        SELECT 1
        FROM ticket.seat_map(v_performance_id) m
        JOIN ticket_category tc
            ON tc.category_code = m.category
        JOIN price_list pl
            ON pl.category_id = tc.category_id
           AND pl.performance_id = v_performance_id
        WHERE m.price IS DISTINCT FROM pl.price
    ) THEN
        RAISE EXCEPTION 'FAIL: Seat map ignores current prices';
    END IF;

    RAISE NOTICE 'PASS: Seat map reflects current prices';
END;
$$;


-- TEST 9: Reject nonexistent and NULL identifiers.

DO $$
DECLARE
    v_invalid INTEGER;
BEGIN
    FOREACH v_invalid IN ARRAY ARRAY[
        NULL::INTEGER,
        -2147483648
    ]
    LOOP
        BEGIN
            PERFORM * FROM ticket.seat_map(v_invalid);
            RAISE EXCEPTION 'FAIL: Invalid performance accepted';
        EXCEPTION
            WHEN invalid_parameter_value THEN
                RAISE NOTICE
                    'PASS: seat_map rejects invalid ID (%)',
                    v_invalid;
        END;

        BEGIN
            PERFORM ticket.booking_total(v_invalid);
            RAISE EXCEPTION 'FAIL: Invalid booking accepted';
        EXCEPTION
            WHEN invalid_parameter_value THEN
                RAISE NOTICE
                    'PASS: booking_total rejects invalid ID (%)',
                    v_invalid;
        END;

        BEGIN
            PERFORM ticket.promo_uses_left(v_invalid);
            RAISE EXCEPTION 'FAIL: Invalid promotion accepted';
        EXCEPTION
            WHEN invalid_parameter_value THEN
                RAISE NOTICE
                    'PASS: promo_uses_left rejects invalid ID (%)',
                    v_invalid;
        END;
    END LOOP;
END;
$$;

ROLLBACK;

\echo 'SUCCESS: All required SQL function tests passed.'