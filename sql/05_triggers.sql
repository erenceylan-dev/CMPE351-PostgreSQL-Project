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

CREATE OR REPLACE TRIGGER trg_promo_redemption_guard
BEFORE INSERT OR UPDATE
ON ticket.promo_redemption
FOR EACH ROW
EXECUTE FUNCTION ticket.enforce_promo_redemption();

COMMIT;


-- FINAL: Seat ledger, booking lifecycle, totals and audit.
BEGIN;

-- Required trigger 1: Apply seat history changes.

CREATE OR REPLACE FUNCTION ticket.apply_seat_history()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = pg_catalog, ticket, pg_temp
AS $$
DECLARE
    v_current ticket.seat_status%ROWTYPE;
    v_exists BOOLEAN;
    v_delta INTEGER;
BEGIN
    PERFORM 1
    FROM ticket.performance p
    WHERE p.performance_id = NEW.performance_id
    FOR UPDATE;

    IF NOT EXISTS (
        SELECT 1
        FROM ticket.seat s
        JOIN ticket.section sec ON sec.section_id = s.section_id
        JOIN ticket.performance p ON p.hall_id = sec.hall_id
        WHERE s.seat_id = NEW.seat_id
          AND p.performance_id = NEW.performance_id
    ) THEN
        RAISE EXCEPTION 'Seat does not belong to performance hall';
    END IF;

    SELECT *
    INTO v_current
    FROM ticket.seat_status ss
    WHERE ss.performance_id = NEW.performance_id
      AND ss.seat_id = NEW.seat_id
    FOR UPDATE;

    v_exists := FOUND;

    IF NOT v_exists THEN
        IF NEW.old_status IS NOT NULL
           OR NEW.new_status NOT IN ('AVAILABLE', 'BLOCKED')
           OR NEW.booking_id IS NOT NULL THEN
            RAISE EXCEPTION 'Invalid initial seat state';
        END IF;

        INSERT INTO ticket.seat_status (
            performance_id, seat_id, status
        )
        VALUES (
            NEW.performance_id, NEW.seat_id, NEW.new_status
        );

        v_delta := CASE
            WHEN NEW.new_status = 'AVAILABLE' THEN 1 ELSE 0
        END;
    ELSE
        IF NEW.old_status IS DISTINCT FROM v_current.status THEN
            RAISE EXCEPTION 'Seat history old status mismatch';
        END IF;

        IF NOT (
            (v_current.status = 'AVAILABLE'
             AND NEW.new_status IN ('HELD', 'SOLD', 'BLOCKED'))
            OR
            (v_current.status = 'HELD'
             AND NEW.new_status IN ('AVAILABLE', 'SOLD'))
            OR
            (v_current.status IN ('SOLD', 'BLOCKED')
             AND NEW.new_status = 'AVAILABLE')
        ) THEN
            RAISE EXCEPTION 'Invalid seat status transition';
        END IF;

        IF v_current.status IN ('HELD', 'SOLD')
           AND NEW.booking_id IS DISTINCT FROM v_current.booking_id THEN
            RAISE EXCEPTION 'Seat belongs to another booking';
        END IF;

        IF NEW.new_status IN ('HELD', 'SOLD')
           AND NOT EXISTS (
               SELECT 1
               FROM ticket.booking b
               JOIN ticket.booking_line bl
                   ON bl.booking_id = b.booking_id
               WHERE b.booking_id = NEW.booking_id
                 AND b.performance_id = NEW.performance_id
                 AND bl.seat_id = NEW.seat_id
           ) THEN
            RAISE EXCEPTION 'Missing matching booking line';
        END IF;

        v_delta :=
            CASE WHEN NEW.new_status = 'AVAILABLE' THEN 1 ELSE 0 END
            -
            CASE WHEN v_current.status = 'AVAILABLE' THEN 1 ELSE 0 END;

        UPDATE ticket.seat_status
        SET status = NEW.new_status,
            booking_id = CASE
                WHEN NEW.new_status IN ('HELD', 'SOLD')
                THEN NEW.booking_id
                ELSE NULL
            END
        WHERE performance_id = NEW.performance_id
          AND seat_id = NEW.seat_id;
    END IF;

    IF EXISTS (
        SELECT 1 FROM ticket.seat_status_history h
        WHERE h.performance_id = NEW.performance_id
          AND h.seat_id = NEW.seat_id
          AND h.history_id <> NEW.history_id
          AND h.changed_at > NEW.changed_at
    ) THEN
        RAISE EXCEPTION 'Seat history cannot be backdated';
    END IF;

    UPDATE ticket.performance
    SET seats_remaining = seats_remaining + v_delta
    WHERE performance_id = NEW.performance_id;

    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER trg_apply_seat_history
