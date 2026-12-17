-- CMPE 351 - Q14 Relational Division Tests
-- Extended on 12 December 2026
-- Feedback issue #10
-- Verify exact keys, not only result cardinality.

\set ON_ERROR_STOP on

BEGIN;

SET search_path TO ticket, public;

-- Use the actual Q14 query from 10_queries.sql.

CREATE TEMP VIEW q14_actual AS
SELECT staff_id, hall_id
FROM (
WITH selected_hall AS (
    SELECT hall_id
    FROM hall
    WHERE hall_id = 1
)
SELECT
    st.staff_id,
    st.full_name AS usher_name,
    h.hall_id,
    h.name AS hall_name,
    v.name AS venue_name,
    v.city
FROM staff st
CROSS JOIN selected_hall sh
JOIN hall h
    ON h.hall_id = sh.hall_id
JOIN venue v
    ON v.venue_id = h.venue_id
WHERE st.staff_role = 'USHER'
  AND EXISTS (
      SELECT 1
      FROM section sec
      WHERE sec.hall_id = h.hall_id
  )
  AND NOT EXISTS (
      SELECT 1
      FROM section sec
      WHERE sec.hall_id = h.hall_id
        AND NOT EXISTS (
            SELECT 1
            FROM usher_assignment ua
            JOIN performance p
                ON p.performance_id = ua.performance_id
            WHERE ua.staff_id = st.staff_id
              AND ua.section_id = sec.section_id
              AND p.hall_id = h.hall_id
        )
  )
ORDER BY st.staff_id
) AS result;

-- Select the demonstration hall and its sections.

CREATE TEMP TABLE q14_sections ON COMMIT DROP AS
SELECT
    section_id,
    ROW_NUMBER() OVER (
        ORDER BY section_id
    ) AS rn
FROM section
WHERE hall_id = 1;

-- Select two existing ushers with enough assignments
-- to cover every section of the same hall.

CREATE TEMP TABLE q14_candidates ON COMMIT DROP AS
SELECT
    staff_id,
    hall_id,
    ROW_NUMBER() OVER (
        ORDER BY staff_id
    ) AS slot
FROM (
    SELECT
        ua.staff_id,
        p.hall_id
    FROM usher_assignment ua
    JOIN performance p
        ON p.performance_id = ua.performance_id
    JOIN staff st
        ON st.staff_id = ua.staff_id
    WHERE st.staff_role = 'USHER'
      AND p.hall_id = 1
    GROUP BY ua.staff_id, p.hall_id
    HAVING COUNT(*) >= (
        SELECT COUNT(*) FROM q14_sections
    )
    ORDER BY ua.staff_id
    LIMIT 2
) AS candidates;

DO $$
BEGIN
    IF (SELECT COUNT(*) FROM q14_candidates) <> 2 THEN
        RAISE EXCEPTION
            'FAIL: Two suitable ushers are required';
    END IF;

    IF (SELECT COUNT(*) FROM q14_sections) < 2 THEN
        RAISE EXCEPTION
            'FAIL: Multiple hall sections are required';
    END IF;

    RAISE NOTICE
        'PASS: Two distinct usher candidates selected';
END;
$$;

\echo 'Selected test candidates'

SELECT * FROM q14_candidates ORDER BY slot;

-- Independently defined expected key set.

CREATE TEMP TABLE q14_expected (
    staff_id INTEGER NOT NULL,
    hall_id INTEGER NOT NULL,
    PRIMARY KEY (staff_id, hall_id)
) ON COMMIT DROP;

-- Compare actual and expected keys in both directions.
-- EXCEPT ALL also detects unexpected duplicate keys.

CREATE TEMP VIEW q14_key_differences AS

SELECT 'MISSING' AS difference, d.*
FROM (
    SELECT staff_id, hall_id FROM q14_expected

    EXCEPT ALL

    SELECT staff_id, hall_id FROM q14_actual
) AS d

UNION ALL

SELECT 'UNEXPECTED' AS difference, d.*
FROM (
    SELECT staff_id, hall_id FROM q14_actual

    EXCEPT ALL

    SELECT staff_id, hall_id FROM q14_expected
) AS d;

