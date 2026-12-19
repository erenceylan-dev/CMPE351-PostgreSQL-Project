-- CMPE 351 - Final Stored Procedures
-- December 19, 2026

BEGIN;

-- Permit valid seat swaps within one booking during a move.
ALTER TABLE ticket.booking_line
DROP CONSTRAINT IF EXISTS uq_booking_seat;

ALTER TABLE ticket.booking_line
ADD CONSTRAINT uq_booking_seat
UNIQUE (booking_id, seat_id)
DEFERRABLE INITIALLY IMMEDIATE;


-- Procedure 1: Hold seats.

CREATE OR REPLACE PROCEDURE ticket.hold_seats(
    booking_id INTEGER,
    seat_ids INTEGER[]
)
LANGUAGE plpgsql
SET search_path = pg_catalog, ticket, pg_temp
AS $$
DECLARE
    v_booking ticket.booking%ROWTYPE;
    v_seat_id INTEGER;
    v_status ticket.seat_state;
    v_line_no INTEGER;
BEGIN
    SELECT * INTO v_booking
    FROM ticket.booking b
    WHERE b.booking_id = $1
    FOR UPDATE;

    IF NOT FOUND OR v_booking.status <> 'HELD' THEN
        RAISE EXCEPTION 'A held booking is required';
    END IF;

    IF v_booking.held_at < clock_timestamp() - INTERVAL '10 minutes'
       OR v_booking.held_at > clock_timestamp() THEN
        RAISE EXCEPTION 'Booking hold expired or invalid';
    END IF;

    IF $2 IS NULL OR cardinality($2) = 0
       OR array_ndims($2) <> 1
       OR array_position($2, NULL) IS NOT NULL
       OR cardinality($2) <> (
           SELECT COUNT(DISTINCT x) FROM unnest($2) AS u(x)
       ) THEN
        RAISE EXCEPTION 'Invalid or duplicate seat list';
    END IF;

    PERFORM 1
    FROM ticket.performance p
    WHERE p.performance_id = v_booking.performance_id
    FOR UPDATE;

    SELECT COALESCE(MAX(bl.line_no), 0)
    INTO v_line_no
    FROM ticket.booking_line bl
    WHERE bl.booking_id = $1;

    FOREACH v_seat_id IN ARRAY $2 LOOP

        SELECT ss.status INTO v_status
        FROM ticket.seat_status ss
        WHERE ss.performance_id = v_booking.performance_id
          AND ss.seat_id = v_seat_id
        FOR UPDATE;

        IF NOT FOUND OR v_status <> 'AVAILABLE' THEN
            RAISE EXCEPTION
                'Seat % is not available for performance %',
                v_seat_id, v_booking.performance_id;
        END IF;

        v_line_no := v_line_no + 1;

        INSERT INTO ticket.booking_line (
            booking_id, line_no, seat_id, ticket_price
        )
        VALUES (
            $1, v_line_no, v_seat_id, NULL
        );

        INSERT INTO ticket.seat_status_history (
            performance_id, seat_id, booking_id,
            old_status, new_status, changed_at
        )
        VALUES (
            v_booking.performance_id, v_seat_id, $1,
            'AVAILABLE', 'HELD', clock_timestamp()
        );

    END LOOP;
END;
$$;


-- Procedure 2: Confirm a booking.
-- The status trigger enforces BR2 and creates SOLD history.

CREATE OR REPLACE PROCEDURE ticket.confirm_booking(
    booking_id INTEGER
)
LANGUAGE plpgsql
SET search_path = pg_catalog, ticket, pg_temp
AS $$
BEGIN
    UPDATE ticket.booking b
    SET status = 'CONFIRMED'
    WHERE b.booking_id = $1
      AND b.status = 'HELD';

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking % cannot be confirmed', $1;
    END IF;
END;
$$;


-- Procedure 3: Check in one ticket.
-- Door staff ID is supplied in the transaction context.

CREATE OR REPLACE PROCEDURE ticket.check_in_ticket(
    booking_id INTEGER,
    line_no INTEGER,
    gate TEXT
)
LANGUAGE plpgsql
SET search_path = pg_catalog, ticket, pg_temp
AS $$
DECLARE
    v_staff_id INTEGER;
BEGIN
    v_staff_id := NULLIF(
        current_setting('ticket.staff_id', TRUE), ''
    )::INTEGER;

    IF v_staff_id IS NULL THEN
        RAISE EXCEPTION 'Door staff context is required';
    END IF;

    IF $3 IS NULL OR length(trim($3)) = 0 THEN
        RAISE EXCEPTION 'Gate must be specified';
    END IF;

    INSERT INTO ticket.check_in (
        booking_id, line_no, staff_id, gate, checked_in_at
    )
    VALUES (
        $1, $2, v_staff_id, $3, clock_timestamp()
    );
END;
$$;


-- Procedure 4: Move confirmed booking to another performance.
-- New seat array positions correspond to booking line numbers.