AFTER INSERT ON ticket.seat_status_history
FOR EACH ROW
EXECUTE FUNCTION ticket.apply_seat_history();


-- Required trigger 2: Booking status transitions.

CREATE OR REPLACE FUNCTION ticket.guard_booking_status()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = pg_catalog, ticket, pg_temp
AS $$
DECLARE
    r RECORD;
BEGIN
    IF NEW.status = OLD.status THEN
        RETURN NEW;
    END IF;

    IF NOT (
        (OLD.status = 'HELD'
         AND NEW.status IN ('CONFIRMED', 'EXPIRED', 'CANCELLED'))
        OR
        (OLD.status = 'CONFIRMED'
         AND NEW.status IN ('CHECKED_IN', 'CANCELLED'))
    ) THEN
        RAISE EXCEPTION
            'Invalid booking transition: % -> %',
            OLD.status, NEW.status;
    END IF;

    PERFORM 1
    FROM ticket.performance p
    WHERE p.performance_id = OLD.performance_id
    FOR UPDATE;

    IF NEW.status = 'CONFIRMED' THEN

        IF OLD.held_at < clock_timestamp() - INTERVAL '10 minutes'
           OR OLD.held_at > clock_timestamp() THEN
            RAISE EXCEPTION 'Booking hold is invalid or expired';
        END IF;

        IF NOT EXISTS (
            SELECT 1 FROM ticket.booking_line bl
            WHERE bl.booking_id = OLD.booking_id
        ) THEN
            RAISE EXCEPTION 'Cannot confirm an empty booking';
        END IF;

        IF EXISTS (
            SELECT 1
            FROM ticket.booking_line bl
            LEFT JOIN ticket.seat_status ss
                ON ss.performance_id = OLD.performance_id
               AND ss.seat_id = bl.seat_id
            WHERE bl.booking_id = OLD.booking_id
              AND (
                  ss.status IS DISTINCT FROM 'HELD'
                  OR ss.booking_id IS DISTINCT FROM OLD.booking_id
              )
        ) THEN
            RAISE EXCEPTION 'Booking does not hold every requested seat';
        END IF;

        FOR r IN
            SELECT bl.seat_id
            FROM ticket.booking_line bl
            WHERE bl.booking_id = OLD.booking_id
            ORDER BY bl.seat_id
        LOOP
            INSERT INTO ticket.seat_status_history (
                performance_id, seat_id, booking_id,
                old_status, new_status, changed_at
            )
            VALUES (
                OLD.performance_id, r.seat_id, OLD.booking_id,
                'HELD', 'SOLD', clock_timestamp()
            );
        END LOOP;

        NEW.confirmed_at := clock_timestamp();
    END IF;

    IF NEW.status IN ('EXPIRED', 'CANCELLED') THEN
        FOR r IN
            SELECT ss.seat_id, ss.status
            FROM ticket.seat_status ss
            WHERE ss.performance_id = OLD.performance_id
              AND ss.booking_id = OLD.booking_id
              AND ss.status IN ('HELD', 'SOLD')
            ORDER BY ss.seat_id
        LOOP
            INSERT INTO ticket.seat_status_history (
                performance_id, seat_id, booking_id,
                old_status, new_status, changed_at
            )
            VALUES (
                OLD.performance_id, r.seat_id, OLD.booking_id,
                r.status, 'AVAILABLE', clock_timestamp()
            );
        END LOOP;
    END IF;

    IF NEW.status = 'CHECKED_IN'
       AND NOT EXISTS (
           SELECT 1 FROM ticket.check_in ci
           WHERE ci.booking_id = OLD.booking_id
       ) THEN
        RAISE EXCEPTION 'A check-in record is required';
    END IF;

    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER trg_booking_status
BEFORE UPDATE OF status ON ticket.booking
FOR EACH ROW
EXECUTE FUNCTION ticket.guard_booking_status();


-- Required trigger 3: Booking line pricing and totals.

CREATE OR REPLACE FUNCTION ticket.prepare_booking_line()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = pg_catalog, ticket, pg_temp
AS $$
DECLARE
    v_booking ticket.booking%ROWTYPE;
    v_price NUMERIC;