-- Reusable exact-key assertion.

CREATE FUNCTION pg_temp.q14_assert(p_case TEXT)
RETURNS VOID
LANGUAGE plpgsql
AS $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM q14_key_differences
    ) THEN
        RAISE EXCEPTION
            'FAIL: % - actual keys differ from expected keys',
            p_case;
    END IF;

    RAISE NOTICE
        'PASS: % - exact key set verified (% rows)',
        p_case,
        (SELECT COUNT(*) FROM q14_actual);
END;
$$;

-- Reconfigure assignments without adding or deleting rows.
-- The selected winner covers every section.
-- The other candidate covers only one section.

CREATE FUNCTION pg_temp.q14_set_winner(p_winner INTEGER)
RETURNS VOID
LANGUAGE plpgsql
AS $$
BEGIN
    WITH ranked_assignments AS (
        SELECT
            ua.staff_id,
            ua.performance_id,
            c.slot,
            ROW_NUMBER() OVER (
                PARTITION BY ua.staff_id
                ORDER BY p.start_time, p.performance_id
            ) AS rn
        FROM usher_assignment ua
        JOIN performance p
            ON p.performance_id = ua.performance_id
        JOIN q14_candidates c
            ON c.staff_id = ua.staff_id
           AND c.hall_id = p.hall_id
    )
    UPDATE usher_assignment ua
    SET section_id = sec.section_id
    FROM ranked_assignments ra
    JOIN q14_sections sec
        ON sec.rn = CASE
            WHEN ra.slot = p_winner THEN
                1 + (
                    (ra.rn - 1) %
                    (SELECT COUNT(*) FROM q14_sections)
                )
            ELSE 1
        END
    WHERE ua.staff_id = ra.staff_id
      AND ua.performance_id = ra.performance_id;
END;
$$;

-- TEST 1: Original negative baseline.
-- Expected key set: empty.

SELECT pg_temp.q14_assert('Negative baseline');

-- TEST 2: Usher A has complete coverage.
-- Usher B has incomplete coverage.

SELECT pg_temp.q14_set_winner(1);

INSERT INTO q14_expected
SELECT staff_id, hall_id
FROM q14_candidates
WHERE slot = 1;

SELECT pg_temp.q14_assert('Positive case A');

\echo 'Case A - Expected keys'
SELECT * FROM q14_expected;

\echo 'Case A - Actual keys'
SELECT * FROM q14_actual;

-- Save the actual result of case A.

CREATE TEMP TABLE q14_case_a ON COMMIT DROP AS
SELECT staff_id, hall_id FROM q14_actual;

-- TEST 3: Reverse coverage.
-- Usher A becomes incomplete.
-- Usher B now has complete coverage.

SELECT pg_temp.q14_set_winner(2);

-- Keep case A's expected keys temporarily.
-- Both cases return one row, but the keys must differ.

DO $$
BEGIN
    IF (SELECT COUNT(*) FROM q14_case_a) <> 1
       OR (SELECT COUNT(*) FROM q14_actual) <> 1 THEN
        RAISE EXCEPTION
            'FAIL: Both cases must return exactly one row';
    END IF;

    IF (
        SELECT COUNT(*)
        FROM q14_key_differences
        WHERE difference = 'MISSING'
    ) <> 1 THEN
        RAISE EXCEPTION
            'FAIL: Missing key not detected';
    END IF;

    IF (
        SELECT COUNT(*)
        FROM q14_key_differences
        WHERE difference = 'UNEXPECTED'
    ) <> 1 THEN
        RAISE EXCEPTION
            'FAIL: Unexpected key not detected';
    END IF;

    RAISE NOTICE
        'PASS: Same row count but different keys detected';
END;
$$;

\echo 'Equal-cardinality wrong-key comparison'

SELECT *
FROM q14_key_differences
ORDER BY difference, staff_id;

-- TEST 4: Prove that the exact-key assertion rejects
-- a wrong expected key despite matching row counts.

