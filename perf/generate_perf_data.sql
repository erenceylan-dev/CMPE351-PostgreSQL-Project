-- CMPE 351 - Performance Data Generator
-- S4 Event Ticketing
-- Dedicated performance database only.
-- Generates 300000 additional coherent seat history records.

BEGIN;

SET search_path TO ticket, public;

DO $$
BEGIN
    IF current_database() !~ '^ladin_tickets_perf_' THEN
        RAISE EXCEPTION
            'Performance generator requires a dedicated performance database';
    END IF;
END;
$$;

CREATE TEMP TABLE perf_baseline AS
SELECT COUNT(*) AS row_count
FROM seat_status_history;

CREATE TEMP TABLE perf_candidates AS
WITH latest AS (
    SELECT DISTINCT ON (performance_id, seat_id)
        performance_id,
        seat_id,
        new_status,
        booking_id,
        changed_at
    FROM seat_status_history
    ORDER BY performance_id, seat_id,
             changed_at DESC, history_id DESC
)
SELECT
    s.performance_id,
    s.seat_id,
    l.changed_at AS base_time
FROM seat_status s
JOIN latest l
    USING (performance_id, seat_id)
WHERE s.status = 'AVAILABLE'
  AND s.booking_id IS NULL
  AND l.new_status = 'AVAILABLE'
  AND l.booking_id IS NULL
ORDER BY s.performance_id, s.seat_id
LIMIT 12500;

DO $$
BEGIN
    IF (SELECT COUNT(*) FROM perf_candidates) <> 12500 THEN
        RAISE EXCEPTION 'FAIL: Insufficient available seats';
    END IF;

    RAISE NOTICE 'PASS: 12500 eligible seat keys selected';
END;
$$;

-- Controlled bulk loading in an isolated benchmark database.
-- Each seat receives 12 complete AVAILABLE/BLOCKED cycles.
-- The final state remains AVAILABLE.
-- Other constraints, including foreign keys, remain active.

ALTER TABLE seat_status_history
    DISABLE TRIGGER trg_apply_seat_history;

INSERT INTO seat_status_history (
    performance_id,
    seat_id,
    booking_id,
    old_status,
    new_status,
    changed_at
)
SELECT
    c.performance_id,
    c.seat_id,
    NULL,
    CASE
        WHEN g.n % 2 = 1 THEN 'AVAILABLE'::seat_state
        ELSE 'BLOCKED'::seat_state
    END,
    CASE
        WHEN g.n % 2 = 1 THEN 'BLOCKED'::seat_state
        ELSE 'AVAILABLE'::seat_state
    END,
    c.base_time + g.n * INTERVAL '1 second'
FROM perf_candidates c
CROSS JOIN generate_series(1, 24) AS g(n);

ALTER TABLE seat_status_history
    ENABLE TRIGGER trg_apply_seat_history;

DO $$
DECLARE
    v_added BIGINT;
BEGIN
    SELECT COUNT(*) - (SELECT row_count FROM perf_baseline)
    INTO v_added
    FROM seat_status_history;

    IF v_added <> 300000 THEN
        RAISE EXCEPTION 'FAIL: Expected 300000 new rows, got %',
            v_added;
    END IF;

    RAISE NOTICE 'PASS: 300000 additional history rows generated';

    IF EXISTS (
        SELECT 1
        FROM (
            SELECT
                h.old_status,
                LAG(h.new_status) OVER (
                    PARTITION BY h.performance_id, h.seat_id
                    ORDER BY h.changed_at, h.history_id
                ) AS previous_status
            FROM seat_status_history h
            JOIN perf_candidates c
                USING (performance_id, seat_id)
            WHERE h.changed_at >= c.base_time
        ) transitions
        WHERE previous_status IS NOT NULL
          AND old_status IS DISTINCT FROM previous_status
    ) THEN
        RAISE EXCEPTION 'FAIL: Discontinuous history';
    END IF;

    RAISE NOTICE 'PASS: Generated history transitions are consistent';

    IF EXISTS (
        WITH latest AS (
            SELECT DISTINCT ON (performance_id, seat_id)
                performance_id, seat_id, new_status
            FROM seat_status_history
            ORDER BY performance_id, seat_id,
                     changed_at DESC, history_id DESC
        )
        SELECT 1
        FROM seat_status s
        LEFT JOIN latest l
            USING (performance_id, seat_id)
        WHERE s.status IS DISTINCT FROM l.new_status
    ) THEN
        RAISE EXCEPTION 'FAIL: Latest history does not match current status';
    END IF;

    RAISE NOTICE 'PASS: Latest history matches current seat status';

    IF EXISTS (
        SELECT p.performance_id
        FROM performance p
        LEFT JOIN seat_status s
            ON s.performance_id = p.performance_id
        GROUP BY p.performance_id, p.seats_remaining
        HAVING p.seats_remaining <>
            COUNT(*) FILTER (WHERE s.status = 'AVAILABLE')
    ) THEN
        RAISE EXCEPTION 'FAIL: Invalid available seat counter';
    END IF;

    RAISE NOTICE 'PASS: Available seat counters remain consistent';
END;
$$;

SELECT
    (SELECT row_count FROM perf_baseline) AS original_rows,
    COUNT(*) AS final_rows,
    COUNT(*) - (SELECT row_count FROM perf_baseline) AS added_rows
FROM seat_status_history;

COMMIT;

ANALYZE ticket.seat_status_history;

\echo SUCCESS: Performance data generated and verified.