BEGIN
    IF TG_OP = 'DELETE' THEN
        SELECT * INTO v_booking
        FROM ticket.booking
        WHERE booking_id = OLD.booking_id
        FOR UPDATE;

        IF v_booking.status <> 'HELD' THEN
            RAISE EXCEPTION 'Only held booking lines can be deleted';
        END IF;

        RETURN OLD;
    END IF;

    SELECT * INTO v_booking
    FROM ticket.booking
    WHERE booking_id = NEW.booking_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking not found';
    END IF;

    IF TG_OP = 'INSERT' AND v_booking.status <> 'HELD' THEN
        RAISE EXCEPTION 'New booking lines require a held booking';
    END IF;

    IF TG_OP = 'UPDATE' THEN
        IF NEW.ticket_price IS DISTINCT FROM OLD.ticket_price
           OR NEW.booking_id IS DISTINCT FROM OLD.booking_id
           OR NEW.line_no IS DISTINCT FROM OLD.line_no THEN
            RAISE EXCEPTION 'Stored ticket price and line identity are immutable';
        END IF;
    END IF;

    SELECT pl.price INTO v_price
    FROM ticket.seat s
    JOIN ticket.section sec ON sec.section_id = s.section_id
    JOIN ticket.performance p ON p.hall_id = sec.hall_id
    JOIN ticket.price_list pl
        ON pl.performance_id = p.performance_id
       AND pl.category_id = sec.category_id
    WHERE s.seat_id = NEW.seat_id
      AND p.performance_id = v_booking.performance_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Invalid seat or missing performance price';
    END IF;

    IF NEW.ticket_price IS NULL THEN
        NEW.ticket_price := v_price;
    END IF;

    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER trg_prepare_booking_line
BEFORE INSERT OR UPDATE OR DELETE ON ticket.booking_line
FOR EACH ROW
EXECUTE FUNCTION ticket.prepare_booking_line();


CREATE OR REPLACE FUNCTION ticket.refresh_booking_total()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = pg_catalog, ticket, pg_temp
AS $$
DECLARE
    v_booking_id INTEGER;
BEGIN
    v_booking_id := CASE
        WHEN TG_OP = 'DELETE' THEN OLD.booking_id
        ELSE NEW.booking_id
    END;

    UPDATE ticket.booking b
    SET total_amount = ticket.booking_total(v_booking_id)
    WHERE b.booking_id = v_booking_id;

    RETURN NULL;
END;
$$;

CREATE OR REPLACE TRIGGER trg_refresh_line_total
AFTER INSERT OR UPDATE OR DELETE ON ticket.booking_line
FOR EACH ROW
EXECUTE FUNCTION ticket.refresh_booking_total();

CREATE OR REPLACE TRIGGER trg_refresh_promo_total
AFTER INSERT OR UPDATE OR DELETE ON ticket.promo_redemption
FOR EACH ROW
EXECUTE FUNCTION ticket.refresh_booking_total();


-- Check-in lifecycle enforcement.

CREATE OR REPLACE FUNCTION ticket.guard_check_in()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = pg_catalog, ticket, pg_temp
AS $$
DECLARE
    v_status ticket.booking_status;
BEGIN
    SELECT b.status INTO v_status
    FROM ticket.booking b
    WHERE b.booking_id = NEW.booking_id
    FOR UPDATE;

    IF NOT FOUND OR v_status NOT IN ('CONFIRMED', 'CHECKED_IN') THEN
        RAISE EXCEPTION 'Booking is not eligible for check-in';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM ticket.staff st
        JOIN ticket.booking b ON b.booking_id = NEW.booking_id
        JOIN ticket.performance p ON p.performance_id = b.performance_id
        JOIN ticket.hall h ON h.hall_id = p.hall_id
        WHERE st.staff_id = NEW.staff_id
          AND st.venue_id = h.venue_id
          AND UPPER(st.staff_role::TEXT) IN ('DOOR_STAFF', 'DOOR')
    ) THEN
        RAISE EXCEPTION 'Invalid door staff for this venue';
    END IF;

    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER trg_guard_check_in
BEFORE INSERT ON ticket.check_in
FOR EACH ROW
EXECUTE FUNCTION ticket.guard_check_in();


CREATE OR REPLACE FUNCTION ticket.sync_check_in_status()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = pg_catalog, ticket, pg_temp
AS $$
BEGIN
    UPDATE ticket.booking
    SET status = 'CHECKED_IN'
    WHERE booking_id = NEW.booking_id
      AND status = 'CONFIRMED';

    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER trg_sync_check_in_status
AFTER INSERT ON ticket.check_in
FOR EACH ROW
EXECUTE FUNCTION ticket.sync_check_in_status();


-- Required trigger 4: Audit price and contract changes.