DO $$
DECLARE
    rejected BOOLEAN := FALSE;
BEGIN
    BEGIN
        PERFORM pg_temp.q14_assert('Wrong-key case');
    EXCEPTION
        WHEN raise_exception THEN
            rejected := TRUE;
    END;

    IF NOT rejected THEN
        RAISE EXCEPTION
            'FAIL: Wrong key set was accepted';
    END IF;

    RAISE NOTICE
        'PASS: Exact-key assertion rejects wrong keys';
END;
$$;

-- TEST 5: Set the correct expected keys for case B.

DELETE FROM q14_expected;

INSERT INTO q14_expected
SELECT staff_id, hall_id
FROM q14_candidates
WHERE slot = 2;

SELECT pg_temp.q14_assert('Positive case B');

\echo 'Case B - Expected keys'
SELECT * FROM q14_expected;

\echo 'Case B - Actual keys'
SELECT * FROM q14_actual;

-- TEST 6: Neither usher has complete coverage.

SELECT pg_temp.q14_set_winner(0);

DELETE FROM q14_expected;

SELECT pg_temp.q14_assert('Both ushers incomplete');

-- TEST 7: Sufficient assignment count but incomplete coverage.

SELECT pg_temp.q14_set_winner(1);

DELETE FROM q14_expected;

INSERT INTO q14_expected
SELECT staff_id, hall_id
FROM q14_candidates
WHERE slot = 1;

WITH ranked AS (
    SELECT
        ua.staff_id,
        ua.performance_id,
        ROW_NUMBER() OVER (
            ORDER BY ua.performance_id
        ) AS rn
    FROM usher_assignment ua
    JOIN performance p
        ON p.performance_id = ua.performance_id
    JOIN q14_candidates c
        ON c.staff_id = ua.staff_id
       AND c.hall_id = p.hall_id
    WHERE c.slot = 2
)
DELETE FROM usher_assignment ua
USING ranked r
WHERE ua.staff_id = r.staff_id
  AND ua.performance_id = r.performance_id
  AND r.rn > (SELECT COUNT(*) FROM q14_sections);

WITH ranked AS (
    SELECT
        ua.staff_id,
        ua.performance_id,
        ROW_NUMBER() OVER (
            ORDER BY ua.performance_id
        ) AS rn
    FROM usher_assignment ua
    JOIN performance p
        ON p.performance_id = ua.performance_id
    JOIN q14_candidates c
        ON c.staff_id = ua.staff_id
       AND c.hall_id = p.hall_id
    WHERE c.slot = 2
)
UPDATE usher_assignment ua
SET section_id = sec.section_id
FROM ranked r
JOIN q14_sections sec
    ON sec.rn = 1 + (
        (r.rn - 1) %
        ((SELECT COUNT(*) FROM q14_sections) - 1)
    )
WHERE ua.staff_id = r.staff_id
  AND ua.performance_id = r.performance_id;

CREATE TEMP VIEW q14_partial_counts AS
SELECT
    c.staff_id,
    c.hall_id,
    COUNT(*) AS assignment_count,
    COUNT(DISTINCT ua.section_id) AS covered_sections,
    (SELECT COUNT(*) FROM q14_sections)
        AS required_sections
FROM q14_candidates c
JOIN usher_assignment ua
    ON ua.staff_id = c.staff_id
JOIN performance p
    ON p.performance_id = ua.performance_id
   AND p.hall_id = c.hall_id
WHERE c.slot = 2
GROUP BY c.staff_id, c.hall_id;

SELECT * FROM q14_partial_counts;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM q14_partial_counts
        WHERE assignment_count = required_sections
          AND covered_sections = required_sections - 1
    ) THEN
        RAISE EXCEPTION
            'FAIL: Partial coverage fixture is invalid';
    END IF;

    RAISE NOTICE
        'PASS: Assignment count is sufficient but one required section is missing';
END;
$$;

-- Display the actual missing section.

SELECT section_id
FROM q14_sections

EXCEPT

