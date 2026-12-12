-- CMPE 351 - Q09 Usher Shortage Verification
-- 10 December 2026

\set ON_ERROR_STOP on

BEGIN;

SET search_path TO ticket, public;

CREATE TEMP VIEW q09_test_result AS
WITH sold_section_counts AS (
    SELECT
        ss.performance_id,
        COUNT(DISTINCT s.section_id) AS sold_sections
    FROM seat_status ss
    JOIN seat s
        ON s.seat_id = ss.seat_id
    WHERE ss.status = 'SOLD'
    GROUP BY ss.performance_id
),
usher_section_counts AS (
    SELECT
        performance_id,
        COUNT(DISTINCT section_id) AS assigned_sections
    FROM usher_assignment
    GROUP BY performance_id
)
SELECT
    p.performance_id,
    COALESCE(sc.sold_sections, 0) AS sold_sections,
    COALESCE(uc.assigned_sections, 0) AS assigned_sections
FROM performance p
LEFT JOIN sold_section_counts sc
    ON sc.performance_id = p.performance_id
LEFT JOIN usher_section_counts uc
    ON uc.performance_id = p.performance_id
WHERE p.start_time >= TIMESTAMP '2026-12-01'
  AND p.start_time < TIMESTAMP '2027-01-01'
  AND COALESCE(sc.sold_sections, 0)
      > COALESCE(uc.assigned_sections, 0);

CREATE TEMP TABLE q09_target ON COMMIT DROP AS
SELECT p.performance_id
FROM performance p
WHERE p.start_time >= TIMESTAMP '2026-12-01'
  AND p.start_time < TIMESTAMP '2027-01-01'
  AND EXISTS (
      SELECT 1
      FROM seat_status ss
      WHERE ss.performance_id = p.performance_id
        AND ss.status = 'SOLD'
  )
  AND EXISTS (
      SELECT 1
      FROM usher_assignment ua
      WHERE ua.performance_id = p.performance_id
  )
ORDER BY p.start_time, p.performance_id
LIMIT 1;

DO $$
BEGIN
    IF (SELECT COUNT(*) FROM q09_target) <> 1 THEN
        RAISE EXCEPTION 'FAIL: Test target not found';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM q09_test_result
    ) THEN
        RAISE EXCEPTION 'FAIL: Unexpected baseline shortage';
    END IF;

    RAISE NOTICE
        'PASS: Q09 excludes performances without numerical shortages';
END;
$$;

DELETE FROM usher_assignment ua
USING q09_target t
WHERE ua.performance_id = t.performance_id;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM q09_test_result r
        JOIN q09_target t
            ON t.performance_id = r.performance_id
        WHERE r.sold_sections > r.assigned_sections
          AND r.assigned_sections = 0
    ) THEN
        RAISE EXCEPTION
            'FAIL: Usher shortage was not detected';
    END IF;

    IF (SELECT COUNT(*) FROM q09_test_result) <> 1 THEN
        RAISE EXCEPTION
            'FAIL: Unexpected additional shortage results';
    END IF;

    RAISE NOTICE
        'PASS: Q09 detects a performance with an usher shortage';
END;
$$;

SELECT *
FROM q09_test_result;

ROLLBACK;

\echo 'SUCCESS: Q09 positive and negative tests passed.'