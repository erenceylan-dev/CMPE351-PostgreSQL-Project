-- Restore identical starting state before each experiment.

BEGIN;

DO $$
BEGIN
    IF current_database() !~ '^ladin_tickets_concurrency_' THEN
        RAISE EXCEPTION 'Dedicated concurrency database required';
    END IF;
END;
$$;

DELETE FROM ticket.promo_redemption
WHERE promo_code_id = -200;

UPDATE ticket.performance
SET seats_remaining = 10
WHERE performance_id = (
    SELECT performance_id FROM concurrency_lab.fixture
);

\if :unguarded
ALTER TABLE ticket.promo_redemption
    DISABLE TRIGGER trg_promo_redemption_guard;
\else
ALTER TABLE ticket.promo_redemption
    ENABLE TRIGGER trg_promo_redemption_guard;
\endif

COMMIT;