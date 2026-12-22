\set ON_ERROR_STOP on
\set VERBOSITY verbose
\timing on

SET application_name = 'cmpe351_feedback_A';

BEGIN ISOLATION LEVEL READ COMMITTED;

SELECT performance_id, seat_id
FROM promo_feedback_lab.fixture
WHERE slot = 1
\gset

INSERT INTO ticket.booking (
    booking_id, customer_id,
    performance_id, channel, status
)
SELECT
    -901,
    MIN(customer_id),
    :performance_id,
    'ONLINE',
    'HELD'
FROM ticket.customer;

CALL ticket.hold_seats(
    -901,
    ARRAY[:seat_id]::integer[]
);

SELECT COUNT(*) AS booking_lines_created
FROM ticket.booking_line
WHERE booking_id = -901;

SELECT ticket.promo_uses_left(-900) AS remaining_before
\gset

\echo OBSERVED_REMAINING :remaining_before

\set ON_ERROR_STOP on

INSERT INTO ticket.promo_redemption (
    booking_id, promo_code_id,
    redeemed_at, discount_amount
)
SELECT
    -901,
    -900,
    CURRENT_TIMESTAMP,
    ROUND(SUM(ticket_price) * 0.10, 2)
FROM ticket.booking_line
WHERE booking_id = -901;

\echo RESULT_SQLSTATE :SQLSTATE

SELECT pg_sleep(20);

COMMIT;

\echo COMMIT_SQLSTATE :SQLSTATE