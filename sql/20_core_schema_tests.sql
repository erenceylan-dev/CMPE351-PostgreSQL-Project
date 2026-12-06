-- ============================================
-- CMPE 351 - Core Schema Constraint Tests
-- Milestone 2
-- ============================================

BEGIN;

SET search_path TO ticket, public;

DO $$
DECLARE
    v_venue_id INTEGER;
    v_hall_id INTEGER;
    v_category_id INTEGER;
    v_section_id INTEGER;
BEGIN

    -- Positive test
    INSERT INTO venue (name, city, address)
    VALUES ('Test Venue', 'Istanbul', 'Test Address')
    RETURNING venue_id INTO v_venue_id;

    INSERT INTO hall (venue_id, name)
    VALUES (v_venue_id, 'Test Hall')
    RETURNING hall_id INTO v_hall_id;

    INSERT INTO ticket_category (category_code, name)
    VALUES ('TEST', 'Test Category')
    RETURNING category_id INTO v_category_id;

    INSERT INTO section (hall_id, category_id, name)
    VALUES (v_hall_id, v_category_id, 'Test Section')
    RETURNING section_id INTO v_section_id;

    INSERT INTO seat (section_id, row_label, seat_number)
    VALUES (v_section_id, 'A', 1);

    RAISE NOTICE 'PASS: Valid records accepted';

    -- Primary key test
    BEGIN
        INSERT INTO venue (venue_id, name, city, address)
        VALUES (v_venue_id, 'Duplicate', 'Ankara', 'Address');

        RAISE EXCEPTION 'FAIL: Duplicate primary key accepted';
    EXCEPTION
        WHEN unique_violation THEN
            RAISE NOTICE 'PASS: Primary key constraint';
    END;

    -- Foreign key test
    BEGIN
        INSERT INTO hall (venue_id, name)
        VALUES (-1, 'Invalid Hall');

        RAISE EXCEPTION 'FAIL: Invalid foreign key accepted';
    EXCEPTION
        WHEN foreign_key_violation THEN
            RAISE NOTICE 'PASS: Foreign key constraint';
    END;

    -- Unique constraint test
    BEGIN
        INSERT INTO seat (section_id, row_label, seat_number)
        VALUES (v_section_id, 'A', 1);

        RAISE EXCEPTION 'FAIL: Duplicate seat accepted';
    EXCEPTION
        WHEN unique_violation THEN
            RAISE NOTICE 'PASS: Unique seat constraint';
    END;

    -- Check constraint test
    BEGIN
        INSERT INTO seat (section_id, row_label, seat_number)
        VALUES (v_section_id, 'A', -1);

        RAISE EXCEPTION 'FAIL: Invalid seat number accepted';
    EXCEPTION
        WHEN check_violation THEN
            RAISE NOTICE 'PASS: Check constraint';
    END;

    -- Not null test
    BEGIN
        INSERT INTO venue (name, city, address)
        VALUES (NULL, 'Istanbul', 'Address');

        RAISE EXCEPTION 'FAIL: NULL value accepted';
    EXCEPTION
        WHEN not_null_violation THEN
            RAISE NOTICE 'PASS: Not null constraint';
    END;

    -- Delete restriction test
    BEGIN
        DELETE FROM venue
        WHERE venue_id = v_venue_id;

        RAISE EXCEPTION 'FAIL: Referenced venue deleted';
    EXCEPTION
        WHEN foreign_key_violation THEN
            RAISE NOTICE 'PASS: ON DELETE RESTRICT';
    END;

    -- Organizer financial constraint test
    BEGIN
        INSERT INTO organizer (
            name, email, commission_rate, contract_fee
        )
        VALUES (
            'Test Organizer', 'test@example.com', 110, 1000
        );

        RAISE EXCEPTION 'FAIL: Invalid commission accepted';
    EXCEPTION
        WHEN check_violation THEN
            RAISE NOTICE 'PASS: Commission rate constraint';
    END;

    RAISE NOTICE 'SUCCESS: All core schema tests passed';

END;
$$;

ROLLBACK;