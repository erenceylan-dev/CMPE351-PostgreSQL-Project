\set ON_ERROR_STOP on
\set VERBOSITY verbose
\timing on

SELECT performance_id, seat1, seat2
FROM concurrency_lab.fixture
\gset
BEGIN ISOLATION LEVEL REPEATABLE READ;

SELECT
    p.max_redemptions - COUNT(r.booking_id)
    AS remaining_uses
FROM ticket.promo_code p
LEFT JOIN ticket.promo_redemption r
    ON r.promo_code_id = p.promo_code_id
WHERE p.promo_code_id = -200
GROUP BY p.max_redemptions
\gset

\echo Observed remaining uses: :remaining_uses

SELECT pg_sleep(5);

\set ON_ERROR_STOP off

INSERT INTO ticket.promo_redemption (
    booking_id, promo_code_id,
    redeemed_at, discount_amount
)
SELECT
    -201,
    -200,
    '2026-12-20 12:00:00',
    0
WHERE :remaining_uses > 0;

\echo RESULT_SQLSTATE :SQLSTATE

SELECT pg_sleep(3);

COMMIT;

\echo COMMIT_SQLSTATE :SQLSTATE

\set ON_ERROR_STOP on