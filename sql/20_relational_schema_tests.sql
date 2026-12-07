-- CMPE 351 - Relational Schema Constraint Tests
-- Milestone 2 - 7 December 2026

BEGIN;

SET search_path TO ticket, public;

DO $$
DECLARE
    v_venue INTEGER;
    v_hall INTEGER;
    v_category INTEGER;
    v_section INTEGER;
    v_seat INTEGER;
    v_organizer INTEGER;
    v_event INTEGER;
    v_performance INTEGER;
    v_customer INTEGER;
    v_booking INTEGER;
    v_staff INTEGER;
    v_promo INTEGER;
BEGIN

    -- Create valid test fixtures.

    INSERT INTO venue (name, city, address)
    VALUES ('Relational Test Venue', 'Istanbul', 'Test Address')
    RETURNING venue_id INTO v_venue;

    INSERT INTO hall (venue_id, name)
    VALUES (v_venue, 'Test Hall')
    RETURNING hall_id INTO v_hall;

    INSERT INTO ticket_category (category_code, name)
    VALUES ('RELTEST', 'Test Category')
    RETURNING category_id INTO v_category;

    INSERT INTO section (hall_id, category_id, name)
    VALUES (v_hall, v_category, 'Test Section')
    RETURNING section_id INTO v_section;

    INSERT INTO seat (section_id, row_label, seat_number)
    VALUES (v_section, 'B', 1)
    RETURNING seat_id INTO v_seat;

    INSERT INTO organizer (name, email)
    VALUES ('Test Organizer', 'relorganizer@example.com')
    RETURNING organizer_id INTO v_organizer;

    INSERT INTO event (organizer_id, title, event_type)
    VALUES (v_organizer, 'Test Concert', 'CONCERT')
    RETURNING event_id INTO v_event;

    INSERT INTO concert (event_id, artist, genre)
    VALUES (v_event, 'Test Artist', 'Rock');

    INSERT INTO performance (
        event_id, hall_id, start_time, end_time, seats_remaining
    )
    VALUES (
        v_event, v_hall,
        '2026-12-20 18:00:00',
        '2026-12-20 20:00:00', 1
    )
    RETURNING performance_id INTO v_performance;

    INSERT INTO customer (full_name, email, city)
    VALUES ('Test Customer', 'relcustomer@example.com', 'Istanbul')
    RETURNING customer_id INTO v_customer;

    INSERT INTO staff (venue_id, full_name, staff_role)
    VALUES (v_venue, 'Test Staff', 'DOOR_STAFF')
    RETURNING staff_id INTO v_staff;

    INSERT INTO booking (
        customer_id, performance_id, channel, status, total_amount
    )
    VALUES (
        v_customer, v_performance, 'ONLINE', 'HELD', 612
    )
    RETURNING booking_id INTO v_booking;

    INSERT INTO booking_line (
        booking_id, line_no, seat_id, ticket_price
    )
    VALUES (v_booking, 1, v_seat, 500);

    INSERT INTO price_list (performance_id, category_id, price)
    VALUES (v_performance, v_category, 500);

    INSERT INTO promo_code (
        code, discount_percent, valid_from,
        valid_until, max_redemptions
    )
    VALUES (
        'RELTEST10', 10,
        '2026-12-01', '2026-12-31', 100
    )
    RETURNING promo_code_id INTO v_promo;

    INSERT INTO seat_status (
        performance_id, seat_id, booking_id, status
    )
    VALUES (v_performance, v_seat, v_booking, 'HELD');

    RAISE NOTICE 'PASS: Valid relational records accepted';

    -- Test 1: Invalid performance duration.

    BEGIN
        UPDATE performance
        SET end_time = start_time
        WHERE performance_id = v_performance;

        RAISE EXCEPTION 'FAIL: Invalid performance duration accepted';
    EXCEPTION
        WHEN check_violation THEN
            RAISE NOTICE 'PASS: Invalid performance duration rejected';
    END;

    -- Test 2: Negative remaining seats.

    BEGIN
        UPDATE performance
        SET seats_remaining = -1
        WHERE performance_id = v_performance;

        RAISE EXCEPTION 'FAIL: Negative seat count accepted';
    EXCEPTION
        WHEN check_violation THEN
            RAISE NOTICE 'PASS: Negative seat count rejected';
    END;

    -- Test 3: Negative ticket price.

    BEGIN
        UPDATE price_list
        SET price = -100
        WHERE performance_id = v_performance
          AND category_id = v_category;

        RAISE EXCEPTION 'FAIL: Negative price accepted';
    EXCEPTION
        WHEN check_violation THEN
            RAISE NOTICE 'PASS: Negative price rejected';
    END;

    -- Test 4: Duplicate customer email.

    BEGIN
        INSERT INTO customer (full_name, email, city)
        VALUES (
            'Duplicate Customer',
            'relcustomer@example.com',
            'Ankara'
        );

        RAISE EXCEPTION 'FAIL: Duplicate email accepted';
    EXCEPTION
        WHEN unique_violation THEN
            RAISE NOTICE 'PASS: Duplicate customer email rejected';
    END;

    -- Test 5: Staff cannot supervise themselves.

    BEGIN
        UPDATE staff
        SET supervisor_id = v_staff
        WHERE staff_id = v_staff;

        RAISE EXCEPTION 'FAIL: Self supervision accepted';
    EXCEPTION
        WHEN check_violation THEN
            RAISE NOTICE 'PASS: Self supervision rejected';
    END;

    -- Test 6: Duplicate seat in the same booking.

    BEGIN
        INSERT INTO booking_line (
            booking_id, line_no, seat_id, ticket_price
        )
        VALUES (v_booking, 2, v_seat, 500);

        RAISE EXCEPTION 'FAIL: Duplicate booking seat accepted';
    EXCEPTION
        WHEN unique_violation THEN
            RAISE NOTICE 'PASS: Duplicate booking seat rejected';
    END;

    -- Test 7: Invalid promotion discount.

    BEGIN
        UPDATE promo_code
        SET discount_percent = 110
        WHERE promo_code_id = v_promo;

        RAISE EXCEPTION 'FAIL: Invalid discount accepted';
    EXCEPTION
        WHEN check_violation THEN
            RAISE NOTICE 'PASS: Invalid promotion discount rejected';
    END;

    -- Test 8: Negative payment amount.

    BEGIN
        INSERT INTO payment (booking_id, amount, payment_method)
        VALUES (v_booking, -100, 'CARD');

        RAISE EXCEPTION 'FAIL: Negative payment accepted';
    EXCEPTION
        WHEN check_violation THEN
            RAISE NOTICE 'PASS: Negative payment rejected';
    END;

    -- Test 9: Negative refund amount.

    BEGIN
        INSERT INTO refund (booking_id, amount, reason)
        VALUES (v_booking, -50, 'Test Refund');

        RAISE EXCEPTION 'FAIL: Negative refund accepted';
    EXCEPTION
        WHEN check_violation THEN
            RAISE NOTICE 'PASS: Negative refund rejected';
    END;

    -- Test 10: Referenced performance cannot be deleted.

    BEGIN
        DELETE FROM performance
        WHERE performance_id = v_performance;

        RAISE EXCEPTION 'FAIL: Referenced performance deleted';
    EXCEPTION
        WHEN foreign_key_violation THEN
            RAISE NOTICE 'PASS: Referenced performance protected';
    END;

    -- Test 11: Held seat must reference a booking.

    BEGIN
        UPDATE seat_status
        SET booking_id = NULL
        WHERE performance_id = v_performance
          AND seat_id = v_seat;

        RAISE EXCEPTION 'FAIL: Held seat without booking accepted';
    EXCEPTION
        WHEN check_violation THEN
            RAISE NOTICE 'PASS: Held seat requires booking';
    END;

    -- Test 12: Box-office booking requires staff.

    BEGIN
        UPDATE booking
        SET channel = 'BOX_OFFICE', staff_id = NULL
        WHERE booking_id = v_booking;

        RAISE EXCEPTION 'FAIL: Box-office booking without staff accepted';
    EXCEPTION
        WHEN check_violation THEN
            RAISE NOTICE 'PASS: Box-office booking requires staff';
    END;

    RAISE NOTICE 'SUCCESS: All relational schema tests passed';

END;
$$;

ROLLBACK;