SELECT ua.section_id
FROM usher_assignment ua
JOIN performance p
    ON p.performance_id = ua.performance_id
JOIN q14_candidates c
    ON c.staff_id = ua.staff_id
   AND c.hall_id = p.hall_id
WHERE c.slot = 2;

SELECT pg_temp.q14_assert(
    'Partial coverage excluded despite sufficient assignment count'
);

-- TEST 8: A section in another hall cannot replace
-- a missing section in the target hall.

INSERT INTO usher_assignment (
    staff_id,
    performance_id,
    section_id
)
SELECT
    c.staff_id,
    p.performance_id,
    sec.section_id
FROM q14_candidates c
JOIN hall target
    ON target.hall_id = c.hall_id
JOIN hall other
    ON other.venue_id = target.venue_id
   AND other.hall_id <> target.hall_id
JOIN performance p
    ON p.hall_id = other.hall_id
JOIN section sec
    ON sec.hall_id = other.hall_id
WHERE c.slot = 2
ORDER BY p.performance_id, sec.section_id
LIMIT 1
ON CONFLICT (staff_id, performance_id)
DO UPDATE SET section_id = EXCLUDED.section_id;

DO $$
DECLARE
    v_distinct INTEGER;
    v_required INTEGER;
BEGIN
    SELECT COUNT(DISTINCT ua.section_id)
    INTO v_distinct
    FROM usher_assignment ua
    JOIN q14_candidates c
        ON c.staff_id = ua.staff_id
    WHERE c.slot = 2;

    SELECT COUNT(*)
    INTO v_required
    FROM q14_sections;

    IF v_distinct < v_required THEN
        RAISE EXCEPTION
            'FAIL: Cross-hall coverage fixture is invalid';
    END IF;

    RAISE NOTICE
        'PASS: Unfiltered distinct section count (%) reaches required count (%)',
        v_distinct, v_required;
END;
$$;

SELECT * FROM q14_partial_counts;

SELECT pg_temp.q14_assert(
    'Other-hall sections cannot replace missing target-hall sections'
);


-- TEST 9: Repeated performance identifiers across ushers.
-- Lecturer feedback - December 2026.

CREATE TEMP TABLE q14_repeat_performances ON COMMIT DROP AS
SELECT
    performance_id,
    ROW_NUMBER() OVER (ORDER BY performance_id) AS rn
FROM performance
WHERE hall_id = 1
ORDER BY performance_id
LIMIT (SELECT COUNT(*) FROM q14_sections);

DO $$
BEGIN
    IF (SELECT COUNT(*) FROM q14_repeat_performances)
       <> (SELECT COUNT(*) FROM q14_sections)
       OR (SELECT COUNT(*) FROM q14_repeat_performances) < 3
    THEN
        RAISE EXCEPTION
            'FAIL: Insufficient performances for composite-key fixture';
    END IF;
END;
$$;

-- Assign both candidates to the same performances,
-- covering every required section.

DELETE FROM usher_assignment ua
USING q14_candidates c, performance p
WHERE ua.staff_id = c.staff_id
  AND ua.performance_id = p.performance_id
  AND p.hall_id = c.hall_id;

INSERT INTO usher_assignment (
    staff_id,
    performance_id,
    section_id
)
SELECT
    c.staff_id,
    rp.performance_id,
    sec.section_id
FROM q14_candidates c
CROSS JOIN q14_repeat_performances rp
JOIN q14_sections sec
    ON sec.rn = rp.rn;

DO $$
BEGIN
    IF (
        SELECT COUNT(*)
        FROM (
            SELECT ua.performance_id
            FROM usher_assignment ua
            JOIN q14_candidates c
                ON c.staff_id = ua.staff_id
            JOIN q14_repeat_performances rp
                ON rp.performance_id = ua.performance_id
            GROUP BY ua.performance_id
            HAVING COUNT(DISTINCT ua.staff_id) = 2
        ) AS shared
    ) <> (SELECT COUNT(*) FROM q14_repeat_performances)
    THEN
        RAISE EXCEPTION
            'FAIL: Repeated performance fixture is invalid';
    END IF;

    RAISE NOTICE
        'PASS: Both ushers share the same performance identifiers';
