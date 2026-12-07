-- CMPE 351 - Comparative Seat Uniqueness Test
-- Lecturer feedback: 7 December 2026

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
    v_performance1 INTEGER;
    v_performance2 INTEGER;
    v_constraint TEXT;
BEGIN

    INSERT INTO venue (name, city, address)
    VALUES ('Comparison Venue', 'Istanbul', 'Test Address')
    RETURNING venue_id INTO v_venue;

    INSERT INTO hall (venue_id, name)
    VALUES (v_venue, 'Comparison Hall')
    RETURNING hall_id INTO v_hall;

    INSERT INTO ticket_category (category_code, name)
    VALUES ('CMPTEST', 'Comparison Category')
    RETURNING category_id INTO v_category;

    INSERT INTO section (hall_id, category_id, name)
    VALUES (v_hall, v_category, 'Main Section')
    RETURNING section_id INTO v_section;

    INSERT INTO seat (section_id, row_label, seat_number)
    VALUES (v_section, 'A', 12)
    RETURNING seat_id INTO v_seat;

    INSERT INTO organizer (name, email)
    VALUES ('Comparison Organizer', 'comparison@example.com')
    RETURNING organizer_id INTO v_organizer;

    INSERT INTO event (organizer_id, title, event_type)
    VALUES (v_organizer, 'Comparison Concert', 'CONCERT')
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
    RETURNING performance_id INTO v_performance1;

    INSERT INTO performance (
        event_id, hall_id, start_time, end_time, seats_remaining
    )
    VALUES (
        v_event, v_hall,
        '2026-12-21 18:00:00',
        '2026-12-21 20:00:00', 1
    )
    RETURNING performance_id INTO v_performance2;

    -- Positive case: same local seat in first performance.

    INSERT INTO seat_status (performance_id, seat_id, status)
    VALUES (v_performance1, v_seat, 'AVAILABLE');

    RAISE NOTICE 'PASS: Seat A12 accepted in performance 1';

    -- Positive case: same local seat in second performance.

    INSERT INTO seat_status (performance_id, seat_id, status)
    VALUES (v_performance2, v_seat, 'AVAILABLE');

    RAISE NOTICE 'PASS: Seat A12 accepted in performance 2';

    IF (
        SELECT COUNT(*)
        FROM seat_status
        WHERE seat_id = v_seat
          AND performance_id IN (v_performance1, v_performance2)
    ) <> 2 THEN
        RAISE EXCEPTION 'FAIL: Expected two independent seat records';
    END IF;

    -- Negative case: duplicate seat in the same performance.

    BEGIN

        INSERT INTO seat_status (
            performance_id, seat_id, status
        )
        VALUES (
            v_performance1, v_seat, 'AVAILABLE'
        );

        RAISE EXCEPTION
            'FAIL: Duplicate seat accepted in the same performance';

    EXCEPTION
        WHEN unique_violation THEN

            GET STACKED DIAGNOSTICS
                v_constraint = CONSTRAINT_NAME;

            IF v_constraint <> 'pk_seat_status' THEN
                RAISE EXCEPTION
                    'FAIL: Unexpected constraint: %', v_constraint;
            END IF;

            RAISE NOTICE
                'PASS: Duplicate A12 rejected in performance 1';

            RAISE NOTICE
                'Violated constraint: %', v_constraint;

            RAISE NOTICE
                'SQLSTATE: 23505';

    END;

    RAISE NOTICE
        'SUCCESS: Comparative seat uniqueness test passed';

END;
$$;

ROLLBACK;