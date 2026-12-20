\set ON_ERROR_STOP on
\set VERBOSITY verbose
\timing on

SELECT performance_id, seat1, seat2
FROM concurrency_lab.fixture
\gset
BEGIN ISOLATION LEVEL READ COMMITTED;

SELECT seats_remaining AS old_count
FROM ticket.performance
WHERE performance_id = :performance_id
FOR UPDATE
\gset

\echo Session A locked count :old_count

SELECT pg_sleep(5);

UPDATE ticket.performance
SET seats_remaining = :old_count - 1
WHERE performance_id = :performance_id;

\echo RESULT_SQLSTATE :SQLSTATE

COMMIT;