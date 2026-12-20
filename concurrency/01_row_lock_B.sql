\set ON_ERROR_STOP on
\set VERBOSITY verbose
\timing on

SELECT performance_id, seat1, seat2
FROM concurrency_lab.fixture
\gset
BEGIN ISOLATION LEVEL READ COMMITTED;

\echo Session B requesting row lock

SELECT seats_remaining AS old_count
FROM ticket.performance
WHERE performance_id = :performance_id
FOR UPDATE
\gset

\echo Session B locked count :old_count

UPDATE ticket.performance
SET seats_remaining = :old_count - 1
WHERE performance_id = :performance_id;

\echo RESULT_SQLSTATE :SQLSTATE

COMMIT;