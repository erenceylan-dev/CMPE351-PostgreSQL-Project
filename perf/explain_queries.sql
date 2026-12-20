-- CMPE 351 - Index Performance Experiments

SET search_path TO ticket, public;

ANALYZE seat_status_history;

SELECT performance_id AS sample_performance
FROM seat_status_history
GROUP BY performance_id
ORDER BY COUNT(*) DESC, performance_id
LIMIT 1
\gset

SELECT seat_id AS sample_seat
FROM seat_status_history
GROUP BY seat_id
ORDER BY COUNT(*) DESC, seat_id
LIMIT 1
\gset

SELECT changed_at::date AS sample_day
FROM seat_status_history
GROUP BY changed_at::date
ORDER BY COUNT(*), changed_at::date
LIMIT 1
\gset

\echo ==================================================
\echo P1 - Running seat availability history
\echo ==================================================

EXPLAIN (ANALYZE, BUFFERS)
SELECT
    history_id,
    changed_at,
    SUM(
        CASE WHEN new_status = 'AVAILABLE' THEN 1 ELSE 0 END
        -
        CASE WHEN old_status = 'AVAILABLE' THEN 1 ELSE 0 END
    ) OVER (ORDER BY changed_at, history_id)
        AS running_available
FROM seat_status_history
WHERE performance_id = :sample_performance
ORDER BY changed_at, history_id;

\echo ==================================================
\echo P2 - Physical seat history across performances
\echo ==================================================

EXPLAIN (ANALYZE, BUFFERS)
SELECT
    history_id,
    performance_id,
    changed_at,
    old_status,
    new_status
FROM seat_status_history
WHERE seat_id = :sample_seat
ORDER BY changed_at DESC;

\echo ==================================================
\echo P3 - Recent blocked seats for a performance
\echo ==================================================

EXPLAIN (ANALYZE, BUFFERS)
SELECT history_id, seat_id, changed_at
FROM seat_status_history
WHERE performance_id = :sample_performance
  AND new_status = 'BLOCKED'
ORDER BY changed_at DESC
LIMIT 50;

\echo ==================================================
\echo P4 - History changes on a selected calendar day
\echo ==================================================

EXPLAIN (ANALYZE, BUFFERS)
SELECT performance_id, COUNT(*) AS changes
FROM seat_status_history
WHERE changed_at::date = :'sample_day'::date
GROUP BY performance_id;

\echo ==================================================
\echo P5 - Full history aggregation and unused index case
\echo ==================================================

EXPLAIN (ANALYZE, BUFFERS)
SELECT new_status, COUNT(*)
FROM seat_status_history
GROUP BY new_status;

\echo SUCCESS: Performance queries completed.