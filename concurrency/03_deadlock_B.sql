\set ON_ERROR_STOP on
\set VERBOSITY verbose
\timing on

SELECT performance_id, seat1, seat2
FROM concurrency_lab.fixture
\gset
BEGIN;

SET LOCAL deadlock_timeout = '1s';

SELECT seat_id
FROM ticket.seat_status
WHERE performance_id = :performance_id
AND seat_id = :seat2
FOR UPDATE;

\echo Session B locked second seat

SELECT pg_sleep(5);

\set ON_ERROR_STOP off

SELECT seat_id
FROM ticket.seat_status
WHERE performance_id = :performance_id
AND seat_id = :seat1
FOR UPDATE;

\echo RESULT_SQLSTATE :SQLSTATE

COMMIT;

\echo COMMIT_SQLSTATE :SQLSTATE