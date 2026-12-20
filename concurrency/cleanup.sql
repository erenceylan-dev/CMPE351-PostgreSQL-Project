BEGIN;

DO $$
BEGIN
    IF current_database() !~ '^ladin_tickets_concurrency_' THEN
        RAISE EXCEPTION 'Dedicated concurrency database required';
    END IF;
END;
$$;

ALTER TABLE ticket.promo_redemption
    ENABLE TRIGGER trg_promo_redemption_guard;

DELETE FROM ticket.promo_redemption
WHERE promo_code_id = -200;

DELETE FROM ticket.booking
WHERE booking_id IN (-201, -202);

DELETE FROM ticket.promo_code
WHERE promo_code_id = -200;

UPDATE ticket.performance p
SET seats_remaining = (
    SELECT COUNT(*)
    FROM ticket.seat_status s
    WHERE s.performance_id = p.performance_id
      AND s.status = 'AVAILABLE'
)
WHERE p.performance_id = (
    SELECT performance_id
    FROM concurrency_lab.fixture
);

DROP TABLE concurrency_lab.fixture;
DROP SCHEMA concurrency_lab;

COMMIT;

\echo SUCCESS: Concurrency fixture cleaned and counters restored.