END;
$$;

DELETE FROM q14_expected;

INSERT INTO q14_expected
SELECT staff_id, hall_id
FROM q14_candidates;

SELECT pg_temp.q14_assert(
    'Repeated performances - both complete ushers'
);

\echo 'Repeated performances - expected keys'
SELECT * FROM q14_expected ORDER BY staff_id, hall_id;

\echo 'Repeated performances - actual keys'
SELECT * FROM q14_actual ORDER BY staff_id, hall_id;


-- TEST 10: Same performances but incomplete coverage.

UPDATE usher_assignment
SET section_id = (
    SELECT section_id FROM q14_sections WHERE rn = 1
)
WHERE staff_id = (
    SELECT staff_id FROM q14_candidates WHERE slot = 2
)
AND performance_id = (
    SELECT performance_id
    FROM q14_repeat_performances
    ORDER BY rn DESC
    LIMIT 1
);

DELETE FROM q14_expected
WHERE staff_id = (
    SELECT staff_id FROM q14_candidates WHERE slot = 2
);

SELECT pg_temp.q14_assert(
    'Repeated performances - incomplete usher excluded'
);


-- TEST 11: Repeated local seat numbers.
-- Q14 returns staff/hall keys.
-- Seat-status identity is independently verified using
-- (performance_id, seat_id).

CREATE TEMP TABLE q14_repeat_seats ON COMMIT DROP AS
WITH chosen_code AS (
    SELECT
        s.row_label,
        s.seat_number
    FROM seat s
    JOIN section sec
        ON sec.section_id = s.section_id
    WHERE sec.hall_id = 1
    GROUP BY s.row_label, s.seat_number
    HAVING COUNT(DISTINCT s.section_id) >= 2
    ORDER BY s.row_label, s.seat_number
    LIMIT 1
)
SELECT
    s.seat_id,
    s.section_id,
    s.row_label,
    s.seat_number
FROM seat s
JOIN section sec
    ON sec.section_id = s.section_id
JOIN chosen_code cc
    ON cc.row_label = s.row_label
   AND cc.seat_number = s.seat_number
WHERE sec.hall_id = 1
ORDER BY s.section_id, s.seat_id
LIMIT 2;

DO $$
BEGIN
    IF (SELECT COUNT(*) FROM q14_repeat_seats) <> 2
       OR (
           SELECT COUNT(DISTINCT section_id)
           FROM q14_repeat_seats
       ) <> 2
       OR (
           SELECT COUNT(DISTINCT (row_label, seat_number))
           FROM q14_repeat_seats
       ) <> 1
    THEN
        RAISE EXCEPTION
            'FAIL: Repeated seat-number fixture is invalid';
    END IF;

    RAISE NOTICE
        'PASS: Same local seat code exists in two distinct sections';
END;
$$;

SELECT * FROM q14_repeat_seats ORDER BY section_id;

CREATE TEMP TABLE q14_repeat_seat_expected (
    performance_id INTEGER NOT NULL,
    seat_id INTEGER NOT NULL,
    PRIMARY KEY (performance_id, seat_id)
) ON COMMIT DROP;

INSERT INTO q14_repeat_seat_expected
SELECT
    rp.performance_id,
    rs.seat_id
FROM q14_repeat_performances rp
CROSS JOIN q14_repeat_seats rs
WHERE rp.rn <= 2;

CREATE TEMP VIEW q14_repeat_seat_actual AS
SELECT
    ss.performance_id,
    ss.seat_id
FROM seat_status ss
JOIN seat s
    ON s.seat_id = ss.seat_id
JOIN section sec
    ON sec.section_id = s.section_id
JOIN performance p
    ON p.performance_id = ss.performance_id
WHERE p.hall_id = 1
  AND sec.hall_id = p.hall_id
  AND p.performance_id IN (
      SELECT performance_id
      FROM q14_repeat_performances
      WHERE rn <= 2
  )
  AND EXISTS (
      SELECT 1
      FROM q14_repeat_seats rs
      WHERE rs.section_id = s.section_id
        AND rs.row_label = s.row_label
        AND rs.seat_number = s.seat_number
  );

