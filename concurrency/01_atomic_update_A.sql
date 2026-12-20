\set ON_ERROR_STOP on
\set VERBOSITY verbose
\timing on

SELECT performance_id, seat1, seat2
FROM concurrency_lab.fixture
\gset
BEGIN ISOLATION LEVEL READ COMMITTED;

UPDATE ticket.performance
SET seats_remaining = seats_remaining - 1
WHERE performance_id = :performance_id
  AND seats_remaining > 0
RETURNING seats_remaining;

\echo RESULT_SQLSTATE :SQLSTATE
\echo UPDATED_ROWS :ROW_COUNT

SELECT pg_sleep(5);

COMMIT;