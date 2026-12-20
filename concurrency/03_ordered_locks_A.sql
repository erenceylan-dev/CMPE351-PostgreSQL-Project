\set ON_ERROR_STOP on
\set VERBOSITY verbose
\timing on

SELECT performance_id, seat1, seat2
FROM concurrency_lab.fixture
\gset
BEGIN;

SELECT seat_id
FROM ticket.seat_status
WHERE performance_id = :performance_id
AND seat_id = :seat1
FOR UPDATE;

SELECT seat_id
FROM ticket.seat_status
WHERE performance_id = :performance_id
AND seat_id = :seat2
FOR UPDATE;

\echo RESULT_SQLSTATE :SQLSTATE

SELECT pg_sleep(3);

COMMIT;