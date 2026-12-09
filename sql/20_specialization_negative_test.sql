-- CMPE 351 - Event Specialization Negative Test
-- Lecturer feedback: 9 December 2026

\set ON_ERROR_STOP on

BEGIN;

SET search_path TO ticket, public;

-- Verify the original event and subtype counts.

SELECT
    (SELECT COUNT(*) FROM event) AS events,
    (SELECT COUNT(*) FROM concert) AS concerts,
    (SELECT COUNT(*) FROM theatre_play) AS theatre_plays,
    (SELECT COUNT(*) FROM film_screening) AS film_screenings;

-- Temporarily remove exactly one concert subtype.

DELETE FROM concert
WHERE event_id = (
    SELECT MIN(event_id)
    FROM concert
)
RETURNING event_id AS removed_subtype_event_id;

-- Verify that the parent event count remains unchanged.

SELECT
    (SELECT COUNT(*) FROM event) AS events,
    (SELECT COUNT(*) FROM concert) AS concerts,
    (SELECT COUNT(*) FROM theatre_play) AS theatre_plays,
    (SELECT COUNT(*) FROM film_screening) AS film_screenings;

-- Execute the original sample data verification.
-- All minimum volume checks should pass.
-- Event specialization must raise the expected exception.

\ir 20_seed_data_tests.sql

-- Reaching this point indicates an unexpected result.

ROLLBACK;

DO $$
BEGIN
    RAISE EXCEPTION
        'UNEXPECTED RESULT: Invalid specialization was accepted';
END;
$$;