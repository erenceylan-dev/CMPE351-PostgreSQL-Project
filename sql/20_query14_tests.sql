-- CMPE 351 - Q14 Relational Division Test
-- 10 December 2026

\set ON_ERROR_STOP on

BEGIN;

SET search_path TO ticket, public;

-- Reproduce the Q14 predicate in a temporary view.

CREATE TEMP VIEW q14_test_result AS
SELECT
    st.staff_id,
    h.hall_id
FROM staff st
JOIN hall h
    ON h.venue_id = st.venue_id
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
  );

-- Select one existing usher-hall combination.

CREATE TEMP TABLE q14_target ON COMMIT DROP AS
SELECT
    ua.staff_id,
    p.hall_id
FROM usher_assignment ua
JOIN performance p
    ON p.performance_id = ua.performance_id
JOIN staff st
    ON st.staff_id = ua.staff_id
WHERE st.staff_role = 'USHER'
GROUP BY ua.staff_id, p.hall_id
HAVING COUNT(*) >= 4
ORDER BY ua.staff_id, p.hall_id
LIMIT 1;

-- Negative test: incomplete section coverage.

DO $$
BEGIN
    IF (SELECT COUNT(*) FROM q14_target) <> 1 THEN
        RAISE EXCEPTION 'FAIL: Test target not found';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM q14_test_result
    ) THEN
        RAISE EXCEPTION
            'FAIL: Unexpected complete coverage';
    END IF;

    RAISE NOTICE
        'PASS: Q14 excludes incomplete section coverage';
END;
$$;

-- Temporarily redistribute four existing assignments.

WITH ranked_assignments AS (
    SELECT
        ua.staff_id,
        ua.performance_id,
        ROW_NUMBER() OVER (
            ORDER BY p.start_time, p.performance_id
        ) AS rn
    FROM usher_assignment ua
    JOIN performance p
        ON p.performance_id = ua.performance_id
    JOIN q14_target t
        ON t.staff_id = ua.staff_id
       AND t.hall_id = p.hall_id
),
ranked_sections AS (
    SELECT
        sec.section_id,
        ROW_NUMBER() OVER (
            ORDER BY sec.section_id
        ) AS rn
    FROM section sec
    JOIN q14_target t
        ON t.hall_id = sec.hall_id
)
UPDATE usher_assignment ua
SET section_id = rs.section_id
FROM ranked_assignments ra
JOIN ranked_sections rs
    ON rs.rn = ra.rn
WHERE ua.staff_id = ra.staff_id
  AND ua.performance_id = ra.performance_id;

-- Positive test: complete section coverage.

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM q14_test_result r
        JOIN q14_target t
            ON t.staff_id = r.staff_id
           AND t.hall_id = r.hall_id
    ) THEN
        RAISE EXCEPTION
            'FAIL: Complete coverage was not detected';
    END IF;

    IF (SELECT COUNT(*) FROM q14_test_result) <> 1 THEN
        RAISE EXCEPTION
            'FAIL: Unexpected additional results';
    END IF;

    RAISE NOTICE
        'PASS: Q14 detects complete section coverage';
END;
$$;

SELECT
    r.staff_id,
    st.full_name,
    r.hall_id,
    h.name AS hall_name
FROM q14_test_result r
JOIN staff st ON st.staff_id = r.staff_id
JOIN hall h ON h.hall_id = r.hall_id;

ROLLBACK;

\echo 'SUCCESS: Q14 positive and negative tests passed.'