CREATE TEMP VIEW q14_repeat_seat_differences AS

SELECT 'MISSING' AS difference, d.*
FROM (
    SELECT performance_id, seat_id
    FROM q14_repeat_seat_expected

    EXCEPT ALL

    SELECT performance_id, seat_id
    FROM q14_repeat_seat_actual
) d

UNION ALL

SELECT 'UNEXPECTED' AS difference, d.*
FROM (
    SELECT performance_id, seat_id
    FROM q14_repeat_seat_actual

    EXCEPT ALL

    SELECT performance_id, seat_id
    FROM q14_repeat_seat_expected
) d;

CREATE FUNCTION pg_temp.q14_assert_seat_keys(p_case TEXT)
RETURNS VOID
LANGUAGE plpgsql
AS $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM q14_repeat_seat_differences
    ) THEN
        RAISE EXCEPTION
            'FAIL: % - composite seat keys differ',
            p_case
            USING ERRCODE = 'P1411';
    END IF;

    RAISE NOTICE
        'PASS: % - exact composite key set verified (% rows)',
        p_case,
        (SELECT COUNT(*) FROM q14_repeat_seat_actual);
END;
$$;

SELECT pg_temp.q14_assert_seat_keys(
    'Repeated performance and seat identifiers'
);

\echo 'Expected seat composite keys'

SELECT *
FROM q14_repeat_seat_expected
ORDER BY performance_id, seat_id;

\echo 'Actual seat composite keys'

SELECT *
FROM q14_repeat_seat_actual
ORDER BY performance_id, seat_id;


-- TEST 12: Equal cardinality but incorrect composite keys.

UPDATE q14_repeat_seat_expected
SET performance_id = (
    SELECT performance_id
    FROM q14_repeat_performances
    WHERE rn = 3
)
WHERE performance_id = (
    SELECT performance_id
    FROM q14_repeat_performances
    WHERE rn = 1
)
AND seat_id = (
    SELECT MIN(seat_id)
    FROM q14_repeat_seats
);

\echo 'Equal-cardinality composite-key differences'

SELECT *
FROM q14_repeat_seat_differences
ORDER BY difference, performance_id, seat_id;

DO $$
BEGIN
    IF (SELECT COUNT(*) FROM q14_repeat_seat_expected) <> 4
       OR (SELECT COUNT(*) FROM q14_repeat_seat_actual) <> 4
    THEN
        RAISE EXCEPTION
            'FAIL: Equal-cardinality fixture is invalid';
    END IF;

    IF (
        SELECT COUNT(*)
        FROM q14_repeat_seat_differences
        WHERE difference = 'MISSING'
    ) <> 1
    OR (
        SELECT COUNT(*)
        FROM q14_repeat_seat_differences
        WHERE difference = 'UNEXPECTED'
    ) <> 1
    THEN
        RAISE EXCEPTION
            'FAIL: Composite-key mismatch was not detected';
    END IF;

    BEGIN
        PERFORM pg_temp.q14_assert_seat_keys(
            'Deliberately incorrect composite keys'
        );

        RAISE EXCEPTION
            'FAIL: Incorrect composite key set was accepted';

    EXCEPTION
        WHEN SQLSTATE 'P1411' THEN
            RAISE NOTICE
                'PASS: Equal row counts but incorrect composite keys rejected';
    END;
END;
$$;

-- Restore correct expected keys.

UPDATE q14_repeat_seat_expected
SET performance_id = (
    SELECT performance_id
    FROM q14_repeat_performances
    WHERE rn = 1
)
WHERE performance_id = (
    SELECT performance_id
    FROM q14_repeat_performances
    WHERE rn = 3
);

SELECT pg_temp.q14_assert_seat_keys(
    'Restored complete composite key set'
);


-- Restore all original data.

ROLLBACK;

\echo 'SUCCESS: All Q14 exact-key and equal-cardinality tests passed.'