CREATE OR REPLACE FUNCTION ticket.audit_business_changes()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = pg_catalog, ticket, pg_temp
AS $$
DECLARE
    v_key TEXT;
BEGIN
    IF TG_TABLE_NAME = 'price_list' THEN
        IF OLD.price IS NOT DISTINCT FROM NEW.price THEN
            RETURN NEW;
        END IF;

        v_key := OLD.performance_id || ':' || OLD.category_id;
    ELSE
        IF OLD.commission_rate IS NOT DISTINCT FROM NEW.commission_rate
           AND OLD.contract_fee IS NOT DISTINCT FROM NEW.contract_fee THEN
            RETURN NEW;
        END IF;

        v_key := OLD.organizer_id::TEXT;
    END IF;

    INSERT INTO ticket.audit_log (
        table_name, record_key, old_values,
        new_values, changed_by, changed_at
    )
    VALUES (
        TG_TABLE_NAME,
        v_key,
        to_jsonb(OLD),
        to_jsonb(NEW),
        SESSION_USER,
        clock_timestamp()
    );

    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER trg_audit_price
AFTER UPDATE ON ticket.price_list
FOR EACH ROW
EXECUTE FUNCTION ticket.audit_business_changes();

CREATE OR REPLACE TRIGGER trg_audit_organizer
AFTER UPDATE ON ticket.organizer
FOR EACH ROW
EXECUTE FUNCTION ticket.audit_business_changes();


-- BR8 and BR9: Protect payment and refund totals.

CREATE OR REPLACE FUNCTION ticket.guard_financial_amounts()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = pg_catalog, ticket, pg_temp
AS $$
DECLARE
    v_booking_id INTEGER;
    v_total NUMERIC;
    v_paid NUMERIC;
    v_refunded NUMERIC;
    v_delta NUMERIC;
BEGIN
    IF TG_OP = 'UPDATE'
       AND OLD.booking_id IS DISTINCT FROM NEW.booking_id THEN
        RAISE EXCEPTION 'Financial record booking cannot be changed';
    END IF;

    v_booking_id := CASE
        WHEN TG_OP = 'DELETE' THEN OLD.booking_id
        ELSE NEW.booking_id
    END;

    UPDATE ticket.booking b
    SET total_amount = b.total_amount
    WHERE b.booking_id = v_booking_id
    RETURNING b.total_amount INTO v_total;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking not found';
    END IF;

    SELECT COALESCE(SUM(amount), 0)
    INTO v_paid
    FROM ticket.payment
    WHERE booking_id = v_booking_id;

    SELECT COALESCE(SUM(amount), 0)
    INTO v_refunded
    FROM ticket.refund
    WHERE booking_id = v_booking_id;

    v_delta := CASE TG_OP
        WHEN 'INSERT' THEN NEW.amount
        WHEN 'DELETE' THEN -OLD.amount
        ELSE NEW.amount - OLD.amount
    END;

    IF TG_TABLE_NAME = 'payment' THEN
        v_paid := v_paid + v_delta;
    ELSE
        v_refunded := v_refunded + v_delta;
    END IF;

    IF v_paid > v_total THEN
        RAISE EXCEPTION 'Payment exceeds booking total';
    END IF;

    IF v_refunded > v_paid THEN
        RAISE EXCEPTION 'Refund exceeds paid amount';
    END IF;

    IF TG_OP = 'DELETE' THEN
        RETURN OLD;
    END IF;

    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER trg_guard_payment
BEFORE INSERT OR UPDATE OR DELETE ON ticket.payment
FOR EACH ROW
EXECUTE FUNCTION ticket.guard_financial_amounts();

CREATE OR REPLACE TRIGGER trg_guard_refund
BEFORE INSERT OR UPDATE OR DELETE ON ticket.refund
FOR EACH ROW
EXECUTE FUNCTION ticket.guard_financial_amounts();

CREATE OR REPLACE FUNCTION ticket.guard_total_update()
RETURNS TRIGGER
LANGUAGE plpgsql
SET search_path = pg_catalog, ticket, pg_temp
AS $$
BEGIN
    IF NEW.total_amount IS DISTINCT FROM OLD.total_amount
       AND NEW.total_amount < (
           SELECT COALESCE(SUM(p.amount), 0)
           FROM ticket.payment p
           WHERE p.booking_id = NEW.booking_id
       ) THEN
        RAISE EXCEPTION 'Booking total cannot be below existing payments';
    END IF;

    RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER trg_guard_total_update
BEFORE UPDATE OF total_amount ON ticket.booking
FOR EACH ROW
EXECUTE FUNCTION ticket.guard_total_update();

COMMIT;