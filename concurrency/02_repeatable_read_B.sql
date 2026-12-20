\set ON_ERROR_STOP on
\set VERBOSITY verbose
\timing on

SELECT performance_id, seat1, seat2
FROM concurrency_lab.fixture
\gset
BEGIN ISOLATION LEVEL REPEATABLE READ;

SELECT seats_remaining AS old_count
FROM ticket.performance
WHERE performance_id = :performance_id
\gset

\echo Session B read :old_count

SELECT pg_sleep(7);

\set ON_ERROR_STOP off

UPDATE ticket.performance
SET seats_remaining = :old_count - 1
WHERE performance_id = :performance_id;

\echo RESULT_SQLSTATE :SQLSTATE

ROLLBACK;

\set ON_ERROR_STOP on