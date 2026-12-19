-- CMPE 351 - Business Rule Triggers
-- December 19, 2026
-- BR5: Promotion validity and redemption limits.

BEGIN;

CREATE OR REPLACE FUNCTION ticket.enforce_promo_redemption()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = pg_catalog, ticket, pg_temp
AS $$
DECLARE
    v_max_redemptions INTEGER;
    v_valid_from TIMESTAMP;
    v_valid_until TIMESTAMP;
    v_used BIGINT;
    v_old_booking_id INTEGER;
BEGIN
    -- Serialize redemption attempts for the same promotion.
    -- No redemption counter is stored.

    UPDATE ticket.promo_code pc
    SET max_redemptions = pc.max_redemptions
    WHERE pc.promo_code_id = NEW.promo_code_id
    RETURNING
        pc.max_redemptions,
        pc.valid_from,
        pc.valid_until
    INTO
        v_max_redemptions,
        v_valid_from,
        v_valid_until;

    IF NOT FOUND THEN
        RAISE EXCEPTION
            'Unknown promotion: %', NEW.promo_code_id
            USING ERRCODE = '23503';
    END IF;

    IF NEW.redeemed_at < v_valid_from
       OR NEW.redeemed_at > v_valid_until THEN

        RAISE EXCEPTION
            'Promotion is outside its validity period'
            USING
                ERRCODE = '23514',
                CONSTRAINT = 'promo_redemption_validity';
    END IF;

    IF TG_OP = 'UPDATE' THEN
        v_old_booking_id := OLD.booking_id;
    END IF;

    SELECT COUNT(*)
    INTO v_used
    FROM ticket.promo_redemption pr
    WHERE pr.promo_code_id = NEW.promo_code_id
      AND (
          v_old_booking_id IS NULL
          OR pr.booking_id <> v_old_booking_id
      );

    IF v_used >= v_max_redemptions THEN
        RAISE EXCEPTION
            'Promotion % has no remaining redemption quota',
            NEW.promo_code_id
            USING
                ERRCODE = '23514',
                CONSTRAINT = 'promo_redemption_limit';
    END IF;

    RETURN NEW;
END;
$$;

CREATE TRIGGER trg_promo_redemption_guard
BEFORE INSERT OR UPDATE
ON ticket.promo_redemption
FOR EACH ROW
EXECUTE FUNCTION ticket.enforce_promo_redemption();

COMMIT;