CREATE OR REPLACE PROCEDURE ticket.move_booking(
    booking_id INTEGER,
    new_performance_id INTEGER,
    new_seat_ids INTEGER[]
)
LANGUAGE plpgsql
SET search_path = pg_catalog, ticket, pg_temp
AS $$
DECLARE
    v_booking ticket.booking%ROWTYPE;
    v_old_event INTEGER;
    v_new_event INTEGER;
    v_line_count INTEGER;
    v_max_line INTEGER;
    v_old_category INTEGER;
    v_new_category INTEGER;
    v_new_seat INTEGER;
    r RECORD;
BEGIN
    SELECT * INTO v_booking
    FROM ticket.booking b
    WHERE b.booking_id = $1
    FOR UPDATE;

    IF NOT FOUND OR v_booking.status <> 'CONFIRMED' THEN
        RAISE EXCEPTION 'Only confirmed bookings can be moved';
    END IF;

    IF $2 IS NULL OR $2 = v_booking.performance_id THEN
        RAISE EXCEPTION 'A different performance is required';
    END IF;

    PERFORM p.performance_id
    FROM ticket.performance p
    WHERE p.performance_id IN (v_booking.performance_id, $2)
    ORDER BY p.performance_id
    FOR UPDATE;

    SELECT p.event_id INTO v_old_event
    FROM ticket.performance p
    WHERE p.performance_id = v_booking.performance_id;

    SELECT p.event_id INTO v_new_event
    FROM ticket.performance p
    WHERE p.performance_id = $2;

    IF v_new_event IS NULL
       OR v_new_event IS DISTINCT FROM v_old_event THEN
        RAISE EXCEPTION 'Target performance must belong to the same event';
    END IF;

    SELECT COUNT(*), MAX(bl.line_no)
    INTO v_line_count, v_max_line
    FROM ticket.booking_line bl
    WHERE bl.booking_id = $1;

    IF v_line_count = 0
       OR v_max_line <> v_line_count
       OR $3 IS NULL
       OR array_ndims($3) <> 1
       OR array_lower($3, 1) <> 1
       OR cardinality($3) <> v_line_count
       OR array_position($3, NULL) IS NOT NULL
       OR cardinality($3) <> (
           SELECT COUNT(DISTINCT x) FROM unnest($3) AS u(x)
       ) THEN
        RAISE EXCEPTION 'Invalid target seat array';
    END IF;

    -- Validate all target seats and categories before moving.

    FOR r IN
        SELECT bl.line_no, bl.seat_id
        FROM ticket.booking_line bl
        WHERE bl.booking_id = $1
        ORDER BY bl.line_no
    LOOP
        v_new_seat := $3[r.line_no];

        SELECT sec.category_id INTO v_old_category
        FROM ticket.seat s
        JOIN ticket.section sec ON sec.section_id = s.section_id
        WHERE s.seat_id = r.seat_id;

        SELECT sec.category_id INTO v_new_category
        FROM ticket.seat s
        JOIN ticket.section sec ON sec.section_id = s.section_id
        JOIN ticket.performance p ON p.hall_id = sec.hall_id
        WHERE s.seat_id = v_new_seat
          AND p.performance_id = $2;

        IF v_new_category IS DISTINCT FROM v_old_category THEN
            RAISE EXCEPTION 'Target seat has an incorrect category';
        END IF;

        IF NOT EXISTS (
            SELECT 1
            FROM ticket.seat_status ss
            WHERE ss.performance_id = $2
              AND ss.seat_id = v_new_seat
              AND ss.status = 'AVAILABLE'
        ) THEN
            RAISE EXCEPTION 'Target seat % is unavailable', v_new_seat;
        END IF;

        IF NOT EXISTS (
            SELECT 1
            FROM ticket.seat_status ss
            WHERE ss.performance_id = v_booking.performance_id
              AND ss.seat_id = r.seat_id
              AND ss.booking_id = $1
              AND ss.status = 'SOLD'
        ) THEN
            RAISE EXCEPTION 'Original sold seat is missing';
        END IF;
    END LOOP;

    -- Release original seats.

    INSERT INTO ticket.seat_status_history (
        performance_id, seat_id, booking_id,
        old_status, new_status, changed_at
    )
    SELECT
        v_booking.performance_id, bl.seat_id, $1,
        'SOLD', 'AVAILABLE', clock_timestamp()
    FROM ticket.booking_line bl
    WHERE bl.booking_id = $1
    ORDER BY bl.seat_id;

    -- Update booking and seat references without repricing.

    UPDATE ticket.booking b
    SET performance_id = $2
    WHERE b.booking_id = $1;

    UPDATE ticket.booking_line bl
    SET seat_id = $3[bl.line_no]
    WHERE bl.booking_id = $1;

    -- Sell the replacement seats.

    INSERT INTO ticket.seat_status_history (
        performance_id, seat_id, booking_id,
        old_status, new_status, changed_at
    )
    SELECT
        $2, bl.seat_id, $1,
        'AVAILABLE', 'SOLD', clock_timestamp()
    FROM ticket.booking_line bl
    WHERE bl.booking_id = $1
    ORDER BY bl.seat_id;
END;
$$;

COMMIT;